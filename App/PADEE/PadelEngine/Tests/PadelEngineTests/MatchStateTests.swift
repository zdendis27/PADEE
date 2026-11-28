// Testy logiky skóre. Používáme framework Swift Testing (`@Test`, `#expect`).
// Spuštění: v Terminálu ve složce PadelEngine příkaz `swift test`.

import Testing
@testable import PadelEngine

// MARK: - Gem

@Suite("Body v gemu")
struct GameTests {

    @Test("Nový zápas začíná 0:0 a podává zvolený tým")
    func newMatch() {
        let state = MatchState(firstServer: .team2)
        #expect(state.points == .zero)
        #expect(state.games == .zero)
        #expect(state.setsWon == .zero)
        #expect(state.server == .team2)
        #expect(!state.isFinished)
    }

    @Test("Body se zobrazují jako 15, 30, 40", arguments: [
        (0, "0"), (1, "15"), (2, "30"), (3, "40"),
    ])
    func pointLabels(points: Int, label: String) {
        var state = MatchState()
        state.score(.team1, points)
        #expect(state.pointLabel(for: .team1) == label)
        #expect(state.pointLabel(for: .team2) == "0")
    }

    @Test("Čtyři body v řadě vyhrají gem")
    func winGameToLove() {
        var state = MatchState()
        state.winGame(.team1)
        #expect(state.games == TeamScore(team1: 1, team2: 0))
        #expect(state.points == .zero)
    }

    @Test("Po každém gemu se střídá podání")
    func serverAlternates() {
        var state = MatchState(firstServer: .team1)
        state.winGame(.team1)
        #expect(state.server == .team2)
        state.winGame(.team2)
        #expect(state.server == .team1)
    }
}

// MARK: - Shoda 40:40

@Suite("Golden Point, výhody a Star Point")
struct DeuceTests {

    @Test("Golden Point: při 40:40 rozhoduje jeden bod")
    func goldenPointDecides() {
        var state = MatchState(rules: MatchRules(deuceRule: .goldenPoint))
        state.reachDeuce()
        #expect(state.isDecidingPoint)
        state.score(.team2)
        #expect(state.games == TeamScore(team1: 0, team2: 1))
    }

    @Test("Golden Point se nehlásí dřív než při 40:40")
    func goldenPointOnlyAtDeuce() {
        var state = MatchState(rules: MatchRules(deuceRule: .goldenPoint))
        state.score(.team1, 3)
        state.score(.team2, 2)
        #expect(!state.isDecidingPoint)
    }

    @Test("Výhody: po 40:40 má vedoucí tým AD a pak zpět shoda")
    func advantageAndBackToDeuce() {
        var state = MatchState(rules: MatchRules(deuceRule: .advantage))
        state.reachDeuce()
        #expect(state.isDeuce)
        #expect(!state.isDecidingPoint)

        state.score(.team1)
        #expect(state.advantage == .team1)
        #expect(state.pointLabel(for: .team1) == "AD")
        #expect(state.pointLabel(for: .team2) == "40")

        state.score(.team2)
        #expect(state.isDeuce)
        #expect(state.pointLabel(for: .team1) == "40")
        #expect(state.games == .zero)
    }

    @Test("Výhody: gem vyhraje tým s výhodou, který získá další bod")
    func advantageWins() {
        var state = MatchState(rules: MatchRules(deuceRule: .advantage))
        state.reachDeuce()
        state.score(.team2, 2)
        #expect(state.games == TeamScore(team1: 0, team2: 1))
    }

    @Test("Výhody: dlouhý gem s mnoha shodami nikdy nemá rozhodující bod")
    func advantageNeverDeciding() {
        var state = MatchState(rules: MatchRules(deuceRule: .advantage))
        state.reachDeuce()
        for _ in 0..<10 {
            state.score(.team1)
            state.score(.team2)
            #expect(!state.isDecidingPoint)
        }
        #expect(state.games == .zero)
    }

