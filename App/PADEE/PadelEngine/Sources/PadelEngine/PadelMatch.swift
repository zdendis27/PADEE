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
/// Undo funguje jednoduše: před každým bodem si uložíme kopii celého stavu.
/// Vrácení bodu = vytáhnout poslední kopii. Stav je malý `struct`, takže
/// i stovky bodů zaberou jen pár kilobajtů.
public struct PadelMatch: Equatable, Codable, Sendable {

    /// Aktuální skóre.
    public private(set) var state: MatchState
    /// Stavy před jednotlivými body (nejstarší první) – zásobník pro undo.
    private var history: [MatchState] = []
    /// Odehrané body v pořadí. Body vrácené přes undo tu nejsou.
    public private(set) var points: [PointRecord] = []

    public init(rules: MatchRules = .standard, firstServer: Team = .team1) {
        state = MatchState(rules: rules, firstServer: firstServer)
    }

    /// Obnoví zápas z uloženého seznamu vítězů bodů (např. po pádu aplikace).
    public init(rules: MatchRules, firstServer: Team, replaying winners: [Team]) {
        self.init(rules: rules, firstServer: firstServer)
        for team in winners { scorePoint(for: team) }
    }

    public var rules: MatchRules { state.rules }
    public var isFinished: Bool { state.isFinished }
    public var canUndo: Bool { !history.isEmpty }

    /// Připíše bod. Vrací záznam bodu, nebo `nil`, když je zápas už dohraný.
    @discardableResult
    public mutating func scorePoint(for team: Team) -> PointRecord? {
        guard !state.isFinished, let server = state.server else { return nil }

        let record = PointRecord(
            seq: points.count + 1,
            setNumber: state.setNumber,
            gameNumber: state.gameNumber,
            winner: team,
            server: server,
            isDecidingPoint: state.isDecidingPoint,
            isTiebreak: state.isTiebreak
        )
        history.append(state)
        points.append(record)
        state.scorePoint(for: team)
        return record
    }

    /// Vrátí poslední bod. Vrací `false`, když není co vracet.
    @discardableResult
    public mutating func undo() -> Bool {
        guard let previous = history.popLast() else { return false }
        state = previous
        points.removeLast()
        return true
    }
}
