//
//  MatchRepository.swift
//  PADEE
//
//  Načítání zápasů ze Supabase. ViewModely mluví jen s protokolem
//  `MatchRepository`, takže je jde v testech a náhledech (#Preview)
//  nakrmit falešnými daty bez sítě.
//

import Foundation
import Supabase

protocol MatchRepository {
    /// Id přihlášeného hráče (nil = nikdo není přihlášený).
    var currentUserId: UUID? { get }
    /// Zápasy, ve kterých hráč hrál nebo které zapsal, nejnovější první.
    func fetchMyMatches() async throws -> [MatchRecord]
    /// Všechny body jednoho zápasu (pro graf momenta).
    func fetchPoints(matchId: UUID) async throws -> [MatchPoint]
}

/// Jeden řádek z `match_players`, ze kterého potřebujeme jen id zápasu.
nonisolated private struct MatchIdRow: Decodable, Sendable {
    let matchId: UUID
    enum CodingKeys: String, CodingKey { case matchId = "match_id" }
}

struct SupabaseMatchRepository: MatchRepository {

    private var client: SupabaseClient { SupabaseManager.client }

    /// Kolik zápasů načteme najednou. Na první verzi bohatě stačí.
    private let limit = 200

    var currentUserId: UUID? { client.auth.currentSession?.user.id }

    func fetchMyMatches() async throws -> [MatchRecord] {
        guard let userId = currentUserId else { return [] }

        // Pozor: RLS pustí i cizí veřejné zápasy (visibility = public).
        // Proto si nejdřív zjistíme, ve kterých zápasech hráč figuruje…
        let rows: [MatchIdRow] = try await client
            .from("match_players")
            .select("match_id")
            .eq("profile_id", value: userId)
            .limit(limit)
            .execute()
            .value

        // …a pak načteme ty zápasy plus ty, které sám zapsal.
        // Filtr `or` v syntaxi PostgREST: „recorded_by = já NEBO id je v seznamu“.
        var filter = "recorded_by.eq.\(userId.uuidString)"
        if !rows.isEmpty {
            let ids = rows.map(\.matchId.uuidString).joined(separator: ",")
            filter += ",id.in.(\(ids))"
        }

        return try await client
            .from("matches")
            .select(MatchRecord.selectColumns)
            .or(filter)
            .order("started_at", ascending: false)
            .limit(limit)
            .execute()
            .value
    }

    func fetchPoints(matchId: UUID) async throws -> [MatchPoint] {
        try await client
            .from("points")
            .select("seq, set_number, winner_team")
            .eq("match_id", value: matchId)
            .order("seq")
            .execute()
            .value
    }
}

/// Falešná data pro náhledy v Xcode (#Preview) a pro testy.
struct PreviewMatchRepository: MatchRepository {
    var currentUserId: UUID? = PreviewData.me
    var matches: [MatchRecord] = PreviewData.matches

    func fetchMyMatches() async throws -> [MatchRecord] { matches }

    func fetchPoints(matchId: UUID) async throws -> [MatchPoint] {
        // Jednoduchý průběh: chvíli se střídáme, pak to otočíme.
        (1...60).map { MatchPoint(seq: $0, setNumber: $0 <= 30 ? 1 : 2, winnerTeam: $0 % 3 == 0 ? 2 : 1) }
    }
}

enum PreviewData {
    static let me = UUID()

    static func match(
        daysAgo: Double, sets: [(Int, Int)], winner: Int?, partner: String? = nil, opponents: [String] = []
    ) -> MatchRecord {
        let start = Date.now.addingTimeInterval(-daysAgo * 86_400)
        var players = [MatchPlayer(team: 1, profileId: me, guestName: nil, profile: .init(displayName: "Zdeněk", padeeId: "K7Q2M"))]
        if let partner { players.append(MatchPlayer(team: 1, profileId: nil, guestName: partner, profile: nil)) }
        players += opponents.map { MatchPlayer(team: 2, profileId: nil, guestName: $0, profile: nil) }
        return MatchRecord(
            id: UUID(), recordedBy: me, status: winner == nil ? .abandoned : .finished,
            plannedSets: 3, startedAt: start, endedAt: start.addingTimeInterval(72 * 60),
            winnerTeam: winner, avgHeartRate: 142, activeCalories: 610, players: players,
            sets: sets.enumerated().map {
                MatchSet(setNumber: $0.offset + 1, team1Games: $0.element.0, team2Games: $0.element.1,
                         team1Tiebreak: nil, team2Tiebreak: nil)
            }
        )
    }

    static let matches: [MatchRecord] = [
        match(daysAgo: 0, sets: [(6, 4), (6, 3)], winner: 1, partner: "Jana", opponents: ["Petr", "Martin"]),
        match(daysAgo: 2, sets: [(3, 6), (4, 6)], winner: 2, partner: "Ondra", opponents: ["Petra", "Eva"]),
        match(daysAgo: 5, sets: [(6, 3), (2, 6), (7, 5)], winner: 1),
        match(daysAgo: 8, sets: [(4, 2)], winner: nil),
    ]
}
