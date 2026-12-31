// ViewModel obrazovky W3 (počítání skóre).
//
// MVVM v kostce:
// - Model = `PadelMatch` z balíčku PadelEngine (čistá logika skóre).
// - View = `ScoreView` (jen kreslí a předává ťuknutí).
// - ViewModel = tato třída: drží zápas, převádí ho na texty pro obrazovku,
//   spouští haptiku a ukládá rozehraný zápas.
//
// View tak nemusí znát pravidla padelu a ViewModel se dá otestovat bez UI.

import Foundation
import Observation
import PadelEngine
import PadelSync

/// `@Observable` = SwiftUI samo pozná, které vlastnosti View čte,
/// a při jejich změně obrazovku překreslí.
@Observable
final class ScoreViewModel {

    // MARK: - Stav

    /// Celý zápas včetně historie pro undo. Měnit ho jde jen přes metody níže.
    private(set) var match: PadelMatch
    /// Kdy zápas začal.
    let startedAt: Date
    /// Id zápasu (stejné bude i v Supabase).
    let matchId: UUID
    /// Čas každého odehraného bodu; při undo se poslední čas zahodí,
    /// takže pole má vždy stejně prvků jako `match.points`.
    private(set) var pointTimes: [Date] = []

    /// Závislosti označené `@ObservationIgnored` SwiftUI nesleduje,
    /// protože se během hry nemění a nic se podle nich nekreslí.
    @ObservationIgnored private let store: MatchStore
    @ObservationIgnored private let haptics: HapticPlaying

    // MARK: - Vytvoření

    /// Nový zápas za stavu 0:0.
    init(
        rules: MatchRules,
        firstServer: Team,
        startedAt: Date = .now,
        store: MatchStore = .shared,
        haptics: HapticPlaying = WatchHaptics()
    ) {
        self.match = PadelMatch(rules: rules, firstServer: firstServer)
        self.startedAt = startedAt
        self.matchId = UUID()
        self.store = store
        self.haptics = haptics
        persist()
    }

    /// Pokračování v uloženém zápase (např. po pádu aplikace).
    init(
        restoring saved: SavedMatch,
        store: MatchStore = .shared,
        haptics: HapticPlaying = WatchHaptics()
    ) {
        self.match = saved.match
        self.startedAt = saved.startedAt
        self.matchId = saved.id
        self.pointTimes = saved.pointTimes
        self.store = store
        self.haptics = haptics
    }

    // MARK: - Akce z obrazovky

    /// Ťuknutí na polovinu obrazovky: bod pro daný tým.
    func scorePoint(for team: Team) {
        let before = match.state
        guard match.scorePoint(for: team) != nil else { return } // zápas už skončil
        pointTimes.append(.now)
        playHaptic(before: before, after: match.state)
        persist()
    }

    /// Vrátí poslední bod (tlačítko se šipkou zpět).
    func undo() {
        guard match.undo() else { return }
        if !pointTimes.isEmpty { pointTimes.removeLast() }
        haptics.play(.undo)
        persist()
    }

    // MARK: - Texty a stav pro obrazovku

    private var state: MatchState { match.state }

    var isFinished: Bool { match.isFinished }
    var canUndo: Bool { match.canUndo }
    var winner: Team? { state.winner }

    /// Velké číslo v polovině obrazovky: "0", "15", "30", "40", "AD" nebo body v tiebreaku.
    func pointLabel(for team: Team) -> String {
        state.pointLabel(for: team)
    }

    /// Podává tým právě teď? (Tečka ● vedle „MY“ / „ONI“.)
    func isServing(_ team: Team) -> Bool {
        state.server == team
    }

    /// Malý text v horní kapsli, např. "SETY 1:0".
    var setsLabel: String {
        let sets = state.setsWon
        return "SETY \(sets.team1):\(sets.team2)"
    }

    /// Větší text v horní kapsli, např. "GAMY 3:2". V super tiebreaku se gemy
    /// nehrají, takže ukážeme jen "SUPER TB".
    var gamesLabel: String {
        if state.mode == .superTiebreak { return "SUPER TB" }
        return "GAMY \(state.games.team1):\(state.games.team2)"
    }

