// Testy ViewModelů hodinkové aplikace (Swift Testing).
//
// Samotná pravidla padelu testuje balíček PadelEngine. Tady ověřujeme, že
// ViewModel z nich správně dělá texty pro obrazovku, haptiku a ukládání.

import Foundation
import Testing
import PadelEngine
import PadelSync
import SwiftData
@testable import PADEE_Watch_App

/// Falešná haptika: místo vibrace si události jen zapíše.
final class RecordingHaptics: HapticPlaying {
    private(set) var events: [HapticEvent] = []
    func play(_ event: HapticEvent) { events.append(event) }
}

/// Falešný odesílač: místo WatchConnectivity si zápasy jen zapíše.
@MainActor
final class RecordingSender: MatchSending {
    var onDelivered: ((UUID) -> Void)?
    var onReachable: (() -> Void)?
    private(set) var sent: [CompletedMatch] = []
    func send(_ match: CompletedMatch) { sent.append(match) }
}

/// Falešné cvičení: místo HealthKitu si zapíše, co se po něm chtělo.
@MainActor
final class RecordingWorkout: WorkoutTracking {
    enum Event: Equatable { case start, recover(WorkoutRecovery), pause, resume, finish(Date), discard }
    var summary = WorkoutSummary()
    private(set) var events: [Event] = []
    func start(at date: Date) { events.append(.start) }
    func recover(for situation: WorkoutRecovery) { events.append(.recover(situation)) }
    func pause() { events.append(.pause) }
    func resume() { events.append(.resume) }
    func finish(at date: Date) { events.append(.finish(date)) }
    func discard() { events.append(.discard) }
}

/// Každý test dostane vlastní prázdnou databázi v paměti, aby se testy navzájem neovlivňovaly.
@MainActor
func makeStore() -> MatchStore { .temporary() }

@MainActor
struct ScoreViewModelTests {

    /// Připíše body podle řetězce, např. "1122" = 2 body pro nás, 2 pro soupeře.
    func play(_ points: String, on score: ScoreViewModel) {
        for character in points {
            score.scorePoint(for: character == "1" ? .team1 : .team2)
        }
    }

    @Test func novyZapasZacinaNaNule() {
        let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        #expect(score.pointLabel(for: .team1) == "0")
        #expect(score.pointLabel(for: .team2) == "0")
        #expect(score.setsLabel == "SETY 0:0")
        #expect(score.gamesLabel == "GAMY 0:0")
        #expect(score.isServing(.team1))
        #expect(!score.canUndo)
    }

    @Test func bodyAGemy() {
        let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        play("112", on: score)
        #expect(score.pointLabel(for: .team1) == "30")
        #expect(score.pointLabel(for: .team2) == "15")
        play("11", on: score) // 40:15 → gem
        #expect(score.gamesLabel == "GAMY 1:0")
        // Po gemu podává soupeř.
        #expect(score.isServing(.team2))
    }

    @Test func goldenPointVeStavovemPruhu() {
        let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        play("111222", on: score) // 40:40
        #expect(score.statusText == "Golden Point")
        #expect(score.isBigPoint)
        play("2", on: score) // rozhodující bod vyhraje gem
        #expect(score.gamesLabel == "GAMY 0:1")
    }

    @Test func vyhodyUkazujiAD() {
        let rules = MatchRules(deuceRule: .advantage)
        let score = ScoreViewModel(rules: rules, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        play("1112221", on: score)
        #expect(score.pointLabel(for: .team1) == "AD")
        #expect(score.pointLabel(for: .team2) == "40")
        play("2", on: score)
        #expect(score.statusText == "Shoda")
    }

    @Test func brejkbol() {
        let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        play("222", on: score) // 0:40 při našem podání
        #expect(score.statusText == "Brejkbol · oni")
    }

    @Test func undoVratiBod() {
        let haptics = RecordingHaptics()
        let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: makeStore(), haptics: haptics)
        play("1", on: score)
        score.undo()
        #expect(score.pointLabel(for: .team1) == "0")
        #expect(haptics.events == [.point, .undo])
    }

