// Testy výpočtu statistik a momenta (čistý Swift, bez sítě).

import Foundation
import Testing
@testable import PADEE

private let me = UUID()

/// Pomocník: dohraný (nebo nedohraný) zápas, kde hraju za tým `myTeam`.
private func match(
    _ sets: [(Int, Int)],
    winner: Int?,
    myTeam: Int = 1,
    daysAgo: Double = 0,
    tiebreaks: [(Int, Int)?] = []
) -> MatchRecord {
    let start = Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86_400)
    return MatchRecord(
        id: UUID(),
        recordedBy: me,
        status: winner == nil ? .abandoned : .finished,
        plannedSets: 3,
        startedAt: start,
        endedAt: start.addingTimeInterval(3600),
        winnerTeam: winner,
        avgHeartRate: nil,
        activeCalories: nil,
        players: [MatchPlayer(team: myTeam, profileId: me, guestName: nil, profile: nil)],
        sets: sets.enumerated().map { index, games in
            let tb = index < tiebreaks.count ? tiebreaks[index] : nil
            return MatchSet(setNumber: index + 1, team1Games: games.0, team2Games: games.1,
                            team1Tiebreak: tb?.0, team2Tiebreak: tb?.1)
        }
    )
}

@Suite("Statistiky hráče")
struct PlayerStatsTests {

    @Test("Bez zápasů jsou statistiky prázdné")
    func empty() {
        let stats = PlayerStats.compute(from: [], userId: me)
        #expect(stats == PlayerStats())
        #expect(stats.winRate == nil)
    }

    @Test("Výhry, prohry, sety a gamy se sčítají z mého pohledu")
    func totals() {
        let matches = [
            match([(6, 4), (6, 3)], winner: 1, daysAgo: 2),            // výhra 2:0
            match([(3, 6), (6, 4), (4, 6)], winner: 2, myTeam: 2, daysAgo: 1), // jsem tým 2 → výhra 2:1
            match([(2, 6), (1, 6)], winner: 2, daysAgo: 0),            // prohra 0:2
        ]
        let stats = PlayerStats.compute(from: matches, userId: me)
        #expect(stats.matchesPlayed == 3)
        #expect(stats.wins == 2)
        #expect(stats.losses == 1)
        #expect(stats.setsWon == 4)
        #expect(stats.setsLost == 3)
        #expect(stats.gamesWon == 12 + 16 + 3)
        #expect(stats.gamesLost == 7 + 13 + 12)
        #expect(stats.winRate == 2.0 / 3.0)
    }

    @Test("Nedohrané zápasy se do statistik nepočítají")
    func unfinishedIgnored() {
        let stats = PlayerStats.compute(from: [match([(4, 2)], winner: nil)], userId: me)
        #expect(stats.matchesPlayed == 0)
        #expect(stats.form.isEmpty)
    }

    @Test("Série počítá výhry i prohry v řadě podle času, ne podle pořadí v poli")
    func streak() {
        let wins = [0.0, 1, 2].map { match([(6, 0), (6, 0)], winner: 1, daysAgo: $0) }
        let oldLoss = match([(0, 6), (0, 6)], winner: 2, daysAgo: 5)
        #expect(PlayerStats.compute(from: wins + [oldLoss], userId: me).streak == 3)

        let newLosses = [0.0, 1].map { match([(0, 6), (0, 6)], winner: 2, daysAgo: $0) }
        #expect(PlayerStats.compute(from: newLosses + wins.map { _ in oldLoss }, userId: me).streak == -5)
    }

    @Test("Forma ukazuje posledních 8 zápasů od nejstaršího")
    func formLength() {
        let matches = (0..<10).map { match([(6, 2)], winner: 1, daysAgo: Double($0)) }
        let stats = PlayerStats.compute(from: matches, userId: me)
        #expect(stats.form.count == 8)
        // Poslední ve formě je nejnovější zápas (daysAgo 0 = první v poli).
        #expect(stats.form.last?.id == matches[0].id)
        #expect(stats.form.first?.gameShare == 0.75)
    }

    @Test("Set 7:6 rozhodne počet gamů, rovnost gamů rozhodne tiebreak")
    func setWinner() {
        #expect(MatchSet(setNumber: 1, team1Games: 7, team2Games: 6, team1Tiebreak: 7, team2Tiebreak: 5).winnerTeam == 1)
        #expect(MatchSet(setNumber: 3, team1Games: 0, team2Games: 1, team1Tiebreak: 8, team2Tiebreak: 10).winnerTeam == 2)
        #expect(MatchSet(setNumber: 1, team1Games: 3, team2Games: 1, team1Tiebreak: nil, team2Tiebreak: nil).winnerTeam == nil)
    }
}

@Suite("Zápas z pohledu hráče")
struct MatchPerspectiveTests {

    @Test("Skóre píše moje gamy první, super tiebreak v hranatých závorkách")
    func scoreline() {
        let m = match([(4, 6), (6, 3), (0, 1)], winner: 2, myTeam: 2, tiebreaks: [nil, nil, (7, 10)])
        #expect(m.scoreline(for: me) == "6:4 3:6 [10:7]")
        #expect(m.didWin(me) == true)
    }

    @Test("Zapisovatel bez řádku v match_players hraje za tým 1")
    func recorderFallback() {
        var m = match([(6, 4)], winner: 1)
        m.players = []
        #expect(m.team(of: me) == 1)
        #expect(m.team(of: UUID()) == nil)
        #expect(m.teamsLine(for: me) == "Ty vs. soupeři")
    }
}

@Suite("Momentum")
struct MomentumTests {

    @Test("Průběžný rozdíl bodů začíná na nule a jde podle pořadí bodů")
    func series() {
        let points = [
            MatchPoint(seq: 2, setNumber: 1, winnerTeam: 2),
            MatchPoint(seq: 1, setNumber: 1, winnerTeam: 1),
            MatchPoint(seq: 3, setNumber: 1, winnerTeam: 1),
            MatchPoint(seq: 4, setNumber: 2, winnerTeam: 1),
        ]
        let leads = Momentum.series(points: points, myTeam: 1).map(\.lead)
        #expect(leads == [0, 1, 0, 1, 2])
        #expect(Momentum.series(points: points, myTeam: 2).map(\.lead) == [0, -1, 0, -1, -2])
    }
}
