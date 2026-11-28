// Pomocné funkce, aby testy byly krátké a čitelné.

@testable import PadelEngine

extension MatchState {
    /// Připíše týmu `count` bodů za sebou.
    mutating func score(_ team: Team, _ count: Int = 1) {
        for _ in 0..<count { scorePoint(for: team) }
    }

    /// Týmu vyhraje gem „do nuly“ (4 body). V tiebreaku nepoužívat.
    mutating func winGame(_ team: Team) {
        score(team, 4)
    }

    /// Odehraje gemy tak, aby bylo v setu `team1Games:team2Games`.
    /// Nejdřív se gemy střídají (1:1, 2:2 …), zbytek dohraje vedoucí tým,
    /// takže set neskončí dřív, než chceme (např. 6:3 místo 6:4).
    mutating func playGames(_ team1Games: Int, _ team2Games: Int) {
        let pairs = min(team1Games, team2Games)
        for _ in 0..<pairs {
            winGame(.team1)
            winGame(.team2)
        }
        for _ in 0..<(team1Games - pairs) { winGame(.team1) }
        for _ in 0..<(team2Games - pairs) { winGame(.team2) }
    }

    /// Tým vyhraje celý set 6:0.
    mutating func winSet(_ team: Team) {
        for _ in 0..<6 { winGame(team) }
    }

    /// Dovede gem do stavu 40:40 (3:3 body).
    mutating func reachDeuce() {
        score(.team1, 3)
        score(.team2, 3)
    }
}