    @Test func haptikaZaGem() {
        let haptics = RecordingHaptics()
        let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: makeStore(), haptics: haptics)
        play("1111", on: score)
        #expect(haptics.events == [.point, .point, .point, .game])
    }

    @Test func zapasNaJedenSetSkonci() {
        let rules = MatchRules(bestOf: .one)
        let score = ScoreViewModel(rules: rules, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        play(String(repeating: "1111", count: 5), on: score) // 5:0
        #expect(score.statusText == nil)
        play("111", on: score) // 40:0 v šestém gemu
        #expect(score.statusText == "Mečbol · my")
        play("1", on: score) // 6:0
        #expect(score.isFinished)
        #expect(score.winner == .team1)
        #expect(score.scoreSummary == "6:0")
    }

    @Test func superTiebreakVeTretimSetu() {
        let rules = MatchRules(finalSet: .superTiebreak)
        let score = ScoreViewModel(rules: rules, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        let set = String(repeating: "1111", count: 6)
        let lostSet = String(repeating: "2222", count: 6)
        play(set + lostSet, on: score) // 1:1 na sety
        #expect(score.gamesLabel == "SUPER TB")
        #expect(score.setsLabel == "SETY 1:1")
        play("11", on: score)
        #expect(score.pointLabel(for: .team1) == "2")
        #expect(score.scoreSummary == "6:0  0:6  2:0")
    }

    @Test func zapasSeObnoviZUlozeni() throws {
        let store = makeStore()
        let score = ScoreViewModel(rules: .standard, firstServer: .team2, store: store, haptics: RecordingHaptics())
        play("11112", on: score) // gem pro nás a 0:15

        // Jako by aplikace spadla a znovu se spustila.
        let saved = try #require(store.loadCurrentMatch())
        let restored = ScoreViewModel(restoring: saved, store: store, haptics: RecordingHaptics())
        #expect(restored.gamesLabel == "GAMY 1:0")
        #expect(restored.canUndo)
        #expect(restored.pointLabel(for: .team2) == "15")
        // JSON uloží čas jako desetinné číslo, takže porovnáváme s malou tolerancí.
        #expect(abs(restored.startedAt.timeIntervalSince(score.startedAt)) < 0.001)
        // Id zápasu a časy bodů se po obnovení nezmění.
        #expect(restored.matchId == score.matchId)
        #expect(restored.pointTimes.count == 5)
    }

    @Test func casyBoduSediSUndo() {
        let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        play("112", on: score)
        #expect(score.pointTimes.count == 3)
        score.undo()
        #expect(score.pointTimes.count == 2)
        #expect(score.completedMatch().pointTimes.count == score.match.points.count)
    }

    // MARK: Konec zápasu

    @Test func dohranyZapasKonciPoslednimBodem() throws {
        let score = ScoreViewModel(rules: MatchRules(bestOf: .one), firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        play(String(repeating: "1111", count: 6), on: score)
        let lastPoint = try #require(score.pointTimes.last)
        // „Uložit“ až za dva dny: délku zápasu to nesmí změnit.
        let twoDaysLater = lastPoint.addingTimeInterval(2 * 24 * 3600)
        #expect(score.completedMatch(now: twoDaysLater).endedAt == lastPoint)
    }

    @Test func nedohranyZapasKonciTedNeboPoslednimBodem() throws {
        let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: makeStore(), haptics: RecordingHaptics())
        play("12", on: score)
        let lastPoint = try #require(score.pointTimes.last)
        let soon = lastPoint.addingTimeInterval(5 * 60)
        #expect(score.endDate(now: soon) == soon)
        let tooLate = lastPoint.addingTimeInterval(6 * 24 * 3600)
        #expect(score.endDate(now: tooLate) == lastPoint)
    }
}

@MainActor
struct MatchFlowViewModelTests {

    @Test func zacinaNaStartu() {
        let flow = MatchFlowViewModel(store: makeStore(), haptics: RecordingHaptics(), sender: RecordingSender(), workout: RecordingWorkout())
        guard case .start = flow.screen else {
            Issue.record("Čekali jsme obrazovku start")
            return
        }
        #expect(flow.lastSetup == nil)
    }

    @Test func pokracujeVRozehranemZapase() {
        let store = makeStore()
        let first = MatchFlowViewModel(store: store, haptics: RecordingHaptics(), sender: RecordingSender(), workout: RecordingWorkout())
        first.startMatch(rules: MatchRules(deuceRule: .starPoint), firstServer: .team2)

        let second = MatchFlowViewModel(store: store, haptics: RecordingHaptics(), sender: RecordingSender(), workout: RecordingWorkout())
        guard case .playing(let score) = second.screen else {
            Issue.record("Čekali jsme rozehraný zápas")
            return
        }
        #expect(score.match.rules.deuceRule == .starPoint)
        #expect(second.lastSetup?.firstServer == .team2)
    }

    @Test func ulozeniPosleZapasDoIPhonu() throws {
        let store = makeStore()
        let sender = RecordingSender()
        let flow = MatchFlowViewModel(store: store, haptics: RecordingHaptics(), sender: sender, workout: RecordingWorkout())
        flow.startMatch(rules: .standard, firstServer: .team1)
        guard case .playing(let score) = flow.screen else {
            Issue.record("Čekali jsme rozehraný zápas")
            return
        }
        score.scorePoint(for: .team1)
        score.scorePoint(for: .team2)

        flow.save(score)

        let sent = try #require(sender.sent.first)
        #expect(sender.sent.count == 1)
        #expect(sent.id == score.matchId)
        #expect(sent.match.pointWinners == [.team1, .team2])
        #expect(sent.pointTimes.count == 2)
        #expect(!sent.isFinished) // uloženo jako nedohraný
        #expect(store.loadCurrentMatch() == nil)
        guard case .start = flow.screen else {
            Issue.record("Čekali jsme obrazovku start")
            return
        }
    }

    @Test func zahozenyZapasSeNeposila() {
        let store = makeStore()
        let sender = RecordingSender()
        let flow = MatchFlowViewModel(store: store, haptics: RecordingHaptics(), sender: sender, workout: RecordingWorkout())
        flow.startMatch(rules: .standard, firstServer: .team1)
        flow.discard()
        #expect(sender.sent.isEmpty)
        #expect(store.loadCurrentMatch() == nil)
        guard case .start = flow.screen else {
            Issue.record("Čekali jsme obrazovku start")
            return
        }
    }

    // MARK: Offline

    @Test func nepotvrzenyZapasSePosleZnovuPoSpusteni() throws {
        let store = makeStore()
        let first = MatchFlowViewModel(store: store, haptics: RecordingHaptics(), sender: RecordingSender(), workout: RecordingWorkout())
        first.startMatch(rules: .standard, firstServer: .team1)
        let score = try playing(first)
        score.scorePoint(for: .team1)
        first.save(score)
        #expect(first.pendingCount == 1)

        // iPhone nic nepotvrdil a aplikace se spustila znovu.
        let sender = RecordingSender()
        let second = MatchFlowViewModel(store: store, haptics: RecordingHaptics(), sender: sender, workout: RecordingWorkout())
        #expect(sender.sent.map(\.id) == [score.matchId])
        #expect(second.pendingCount == 1)

        // iPhone se objevil v dosahu: další pokus.
        sender.onReachable?()
        #expect(sender.sent.count == 2)

        sender.onDelivered?(score.matchId)
        #expect(second.pendingCount == 0)
        sender.onReachable?()
        #expect(sender.sent.count == 2) // už není co posílat
        #expect(store.undeliveredMatches().isEmpty)
    }

    @Test func ulozenyZapasPrezijeZacatekDalsiho() throws {
        let store = makeStore()
        let flow = MatchFlowViewModel(store: store, haptics: RecordingHaptics(), sender: RecordingSender(), workout: RecordingWorkout())
        flow.startMatch(rules: .standard, firstServer: .team1)
        let first = try playing(flow)
        flow.save(first)
        flow.startMatch(rules: .standard, firstServer: .team1)
        flow.discard() // zahodí jen ten druhý
        #expect(store.undeliveredMatches().map(\.id) == [first.matchId])
    }

    // MARK: Návrat po restartu

    @Test func staryRozehranyZapasSeOtevreNaKonci() throws {
        let store = makeStore()
        let first = MatchFlowViewModel(store: store, haptics: RecordingHaptics(), sender: RecordingSender(), workout: RecordingWorkout())
        first.startMatch(rules: .standard, firstServer: .team1)

        let workout = RecordingWorkout()
        let nextDay = MatchFlowViewModel(
            store: store, haptics: RecordingHaptics(), sender: RecordingSender(), workout: workout,
            now: .now.addingTimeInterval(24 * 3600)
        )
        guard case .summary = nextDay.screen else {
            Issue.record("Čekali jsme obrazovku konce")
            return
        }
        #expect(workout.events == [.recover(.summary)])
    }

    // MARK: Cvičení

    @Test func cviceniKopirujePrubehZapasu() throws {
        let workout = RecordingWorkout()
        let sender = RecordingSender()
        let flow = MatchFlowViewModel(store: makeStore(), haptics: RecordingHaptics(), sender: sender, workout: workout)
        flow.startMatch(rules: .standard, firstServer: .team1)
        let score = try playing(flow)
        flow.showSummary(for: score)
        flow.resume(score)
        flow.showSummary(for: score)
        workout.summary = WorkoutSummary(averageHeartRate: 142, activeCalories: 610)
        flow.save(score)

        let sent = try #require(sender.sent.first)
        #expect(sent.averageHeartRate == 142)
        #expect(sent.activeCalories == 610)
        #expect(workout.events == [.recover(.noMatch), .start, .pause, .resume, .pause, .finish(sent.endedAt)])
    }

    @Test func zahozeniZapasuZahodiICviceni() {
        let workout = RecordingWorkout()
        let flow = MatchFlowViewModel(store: makeStore(), haptics: RecordingHaptics(), sender: RecordingSender(), workout: workout)
        flow.startMatch(rules: .standard, firstServer: .team1)
        flow.discard()
        #expect(workout.events.last == .discard)
    }

    /// Rozehraný zápas z obrazovky hry (jinak test selže).
    private func playing(_ flow: MatchFlowViewModel) throws -> ScoreViewModel {
        guard case .playing(let score) = flow.screen else {
            throw NotPlaying()
        }
        return score
    }

    private struct NotPlaying: Error {}
}

@MainActor
struct MatchStoreTests {

    @Test func databazeNaDiskuPrezijeZnovuotevreni() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        func open() throws -> MatchStore {
            let container = try ModelContainer(for: StoredMatch.self, configurations: ModelConfiguration(url: url))
            return MatchStore(container: container, defaults: UserDefaults(suiteName: UUID().uuidString)!)
        }
        let id = UUID()
        do {
            let store = try open()
            store.saveCurrentMatch(SavedMatch(id: id, match: PadelMatch(), startedAt: .now, pointTimes: []))
        }
        #expect(try open().loadCurrentMatch()?.id == id)
    }

    @Test func dorucenychZapasuZustaneJenPar() {
        let store = makeStore()
        for day in 0..<(MatchStore.keptDeliveredMatches + 5) {
            let start = Date(timeIntervalSince1970: Double(day) * 86_400)
            let match = CompletedMatch(id: UUID(), match: PadelMatch(), startedAt: start, endedAt: start, pointTimes: [])
            store.complete(match)
            store.markDelivered(id: match.id)
        }
        #expect(store.undeliveredMatches().isEmpty)
        #expect(store.deliveredCount == MatchStore.keptDeliveredMatches)
    }
}