    @Test("Star Point: dvakrát výhody, při třetí shodě rozhoduje jeden bod")
    func starPoint() {
        var state = MatchState(rules: MatchRules(deuceRule: .starPoint))
        state.reachDeuce()               // 1. shoda
        #expect(!state.isDecidingPoint)
        state.score(.team1); state.score(.team2) // 2. shoda
        #expect(!state.isDecidingPoint)
        state.score(.team2); state.score(.team1) // 3. shoda
        #expect(state.isDecidingPoint)
        state.score(.team1)
        #expect(state.games == TeamScore(team1: 1, team2: 0))
    }
}

// MARK: - Set a tiebreak

@Suite("Sety a tiebreak")
struct SetTests {

    @Test("Set vyhraje tým, který má 6 gemů a vede o 2")
    func setWonSixFour() {
        var state = MatchState()
        state.playGames(6, 4)
        #expect(state.completedSets == [SetResult(games: TeamScore(team1: 6, team2: 4), tiebreak: nil, isSuperTiebreak: false)])
        #expect(state.games == .zero)
        #expect(state.setNumber == 2)
    }

    @Test("Při 6:5 set ještě nekončí, 7:5 ano")
    func sevenFive() {
        var state = MatchState()
        state.playGames(5, 5)
        state.winGame(.team1)
        #expect(state.completedSets.isEmpty)
        #expect(state.games == TeamScore(team1: 6, team2: 5))
        state.winGame(.team1)
        #expect(state.completedSets.first?.games == TeamScore(team1: 7, team2: 5))
    }

    @Test("Při 6:6 začíná tiebreak a body se počítají 1, 2, 3")
    func tiebreakStarts() {
        var state = MatchState()
        state.playGames(6, 6)
        #expect(state.mode == .tiebreak)
        #expect(state.isTiebreak)
        #expect(state.gameNumber == 13)
        state.score(.team1, 5)
        #expect(state.pointLabel(for: .team1) == "5")
        #expect(!state.isDecidingPoint) // v tiebreaku Golden Point neplatí
    }

    @Test("Tiebreak se hraje do 7 s rozdílem dvou bodů")
    func tiebreakWinByTwo() throws {
        var state = MatchState()
        state.playGames(6, 6)
        state.score(.team1, 6)
        state.score(.team2, 6)
        state.score(.team1)                     // 7:6 – ještě ne
        #expect(state.completedSets.isEmpty)
        state.score(.team2); state.score(.team2) // 7:8
        state.score(.team2)                       // 7:9 – konec
        let set = try #require(state.completedSets.first)
        #expect(set.games == TeamScore(team1: 6, team2: 7))
        #expect(set.tiebreak == TeamScore(team1: 7, team2: 9))
        #expect(set.winner == .team2)
    }

    @Test("V tiebreaku se podání střídá po dvou bodech")
    func tiebreakServeRotation() {
        var state = MatchState(firstServer: .team1)
        state.playGames(6, 6) // 12 gemů → tiebreak začíná podávat team1
        var servers: [Team] = []
        for _ in 0..<7 {
            servers.append(state.server!)
            state.score(.team1)
        }
        #expect(servers == [.team1, .team2, .team2, .team1, .team1, .team2, .team2])
    }

    @Test("Po tiebreaku podává tým, který v tiebreaku přijímal jako první")
    func serverAfterTiebreak() {
        var state = MatchState(firstServer: .team1)
        state.playGames(6, 6)
        state.score(.team2, 7)
        #expect(state.completedSets.count == 1)
        #expect(state.server == .team2)
    }

    @Test("Bez tiebreaku se set hraje na rozdíl dvou gemů (8:6)")
    func advantageSet() {
        var state = MatchState(rules: MatchRules(tiebreakAtSixAll: false))
        state.playGames(6, 6)
        #expect(state.mode == .game)
        state.winGame(.team1)
        #expect(state.completedSets.isEmpty)
        state.winGame(.team1)
        #expect(state.completedSets.first?.games == TeamScore(team1: 8, team2: 6))
    }
}

// MARK: - Zápas

@Suite("Celý zápas")
struct MatchTests {

