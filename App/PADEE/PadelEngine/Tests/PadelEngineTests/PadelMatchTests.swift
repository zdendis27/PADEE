// Testy pro undo, záznam bodů a ukládání zápasu.

import Foundation
import Testing
@testable import PadelEngine

@Suite("Undo a záznam bodů")
struct PadelMatchTests {

    @Test("Undo vrátí poslední bod")
    func undoOnePoint() {
        var match = PadelMatch()
        match.scorePoint(for: .team1)
        match.scorePoint(for: .team1)
        let undone = match.undo()
        #expect(undone)
        #expect(match.state.points == TeamScore(team1: 1, team2: 0))
        #expect(match.points.count == 1)
    }

    @Test("Undo funguje i přes hranici gemu a setu")
    func undoAcrossSet() {
        var match = PadelMatch()
        var reference = MatchState()
        // Dohrajeme 5:0 a 40:0, uložíme si stav a dohrajeme set.
        for _ in 0..<23 { match.scorePoint(for: .team1); reference.score(.team1) }
        match.scorePoint(for: .team1) // set je 6:0
        #expect(match.state.completedSets.count == 1)

        match.undo()
        #expect(match.state == reference)
        #expect(match.state.games == TeamScore(team1: 5, team2: 0))
    }

    @Test("Undo vrátí i konec zápasu")
    func undoMatchEnd() {
        var match = PadelMatch(rules: MatchRules(bestOf: .one))
        for _ in 0..<24 { match.scorePoint(for: .team2) }
        #expect(match.isFinished)
        let afterEnd = match.scorePoint(for: .team1)
        #expect(afterEnd == nil) // po konci se nic nepřipíše
        match.undo()
        #expect(!match.isFinished)
    }

    @Test("Undo na začátku zápasu nic nedělá")
    func undoEmpty() {
        var match = PadelMatch()
        #expect(!match.canUndo)
        let undone = match.undo()
        #expect(!undone)
        #expect(match.state == MatchState())
    }

    @Test("Záznam bodu má správné pořadí, set, gem a podávajícího")
    func pointRecord() throws {
        var match = PadelMatch(firstServer: .team2)
        for _ in 0..<4 { match.scorePoint(for: .team1) } // 1. gem
        let scored = match.scorePoint(for: .team2)
        let record = try #require(scored)
        #expect(record.seq == 5)
        #expect(record.setNumber == 1)
        #expect(record.gameNumber == 2)
        #expect(record.winner == .team2)
        #expect(record.server == .team1) // ve 2. gemu podává team1
        #expect(!record.isDecidingPoint)
        #expect(!record.isTiebreak)
    }

    @Test("Golden Point a tiebreak jsou v záznamu označené")
    func pointRecordFlags() throws {
        var match = PadelMatch()
        for team in [Team.team1, .team1, .team1, .team2, .team2, .team2] { match.scorePoint(for: team) }
        let golden = match.scorePoint(for: .team1)
        #expect(golden?.isDecidingPoint == true)

        // Dohrajeme do 6:6 a zahrajeme bod v tiebreaku.
        var tiebreakMatch = PadelMatch()
        var games = TeamScore.zero
        while games.total < 12 {
            let team: Team = games.team1 <= games.team2 ? .team1 : .team2
            for _ in 0..<4 { tiebreakMatch.scorePoint(for: team) }
            games[team] += 1
        }
        let scored = tiebreakMatch.scorePoint(for: .team1)
        let record = try #require(scored)
        #expect(record.isTiebreak)
        #expect(record.gameNumber == 13)
    }

    @Test("Obnovení ze seznamu bodů dá stejný zápas")
    func replay() {
        let winners: [Team] = (0..<70).map { $0 % 3 == 0 ? .team2 : .team1 }
        var live = PadelMatch(rules: .standard, firstServer: .team2)
        for team in winners { live.scorePoint(for: team) }

        let restored = PadelMatch(rules: .standard, firstServer: .team2, replaying: winners)
        #expect(restored == live)
        #expect(restored?.pointWinners == winners)
    }

    @Test("Obnovení odmítne body po konci zápasu")
    func replayRejectsPointsAfterEnd() {
        let winners = Array(repeating: Team.team1, count: 24 + 1) // set 6:0 + bod navíc
        let restored = PadelMatch(rules: MatchRules(bestOf: .one), firstServer: .team1, replaying: winners)
        #expect(restored == nil)
    }

    @Test("Zápas jde uložit do JSON a načíst zpět (Codable)")
    func codableRoundTrip() throws {
        var match = PadelMatch(rules: MatchRules(deuceRule: .starPoint, finalSet: .superTiebreak))
        for _ in 0..<10 { match.scorePoint(for: .team1) }

        let data = try JSONEncoder().encode(match)
        let decoded = try JSONDecoder().decode(PadelMatch.self, from: data)
        #expect(decoded == match)
        #expect(decoded.canUndo) // undo funguje i po načtení
    }

    @Test("Načtení odmítne neplatná pravidla", arguments: [
        #"{"rules":{"bestOf":2,"deuceRule":"goldenPoint","tiebreakAtSixAll":true,"finalSet":"fullSet"},"firstServer":1,"pointWinners":[]}"#,
        #"{"rules":{"bestOf":3,"deuceRule":"cokoli","tiebreakAtSixAll":true,"finalSet":"fullSet"},"firstServer":1,"pointWinners":[]}"#,
        #"{"rules":{"bestOf":3,"deuceRule":"goldenPoint","tiebreakAtSixAll":true,"finalSet":"fullSet"},"firstServer":3,"pointWinners":[]}"#,
        #"{"rules":{"bestOf":3,"deuceRule":"goldenPoint","tiebreakAtSixAll":true,"finalSet":"fullSet"},"firstServer":1,"pointWinners":[1,0]}"#,
    ])
    func decodingRejectsInvalidData(json: String) {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(PadelMatch.self, from: Data(json.utf8))
        }
    }

    @Test("Načtení odmítne body po konci zápasu")
    func decodingRejectsPointsAfterEnd() throws {
        var match = PadelMatch(rules: MatchRules(bestOf: .one))
        for _ in 0..<24 { match.scorePoint(for: .team1) }
        var json = String(decoding: try JSONEncoder().encode(match), as: UTF8.self)
        json = json.replacingOccurrences(of: "\"pointWinners\":[", with: "\"pointWinners\":[1,") // 25. bod po konci
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(PadelMatch.self, from: Data(json.utf8))
        }
    }
}
