//
//  PlayerStats.swift
//  PADEE
//
//  Výpočet statistik hráče ze seznamu jeho zápasů.
//  Čistý Swift bez UI a bez sítě, takže se dá snadno otestovat
//  (viz PADEETests/PlayerStatsTests.swift).
//

import Foundation

/// Souhrnné statistiky hráče. Počítají se jen dohrané zápasy.
nonisolated struct PlayerStats: Equatable, Sendable {
    var matchesPlayed = 0
    var wins = 0
    var losses = 0
    var setsWon = 0
    var setsLost = 0
    var gamesWon = 0
    var gamesLost = 0
    /// Aktuální série: kladné číslo = výhry v řadě, záporné = prohry v řadě.
    var streak = 0
    /// Posledních několik zápasů pro graf formy, od nejstaršího po nejnovější.
    var form: [FormEntry] = []

    /// Jeden sloupec v grafu formy.
    nonisolated struct FormEntry: Equatable, Sendable, Identifiable {
        let id: UUID
        let won: Bool
        /// Podíl vyhraných gamů v zápase (0…1). Určuje výšku sloupce.
        let gameShare: Double
    }

    /// Procento výher (0…1), nebo nil, když hráč ještě nic nedohrál.
    var winRate: Double? {
        matchesPlayed == 0 ? nil : Double(wins) / Double(matchesPlayed)
    }

    /// Kolik zápasů ukazuje graf formy (podle wireframu P2).
    static let formLength = 8

    /// Spočítá statistiky z pohledu hráče `userId`.
    /// - Parameter matches: zápasy v libovolném pořadí.
    static func compute(from matches: [MatchRecord], userId: UUID) -> PlayerStats {
        var stats = PlayerStats()

        // Od nejstaršího po nejnovější, ať se série a forma počítají v čase.
        let finished = matches
            .filter { $0.didWin(userId) != nil }
            .sorted { $0.startedAt < $1.startedAt }

        for match in finished {
            guard let won = match.didWin(userId), let mine = match.team(of: userId) else { continue }
            let theirs = mine == 1 ? 2 : 1

            stats.matchesPlayed += 1
            if won {
                stats.wins += 1
                stats.streak = stats.streak > 0 ? stats.streak + 1 : 1
            } else {
                stats.losses += 1
                stats.streak = stats.streak < 0 ? stats.streak - 1 : -1
            }

            var myGames = 0
            var theirGames = 0
            for set in match.sets {
                myGames += set.games(of: mine)
                theirGames += set.games(of: theirs)
                switch set.winnerTeam {
                case mine?: stats.setsWon += 1
                case theirs?: stats.setsLost += 1
                default: break
                }
            }
            stats.gamesWon += myGames
            stats.gamesLost += theirGames

            let total = myGames + theirGames
            stats.form.append(FormEntry(
                id: match.id,
                won: won,
                gameShare: total == 0 ? 0.5 : Double(myGames) / Double(total)
            ))
        }

        stats.form = Array(stats.form.suffix(formLength))
        return stats
    }
}

// MARK: - Momentum (graf průběhu zápasu)

/// Jeden bod grafu momenta: po `index`-tém bodu vedl hráčův tým o `lead` bodů.
nonisolated struct MomentumPoint: Equatable, Sendable, Identifiable {
    let index: Int
    let lead: Int
    let setNumber: Int
    var id: Int { index }
}

nonisolated enum Momentum {
    /// Průběžný rozdíl bodů z pohledu týmu `myTeam`.
    /// Vyhraný bod = +1, prohraný = −1. Graf začíná na nule.
    static func series(points: [MatchPoint], myTeam: Int) -> [MomentumPoint] {
        var lead = 0
        var result = [MomentumPoint(index: 0, lead: 0, setNumber: points.first?.setNumber ?? 1)]
        for (offset, point) in points.sorted(by: { $0.seq < $1.seq }).enumerated() {
            lead += point.winnerTeam == myTeam ? 1 : -1
            result.append(MomentumPoint(index: offset + 1, lead: lead, setNumber: point.setNumber))
        }
        return result
    }
}
