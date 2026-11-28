// Celý zápas: aktuální skóre, historie pro undo a záznam bodů pro databázi.

/// Jeden odehraný bod tak, jak se uloží do tabulky `points` v Supabase.
public struct PointRecord: Equatable, Hashable, Codable, Sendable {
    /// Pořadí bodu v zápase (1, 2, 3, …) → sloupec `seq`.
    public let seq: Int
    /// Set, ve kterém se bod hrál → `set_number`.
    public let setNumber: Int
    /// Gem v setu (tiebreak za 6:6 je 13. gem) → `game_number`.
    public let gameNumber: Int
    /// Kdo bod vyhrál → `winner_team`.
    public let winner: Team
    /// Kdo podával → `server_team`.
    public let server: Team
    /// Byl to rozhodující bod (Golden / Star Point)? → `is_golden_point`.
    public let isDecidingPoint: Bool
    /// Hrál se v tiebreaku nebo super tiebreaku? → `is_tiebreak`.
    public let isTiebreak: Bool
}

/// Zápas, který se právě hraje. Tohle bude používat ViewModel na hodinkách.
///
/// **Undo:** před každým bodem si uložíme stav *před* bodem spolu se záznamem
/// bodu do jednoho kroku (`Step`). Vrácení bodu = odebrat poslední krok.
/// Protože stav a záznam jsou v jednom prvku pole, nemůžou se rozejít.
///
/// **Ukládání:** do JSONu jdou jen pravidla, kdo podával první a seznam vítězů
/// bodů. Při načtení se zápas celý znovu přehraje, takže i poškozená nebo
/// podvržená data nikdy nevytvoří nemožné skóre.
public struct PadelMatch: Equatable, Sendable {

    /// Jeden krok historie: stav před bodem a záznam toho bodu.
    private struct Step: Equatable, Sendable {
        let stateBefore: MatchState
        let record: PointRecord
    }

    /// Kdo podával první gem zápasu.
    public let firstServer: Team
    /// Aktuální skóre.
    public private(set) var state: MatchState
    /// Odehrané kroky v pořadí (nejstarší první).
    private var steps: [Step] = []

    public init(rules: MatchRules = .standard, firstServer: Team = .team1) {
        self.firstServer = firstServer
        state = MatchState(rules: rules, firstServer: firstServer)
    }

    /// Obnoví zápas ze seznamu vítězů bodů (např. po pádu aplikace).
    /// Vrací `nil`, pokud seznam obsahuje body po konci zápasu, tedy nedává smysl.
    public init?(rules: MatchRules, firstServer: Team, replaying winners: [Team]) {
        self.init(rules: rules, firstServer: firstServer)
        for team in winners {
            guard scorePoint(for: team) != nil else { return nil }
        }
    }

    public var rules: MatchRules { state.rules }
    public var isFinished: Bool { state.isFinished }
    public var canUndo: Bool { !steps.isEmpty }

    /// Odehrané body v pořadí. Body vrácené přes undo tu nejsou.
    public var points: [PointRecord] { steps.map(\.record) }

    /// Vítězové bodů v pořadí – to stačí k úplnému obnovení zápasu.
    public var pointWinners: [Team] { steps.map(\.record.winner) }

    /// Připíše bod. Vrací záznam bodu, nebo `nil`, když je zápas už dohraný.
    @discardableResult
    public mutating func scorePoint(for team: Team) -> PointRecord? {
        guard let server = state.server else { return nil } // nil = zápas skončil

        let record = PointRecord(
            seq: steps.count + 1,
            setNumber: state.setNumber,
            gameNumber: state.gameNumber,
            winner: team,
            server: server,
            isDecidingPoint: state.isDecidingPoint,
            isTiebreak: state.isTiebreak
        )
        steps.append(Step(stateBefore: state, record: record))
        state.scorePoint(for: team)
        return record
    }

    /// Vrátí poslední bod. Vrací `false`, když není co vracet.
    @discardableResult
    public mutating func undo() -> Bool {
        guard let last = steps.popLast() else { return false }
        state = last.stateBefore
        return true
    }
}

// MARK: - Ukládání (Codable)

extension PadelMatch: Codable {

    /// Názvy klíčů v JSONu.
    private enum CodingKeys: String, CodingKey {
        case rules, firstServer, pointWinners
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rules, forKey: .rules)
        try container.encode(firstServer, forKey: .firstServer)
        try container.encode(pointWinners, forKey: .pointWinners)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rules = try container.decode(MatchRules.self, forKey: .rules)
        let firstServer = try container.decode(Team.self, forKey: .firstServer)
        let winners = try container.decode([Team].self, forKey: .pointWinners)

        guard let match = PadelMatch(rules: rules, firstServer: firstServer, replaying: winners) else {
            throw DecodingError.dataCorruptedError(
                forKey: .pointWinners, in: container,
                debugDescription: "Seznam bodů pokračuje i po konci zápasu."
            )
        }
        self = match
    }
}