    @Test("Na 3 sety vyhraje zápas, kdo má 2 sety")
    func bestOfThree() {
        var state = MatchState()
        state.winSet(.team1)
        #expect(!state.isFinished)
        state.winSet(.team1)
        #expect(state.winner == .team1)
        #expect(state.server == nil)
    }

    @Test("Počet setů potřebných k výhře", arguments: [
        (MatchRules.BestOf.one, 1), (.three, 2), (.five, 3),
    ])
    func setsToWin(bestOf: MatchRules.BestOf, needed: Int) {
        let rules = MatchRules(bestOf: bestOf)
        #expect(rules.setsToWin == needed)

        var state = MatchState(rules: rules)
        for _ in 0..<(needed - 1) { state.winSet(.team2) }
        #expect(!state.isFinished)
        state.winSet(.team2)
        #expect(state.winner == .team2)
    }

    @Test("Při 1:1 na sety může rozhodnout super tiebreak do 10")
    func superTiebreak() throws {
        var state = MatchState(rules: MatchRules(finalSet: .superTiebreak))
        state.winSet(.team1)
        #expect(state.mode == .game)
        state.winSet(.team2)
        #expect(state.mode == .superTiebreak)

        state.score(.team1, 9)
        state.score(.team2, 9)
        state.score(.team1)            // 10:9 – rozdíl jen 1
        #expect(!state.isFinished)
        state.score(.team1)            // 11:9
        #expect(state.winner == .team1)

        let last = try #require(state.completedSets.last)
        #expect(last.isSuperTiebreak)
        #expect(last.games == TeamScore(team1: 1, team2: 0))
        #expect(last.tiebreak == TeamScore(team1: 11, team2: 9))
        #expect(state.setsSummary == "6:0 0:6 11:9")
    }

    @Test("Rozhodující celý set se hraje normálně, když super tiebreak není zapnutý")
    func fullFinalSet() {
        var state = MatchState(rules: MatchRules(finalSet: .fullSet))
        state.winSet(.team1)
        state.winSet(.team2)
        #expect(state.mode == .game)
        #expect(state.setNumber == 3)
    }

    @Test("Po konci zápasu se další body ignorují")
    func pointsAfterEndIgnored() {
        var state = MatchState()
        state.winSet(.team1)
        state.winSet(.team1)
        let finished = state
        state.score(.team2, 10)
        #expect(state == finished)
    }

    @Test("Souhrn výsledku setů")
    func summary() {
        var state = MatchState()
        state.playGames(6, 4)
        state.playGames(3, 6)
        state.playGames(6, 6)
        state.score(.team1, 7)
        #expect(state.setsSummary == "6:4 3:6 7:6")
        #expect(state.winner == .team1)
    }
}

// MARK: - Zvláštní chvíle

@Suite("Gamebol, brejkbol, setbol, mečbol")
struct SituationTests {

    @Test("Podávající tým při 40:0 má gamebol, soupeř nic")
    func gamePoint() {
        var state = MatchState(firstServer: .team1)
        state.score(.team1, 3)
        #expect(state.situation(for: .team1) == .gamePoint)
        #expect(state.situation(for: .team2) == nil)
    }

    @Test("Přijímající tým při 0:40 má brejkbol")
    func breakPoint() {
        var state = MatchState(firstServer: .team1)
        state.score(.team2, 3)
        #expect(state.situation(for: .team2) == .breakPoint)
    }

    @Test("Při 5:4 a 40:0 je setbol")
    func setPoint() {
        var state = MatchState()
        state.playGames(5, 4)
        state.score(.team1, 3)
        #expect(state.situation(for: .team1) == .setPoint)
    }

    @Test("Ve druhém setu po vyhraném prvním je to mečbol")
    func matchPoint() {
        var state = MatchState()
        state.winSet(.team2)
        state.playGames(0, 5)
        state.score(.team2, 3)
        #expect(state.situation(for: .team2) == .matchPoint)
    }

    @Test("Golden Point je gamebol pro oba týmy")
    func goldenPointBothSides() {
        var state = MatchState(firstServer: .team1)
        state.reachDeuce()
        #expect(state.situation(for: .team1) == .gamePoint)
        #expect(state.situation(for: .team2) == .breakPoint)
    }
}
