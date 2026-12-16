//
//  Match.swift
//  PADEE
//
//  Modely zápasu, jak je vrací Supabase. Odpovídají tabulkám `matches`,
//  `match_players`, `sets` a `points` (viz supabase/migrations/).
//
//  Jeden dotaz vrátí zápas i s hráči a sety najednou: PostgREST umí
//  „vnořit“ související tabulky, pokud mezi nimi vede cizí klíč.
//

import Foundation

/// Stav zápasu. Hodnoty odpovídají enumu `match_status` v databázi.
nonisolated enum MatchStatus: String, Codable, Sendable {
    case inProgress = "in_progress"
    case finished
    case abandoned
}

/// Jeden zápas i s hráči a sety.
///
/// `nonisolated` + `Sendable`: data se dekódují mimo hlavní vlákno
/// (stejně jako `Profile`).
nonisolated struct MatchRecord: Decodable, Identifiable, Sendable, Hashable {
    let id: UUID
    /// Kdo zápas zapsal (typicky hráč s hodinkami).
    let recordedBy: UUID
    let status: MatchStatus
    let plannedSets: Int
    let startedAt: Date
    let endedAt: Date?
    /// Vítězný tým (1 nebo 2), u nedohraného zápasu nil.
    let winnerTeam: Int?
    let avgHeartRate: Int?
    let activeCalories: Int?
    var players: [MatchPlayer]
    var sets: [MatchSet]

    enum CodingKeys: String, CodingKey {
        case id, status, sets
        case recordedBy = "recorded_by"
        case plannedSets = "planned_sets"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case winnerTeam = "winner_team"
        case avgHeartRate = "avg_heart_rate"
        case activeCalories = "active_calories"
        case players = "match_players"
    }

    /// Sloupce pro `select(...)`. Závorky = vnořené tabulky,
    /// `profile:profiles(...)` = připoj profil hráče a pojmenuj ho `profile`.
    static let selectColumns = """
        id, recorded_by, status, planned_sets, started_at, ended_at, winner_team, \
        avg_heart_rate, active_calories, \
        match_players(team, profile_id, guest_name, profile:profiles(display_name, padee_id)), \
        sets(set_number, team1_games, team2_games, team1_tiebreak, team2_tiebreak)
        """
}

/// Hráč v zápase: buď registrovaný (má profil), nebo host (jen jméno).
nonisolated struct MatchPlayer: Decodable, Sendable, Hashable {
    let team: Int
    let profileId: UUID?
    let guestName: String?
    let profile: PlayerName?

    /// Jen jméno a PADEE ID z tabulky `profiles`, víc tu nepotřebujeme.
    nonisolated struct PlayerName: Decodable, Sendable, Hashable {
        let displayName: String?
        let padeeId: String

        enum CodingKeys: String, CodingKey {
            case displayName = "display_name"
            case padeeId = "padee_id"
        }
    }

    enum CodingKeys: String, CodingKey {
        case team, profile
        case profileId = "profile_id"
        case guestName = "guest_name"
    }

    /// Jméno k zobrazení: jméno z profilu, jinak PADEE ID, jinak jméno hosta.
    var name: String {
        profile?.displayName ?? profile?.padeeId ?? guestName ?? "Hráč"
    }
}