    /// Text ve spodním stavovém pruhu. Ukazuje nejdůležitější informaci
    /// o příštím bodu; když není nic zvláštního, je `nil` a pruh slouží
    /// jen jako tlačítko pro ukončení zápasu.
    var statusText: String? {
        if isFinished { return "Konec zápasu" }

        // Od nejdůležitější situace po nejméně důležitou.
        for situation in [PointSituation.matchPoint, .setPoint] {
            if let team = team(with: situation) {
                return "\(situation.title) · \(team.title.lowercased())"
            }
        }
        if state.isDecidingPoint { return state.rules.deuceRule.title }
        if let team = team(with: .breakPoint) {
            return "\(PointSituation.breakPoint.title) · \(team.title.lowercased())"
        }
        switch state.mode {
        case .tiebreak: return "Tiebreak"
        case .superTiebreak: return "Super tiebreak"
        case .game: break
        }
        if state.isDeuce { return "Shoda" }
        return nil
    }

    /// Je příští bod důležitý (zvýraznění stavového pruhu limetkovou barvou)?
    var isBigPoint: Bool {
        team(with: .matchPoint) != nil || team(with: .setPoint) != nil || state.isDecidingPoint
    }

    /// Skóre pro obrazovku konce: dohrané sety a případně rozehraný set,
    /// např. "6:4  3:2".
    var scoreSummary: String {
        var parts = state.completedSets.map { set -> String in
            if set.isSuperTiebreak, let tb = set.tiebreak { return "\(tb.team1):\(tb.team2)" }
            return "\(set.games.team1):\(set.games.team2)"
        }
        if !isFinished {
            let current = state.mode == .superTiebreak ? state.points : state.games
            if current != .zero || parts.isEmpty {
                parts.append("\(current.team1):\(current.team2)")
            }
        }
        return parts.joined(separator: "  ")
    }

    // MARK: - Odeslání do iPhonu

    /// Zápas zabalený pro odeslání do iPhonu (po ťuknutí na „Uložit“).
    func completedMatch(now: Date = .now, workout: WorkoutSummary = WorkoutSummary()) -> CompletedMatch {
        CompletedMatch(
            id: matchId, match: match, startedAt: startedAt, endedAt: endDate(now: now), pointTimes: pointTimes,
            averageHeartRate: workout.averageHeartRate, activeCalories: workout.activeCalories
        )
    }

    // MARK: - Konec zápasu

    /// Kdy se na zápas naposledy sáhlo: poslední bod, nebo začátek zápasu.
    var lastActivity: Date { pointTimes.last ?? startedAt }

    /// Jak dlouho po posledním bodu ještě věříme, že se pořád hrálo.
    static let longestBreak: TimeInterval = 30 * 60

    /// Kdy zápas skončil. Neplatí „teď“, protože hráč může na „Uložit“ ťuknout
    /// až po sprše, nebo druhý den, a zápas by pak trval desítky hodin.
    ///
    /// - Dohraný zápas skončil posledním bodem.
    /// - Nedohraný skončil teď, pokud se nedávno hrálo; jinak posledním bodem.
    func endDate(now: Date = .now) -> Date {
        if isFinished { return lastActivity }
        return now.timeIntervalSince(lastActivity) > Self.longestBreak ? lastActivity : now
    }

    // MARK: - Pomocné

    /// Tým, pro který by příští bod znamenal danou situaci.
    private func team(with situation: PointSituation) -> Team? {
        Team.allCases.first { state.situation(for: $0) == situation }
    }

    /// Vybere vibraci podle toho, co bod změnil.
    private func playHaptic(before: MatchState, after: MatchState) {
        if after.completedSets.count > before.completedSets.count || after.isFinished {
            haptics.play(.set)
        } else if after.games != before.games || after.mode != before.mode {
            haptics.play(.game)
        } else if isBigPoint {
            haptics.play(.bigPoint)
        } else {
            haptics.play(.point)
        }
    }

    /// Uloží rozehraný zápas, aby přežil pád nebo ukončení aplikace.
    private func persist() {
        store.saveCurrentMatch(SavedMatch(id: matchId, match: match, startedAt: startedAt, pointTimes: pointTimes))
    }
}

extension PointSituation {
    /// Český název situace pro stavový pruh.
    var title: String {
        switch self {
        case .gamePoint: "Gamebol"
        case .breakPoint: "Brejkbol"
        case .setPoint: "Setbol"
        case .matchPoint: "Mečbol"
        }
    }
}
