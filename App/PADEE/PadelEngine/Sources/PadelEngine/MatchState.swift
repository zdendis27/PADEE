// Stav zápasu v jednom okamžiku a pravidla, jak se změní po jednom bodu.
//
// Myšlenka: `MatchState` je „fotka“ skóre. Funkce `scorePoint(for:)` z ní udělá
// další fotku. Nic jiného (UI, databáze, čas) do výpočtu nevstupuje, proto se dá
// logika skóre spolehlivě otestovat unit testy.
//
// `MatchState` schválně není `Codable`: stav se nikdy nenačítá „naslepo“ z dat,
// vždy vzniká přehráním bodů (viz `PadelMatch`). Díky tomu nemůže vzniknout
// nesmyslné skóre typu 9:9 v gemech nebo tři vítězné sety.

/// Výsledek jednoho dohraného setu.
public struct SetResult: Equatable, Hashable, Codable, Sendable {
    /// Gemy v setu, např. 6:4 nebo 7:6. U super tiebreaku 1:0 pro vítěze.
    public let games: TeamScore
    /// Body v tiebreaku, pokud se hrál (např. 7:5 nebo 10:8), jinak `nil`.
    public let tiebreak: TeamScore?
    /// `true`, pokud „set“ byl jen super tiebreak místo rozhodujícího setu.
    public let isSuperTiebreak: Bool

    /// Kdo set vyhrál.
    public var winner: Team {
        games.team1 > games.team2 ? .team1 : .team2
    }
}

/// Co se právě hraje.
public enum PlayMode: Equatable, Hashable, Sendable {
    /// Běžný gem (0, 15, 30, 40).
    case game
    /// Tiebreak za stavu 6:6, do 7 bodů.
    case tiebreak
    /// Super tiebreak místo rozhodujícího setu, do 10 bodů.
    case superTiebreak
}

/// Zvláštní chvíle před dalším bodem, kterou UI ohlásí haptikou nebo barvou.
public enum PointSituation: Equatable, Hashable, Sendable {
    /// Tým podává a bodem vyhraje gem.
    case gamePoint
    /// Tým přijímá a bodem vezme soupeři podání (brejk).
    case breakPoint
    /// Bodem vyhraje set.
    case setPoint
    /// Bodem vyhraje celý zápas.
    case matchPoint
}

/// Kompletní skóre zápasu v jednom okamžiku.
public struct MatchState: Equatable, Hashable, Sendable {

    // MARK: - Uložená data

    /// Pravidla, podle kterých se hraje.
    public let rules: MatchRules
    /// Dohrané sety v pořadí, jak se hrály.
    public private(set) var completedSets: [SetResult] = []
    /// Gemy v aktuálním setu.
    public private(set) var games: TeamScore = .zero
    /// Body v aktuálním gemu nebo tiebreaku (počítáno 0, 1, 2, …, ne 15/30/40).
    public private(set) var points: TeamScore = .zero
    /// Co se právě hraje (gem / tiebreak / super tiebreak).
    public private(set) var mode: PlayMode = .game
    /// Kdo podává aktuální gem. V tiebreaku je to tým, který podával první bod.
    public private(set) var gameServer: Team
    /// Vítěz zápasu, `nil` dokud se hraje.
    public private(set) var winner: Team?

    // MARK: - Vytvoření

    /// Nový zápas za stavu 0:0.
    /// - Parameters:
    ///   - rules: pravidla zápasu.
    ///   - firstServer: tým, který podává první gem.
    public init(rules: MatchRules = .standard, firstServer: Team = .team1) {
        self.rules = rules
        self.gameServer = firstServer
        // Výjimečný případ: hraje se na 1 set a ten je super tiebreak.
        startSetIfNeeded()
    }

    // MARK: - Odvozené hodnoty (počítají se, neukládají)

    /// Je zápas dohraný?
    public var isFinished: Bool { winner != nil }

    /// Kolik setů má každý tým vyhraných.
    public var setsWon: TeamScore {
        var result = TeamScore.zero
        for set in completedSets { result[set.winner] += 1 }
        return result
    }

    /// Pořadí aktuálního setu (1, 2, 3 …).
    public var setNumber: Int { completedSets.count + 1 }

    /// Pořadí aktuálního gemu v setu (1, 2, …). Tiebreak za 6:6 je 13. gem.
    public var gameNumber: Int { games.total + 1 }

    /// Je právě tiebreak nebo super tiebreak?
    public var isTiebreak: Bool { mode != .game }

    /// Kdo podává příští bod. `nil`, když je zápas u konce.
    ///
    /// V gemu podává pořád stejný tým. V tiebreaku podá první bod `gameServer`,
    /// pak se střídají vždy po dvou bodech: A, B B, A A, B B, …
    public var server: Team? {
        guard !isFinished else { return nil }
        guard isTiebreak else { return gameServer }
        let played = points.total
        // Pro played = 0 → 0, 1–2 → 1, 3–4 → 2, … sudé číslo = podává gameServer.
        let block = (played + 1) / 2
        return block.isMultiple(of: 2) ? gameServer : gameServer.opponent
    }