/// Výsledek jednoho setu (gamy obou týmů, případně body tiebreaku).
nonisolated struct MatchSet: Decodable, Sendable, Hashable {
    let setNumber: Int
    let team1Games: Int
    let team2Games: Int
    let team1Tiebreak: Int?
    let team2Tiebreak: Int?

    enum CodingKeys: String, CodingKey {
        case setNumber = "set_number"
        case team1Games = "team1_games"
        case team2Games = "team2_games"
        case team1Tiebreak = "team1_tiebreak"
        case team2Tiebreak = "team2_tiebreak"
    }

    /// Kolik gamů získal daný tým (1 nebo 2).
    func games(of team: Int) -> Int { team == 1 ? team1Games : team2Games }

    /// Text setu z pohledu týmu `mine`: „6:4“, u super tiebreaku body „[10:7]“.
    func text(for mine: Int) -> String {
        let theirs = mine == 1 ? 2 : 1
        if max(team1Games, team2Games) <= 1, let t1 = team1Tiebreak, let t2 = team2Tiebreak {
            // Super tiebreak místo třetího setu: ukládá se jako 1:0 v gamech
            // a skutečné body jsou v tiebreaku.
            let (my, other) = mine == 1 ? (t1, t2) : (t2, t1)
            return "[\(my):\(other)]"
        }
        return "\(games(of: mine)):\(games(of: theirs))"
    }

    /// Kdo set vyhrál, nebo nil, když ještě není rozhodnutý (nedohraný zápas).
    /// Při rovnosti gamů rozhoduje tiebreak.
    var winnerTeam: Int? {
        if team1Games != team2Games {
            // Set je vyhraný až od 6 gamů (nebo 7 po 6:6). U nedohraného setu
            // 3:1 ještě nikdo nevyhrál, ale pro statistiky to stačí nepočítat.
            guard max(team1Games, team2Games) >= 6 || team1Tiebreak != nil else { return nil }
            return team1Games > team2Games ? 1 : 2
        }
        if let t1 = team1Tiebreak, let t2 = team2Tiebreak, t1 != t2 {
            return t1 > t2 ? 1 : 2
        }
        return nil
    }
}

/// Jeden odehraný bod (tabulka `points`). Načítá se jen v detailu zápasu.
nonisolated struct MatchPoint: Decodable, Sendable, Equatable {
    let seq: Int
    let setNumber: Int
    let winnerTeam: Int

    enum CodingKeys: String, CodingKey {
        case seq
        case setNumber = "set_number"
        case winnerTeam = "winner_team"
    }
}

// MARK: - Zápas z pohledu přihlášeného hráče

nonisolated extension MatchRecord {

    /// Za který tým hrál daný hráč. Když v seznamu hráčů chybí, ale zápas
    /// zapsal on, bereme tým 1 (tak ho ukládá `save_watch_match`).
    func team(of userId: UUID) -> Int? {
        if let player = players.first(where: { $0.profileId == userId }) {
            return player.team
        }
        return recordedBy == userId ? 1 : nil
    }

    /// Vyhrál hráč? nil = nedohraný zápas nebo hráč v zápase není.
    func didWin(_ userId: UUID) -> Bool? {
        guard status == .finished, let winnerTeam, let mine = team(of: userId) else { return nil }
        return winnerTeam == mine
    }

    /// Sety seřazené podle pořadí (databáze pořadí nezaručuje).
    var orderedSets: [MatchSet] { sets.sorted { $0.setNumber < $1.setNumber } }

    /// Skóre z pohledu hráče, jeho gamy první: „6:4 3:6 7:5“.
    func scoreline(for userId: UUID) -> String {
        let mine = team(of: userId) ?? 1
        let text = orderedSets.map { $0.text(for: mine) }.joined(separator: " ")
        return text.isEmpty ? "0:0" : text
    }

    /// Spoluhráči (bez hráče samotného) a soupeři.
    func partners(of userId: UUID) -> [MatchPlayer] {
        let mine = team(of: userId) ?? 1
        return players.filter { $0.team == mine && $0.profileId != userId }
    }

    func opponents(of userId: UUID) -> [MatchPlayer] {
        let mine = team(of: userId) ?? 1
        return players.filter { $0.team != mine }
    }

    /// Krátký popis týmů do seznamu: „s Janou vs. Petr + Martin“.
    /// Zápasy z hodinek zatím jména nemají (přibudou s přáteli v T13).
    func teamsLine(for userId: UUID) -> String {
        let partners = partners(of: userId).map(\.name)
        let opponents = opponents(of: userId).map(\.name)
        let us = partners.isEmpty ? "Ty" : "Ty + " + partners.joined(separator: " + ")
        let them = opponents.isEmpty ? "soupeři" : opponents.joined(separator: " + ")
        return "\(us) vs. \(them)"
    }

    /// Délka zápasu, pokud známe konec a dává smysl.
    /// Nad 5 hodin jde skoro jistě o chybu v datech (zápas ukončený až
    /// při pozdější synchronizaci), tak délku raději neukazujeme.
    var duration: TimeInterval? {
        guard let endedAt else { return nil }
        let seconds = endedAt.timeIntervalSince(startedAt)
        return (0...5 * 3600).contains(seconds) ? seconds : nil
    }
}
