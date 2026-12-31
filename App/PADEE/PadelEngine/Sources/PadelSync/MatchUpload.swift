// Dokončený zápas převedený na data pro databázovou funkci `save_watch_match`
// (viz supabase/migrations/20261208120000_ulozeni_zapasu_z_hodinek.sql).
//
// Názvy vlastností v JSONu odpovídají sloupcům v tabulkách `matches`, `sets`
// a `points` (snake_case), takže funkce v databázi je jen přepíše do tabulek.

import Foundation
import PadelEngine

/// Jeden zápas připravený k odeslání do Supabase.
public struct MatchUpload: Codable, Equatable, Sendable {
    public let id: UUID
    /// "finished" (dohraný) nebo "abandoned" (uložený jako nedohraný).
    public let status: String
    public let plannedSets: Int
    /// "advantage", "golden_point" nebo "star_point".
    public let deuceRule: String
    /// Hraje se při 6:6 tiebreak?
    public let tiebreak: Bool
    /// "full_set" nebo "super_tiebreak".
    public let finalSet: String
    public let firstServerTeam: Int
    /// Časy jako text ve formátu ISO 8601 (např. "2026-12-08T18:30:00.123Z"),
    /// kterému PostgreSQL rozumí bez dalšího nastavení.
    public let startedAt: String
    public let endedAt: String
    /// 1 nebo 2; `nil` u nedohraného zápasu.
    public let winnerTeam: Int?
    /// Průměrný tep a aktivní kalorie z HealthKitu; `nil`, když nejsou.
    public let avgHeartRate: Int?
    public let activeCalories: Int?
    public let sets: [SetRow]
    public let points: [PointRow]

    /// Řádek tabulky `sets`.
    public struct SetRow: Codable, Equatable, Sendable {
        public let setNumber: Int
        public let team1Games: Int
        public let team2Games: Int
        public let team1Tiebreak: Int?
        public let team2Tiebreak: Int?

        enum CodingKeys: String, CodingKey {
            case setNumber = "set_number"
            case team1Games = "team1_games"
            case team2Games = "team2_games"
            case team1Tiebreak = "team1_tiebreak"
            case team2Tiebreak = "team2_tiebreak"
        }
    }

    /// Řádek tabulky `points`.
    public struct PointRow: Codable, Equatable, Sendable {
        public let seq: Int
        public let setNumber: Int
        public let gameNumber: Int
        public let winnerTeam: Int
        public let serverTeam: Int
        public let isGoldenPoint: Bool
        public let isTiebreak: Bool
        /// `nil` = čas bodu neznáme, databáze použije konec zápasu.
        public let scoredAt: String?

        enum CodingKeys: String, CodingKey {
            case seq
            case setNumber = "set_number"
            case gameNumber = "game_number"
            case winnerTeam = "winner_team"
            case serverTeam = "server_team"
            case isGoldenPoint = "is_golden_point"
            case isTiebreak = "is_tiebreak"
            case scoredAt = "scored_at"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, status, tiebreak, sets, points
        case plannedSets = "planned_sets"
        case deuceRule = "deuce_rule"
        case finalSet = "final_set"
        case firstServerTeam = "first_server_team"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case winnerTeam = "winner_team"
        case avgHeartRate = "avg_heart_rate"
        case activeCalories = "active_calories"
    }
}

// MARK: - Převod z CompletedMatch

extension MatchUpload {

    /// Připraví data pro databázi z dokončeného zápasu.
    public init(_ completed: CompletedMatch) {
        let match = completed.match
        let rules = match.rules
        let state = match.state

        id = completed.id
        status = completed.isFinished ? "finished" : "abandoned"
        plannedSets = rules.bestOf.rawValue
        deuceRule = rules.deuceRule.databaseValue
        tiebreak = rules.tiebreakAtSixAll
        finalSet = rules.finalSet.databaseValue
        firstServerTeam = match.firstServer.rawValue
        startedAt = Self.timestamp(completed.startedAt)
        endedAt = Self.timestamp(completed.endedAt)
        winnerTeam = state.winner?.rawValue
        // Databáze přijme jen tep 30–250 a nezáporné kalorie. Nesmyslné měření
        // radši vynecháme, aby kvůli němu neodmítla celý zápas.
        avgHeartRate = completed.averageHeartRate.flatMap { (30...250).contains($0) ? $0 : nil }
        activeCalories = completed.activeCalories.flatMap { $0 >= 0 ? $0 : nil }
        sets = Self.setRows(for: match)

        // Časy bodů použijeme, jen když jich je přesně tolik jako bodů.
        // Jinak by se mohly posunout o jeden bod a lhaly by.
        let records = match.points
        let times: [Date?] = completed.pointTimes.count == records.count
            ? completed.pointTimes
            : Array(repeating: nil, count: records.count)
        points = zip(records, times).map { record, time in
            PointRow(
                seq: record.seq,
                setNumber: record.setNumber,
                gameNumber: record.gameNumber,
                winnerTeam: record.winner.rawValue,
                serverTeam: record.server.rawValue,
                isGoldenPoint: record.isDecidingPoint,
                isTiebreak: record.isTiebreak,
                scoredAt: time.map(Self.timestamp)
            )
        }
    }

    /// Sety pro tabulku `sets`: všechny dohrané a u nedohraného zápasu
    /// i rozehraný set, pokud se v něm už hrál aspoň jeden bod.
    static func setRows(for match: PadelMatch) -> [SetRow] {
        let state = match.state
        var rows = state.completedSets.enumerated().map { index, set in
            SetRow(
                setNumber: index + 1,
                team1Games: set.games.team1,
                team2Games: set.games.team2,
                team1Tiebreak: set.tiebreak?.team1,
                team2Tiebreak: set.tiebreak?.team2
            )
        }

        let currentSetStarted = match.points.contains { $0.setNumber == state.setNumber }
        if !state.isFinished, currentSetStarted {
            // V rozehraném tiebreaku uložíme i jeho body.
            let tiebreak = state.isTiebreak ? state.points : nil
            rows.append(SetRow(
                setNumber: state.setNumber,
                team1Games: state.games.team1,
                team2Games: state.games.team2,
                team1Tiebreak: tiebreak?.team1,
                team2Tiebreak: tiebreak?.team2
            ))
        }
        return rows
    }

    /// Datum jako text ISO 8601 s milisekundami v čase UTC.
    static func timestamp(_ date: Date) -> String {
        Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(date)
    }
}

// MARK: - Hodnoty enumů v databázi

extension MatchRules.DeuceRule {
    /// Hodnota enumu `deuce_rule` v databázi.
    var databaseValue: String {
        switch self {
        case .advantage: "advantage"
        case .goldenPoint: "golden_point"
        case .starPoint: "star_point"
        }
    }
}

extension MatchRules.FinalSetFormat {
    /// Hodnota enumu `final_set_format` v databázi.
    var databaseValue: String {
        switch self {
        case .fullSet: "full_set"
        case .superTiebreak: "super_tiebreak"
        }
    }
}