    /// Je příští bod rozhodující (Golden Point nebo Star Point)?
    public var isDecidingPoint: Bool {
        guard !isFinished, mode == .game,
              let decidingDeuce = rules.deuceRule.decidingDeuce else { return false }
        // Shoda nastane při 3:3 (40:40), další při 4:4, 5:5 …
        guard points.team1 == points.team2, points.team1 >= 3 else { return false }
        let deuceNumber = points.team1 - 2
        return deuceNumber >= decidingDeuce
    }

    /// Je v gemu shoda (40:40)? Platí pro všechna pravidla, rozhodující bod
    /// zvlášť ukazuje `isDecidingPoint`.
    public var isDeuce: Bool {
        mode == .game && points.team1 == points.team2 && points.team1 >= 3
    }

    /// Tým, který má výhodu (AD), nebo `nil`.
    public var advantage: Team? {
        guard mode == .game, points.team1 >= 3, points.team2 >= 3 else { return nil }
        switch points.lead(of: .team1) {
        case 1: return .team1
        case -1: return .team2
        default: return nil
        }
    }

    // MARK: - Hlavní logika: jeden bod

    /// Připíše bod týmu `team`. Pokud je zápas dohraný, nic se nestane.
    public mutating func scorePoint(for team: Team) {
        guard !isFinished else { return }

        switch mode {
        case .game:
            // Rozhodující bod musíme zjistit PŘED přičtením bodu.
            let deciding = isDecidingPoint
            points[team] += 1
            let wonNormally = points[team] >= 4 && points.lead(of: team) >= 2
            if deciding || wonNormally {
                winGame(team)
            }

        case .tiebreak, .superTiebreak:
            let target = mode == .tiebreak ? MatchRules.tiebreakPoints : MatchRules.superTiebreakPoints
            points[team] += 1
            if points[team] >= target && points.lead(of: team) >= 2 {
                winTiebreak(team)
            }
        }
    }

    /// Nový stav po bodu, původní stav se nezmění. Hodí se pro „co kdyby“.
    public func addingPoint(for team: Team) -> MatchState {
        var copy = self
        copy.scorePoint(for: team)
        return copy
    }

    /// Co by pro tým znamenal příští bod (gamebol, brejkbol, setbol, mečbol).
    public func situation(for team: Team) -> PointSituation? {
        guard !isFinished else { return nil }
        let next = addingPoint(for: team)
        if next.winner == team { return .matchPoint }
        if next.completedSets.count > completedSets.count { return .setPoint }
        if next.games.total > games.total {
            return server == team ? .gamePoint : .breakPoint
        }
        return nil
    }

    // MARK: - Pomocné kroky (private = zvenku nejdou zavolat)

    private mutating func winGame(_ team: Team) {
        games[team] += 1
        points = .zero
        gameServer = gameServer.opponent // podání se střídá po každém gemu

        let needed = MatchRules.gamesPerSet
        if games[team] >= needed && games.lead(of: team) >= 2 {
            winSet(tiebreak: nil)
        } else if rules.tiebreakAtSixAll && games.team1 == needed && games.team2 == needed {
            mode = .tiebreak
        }
    }

    private mutating func winTiebreak(_ team: Team) {
        let tiebreakScore = points
        let wasSuper = mode == .superTiebreak
        points = .zero
        // Tiebreak se počítá jako gem: příští gem podává tým, který v tiebreaku
        // přijímal první bod.
        gameServer = gameServer.opponent

        if wasSuper {
            games = .zero
            games[team] = 1
        } else {
            games[team] += 1 // 7:6
        }
        winSet(tiebreak: tiebreakScore, isSuper: wasSuper)
    }

    private mutating func winSet(tiebreak: TeamScore?, isSuper: Bool = false) {
        completedSets.append(SetResult(games: games, tiebreak: tiebreak, isSuperTiebreak: isSuper))
        games = .zero
        mode = .game

        let won = setsWon
        for team in Team.allCases where won[team] >= rules.setsToWin {
            winner = team
            return
        }
        startSetIfNeeded()
    }

    /// Pokud začíná rozhodující set a pravidla chtějí super tiebreak, přepne se do něj.
    private mutating func startSetIfNeeded() {
        let won = setsWon
        let isDecidingSet = won.team1 == rules.setsToWin - 1 && won.team2 == rules.setsToWin - 1
        if isDecidingSet && rules.finalSet == .superTiebreak {
            mode = .superTiebreak
        }
    }
}

// MARK: - Texty pro zobrazení

extension MatchState {

    /// Text skóre v gemu pro daný tým: "0", "15", "30", "40", "AD",
    /// v tiebreaku přímo počet bodů ("5").
    public func pointLabel(for team: Team) -> String {
        if isTiebreak { return String(points[team]) }
        if advantage == team { return "AD" }
        if points.team1 >= 3 && points.team2 >= 3 { return "40" }
        return ["0", "15", "30", "40"][min(points[team], 3)]
    }

    /// Výsledek setů jako text, např. "6:4 3:6 10:8". Rozehraný set se nepřidává.
    public var setsSummary: String {
        completedSets.map { set in
            if set.isSuperTiebreak, let tb = set.tiebreak {
                return "\(tb.team1):\(tb.team2)"
            }
            return "\(set.games.team1):\(set.games.team2)"
        }
        .joined(separator: " ")
    }
}
