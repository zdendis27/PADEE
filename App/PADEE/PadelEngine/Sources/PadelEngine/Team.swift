// Základní stavební kameny: tým a skóre „dvojice čísel“ pro oba týmy.

/// Jeden ze dvou týmů na kurtu.
///
/// `rawValue` odpovídá sloupcům `team` / `winner_team` v databázi (1 nebo 2),
/// takže se dá rovnou ukládat do Supabase.
public enum Team: Int, CaseIterable, Codable, Sendable {
    case team1 = 1
    case team2 = 2

    /// Druhý tým (soupeř).
    public var opponent: Team {
        self == .team1 ? .team2 : .team1
    }
}

/// Dvojice čísel, jedno pro každý tým (body, gemy nebo sety).
///
/// Díky `subscript` se dá psát `score[team] += 1` místo `if team == .team1 { … } else { … }`.
public struct TeamScore: Equatable, Hashable, Codable, Sendable {
    public var team1: Int
    public var team2: Int

    public init(team1: Int = 0, team2: Int = 0) {
        self.team1 = team1
        self.team2 = team2
    }

    /// Nulové skóre 0:0.
    public static let zero = TeamScore()

    public subscript(team: Team) -> Int {
        get { team == .team1 ? team1 : team2 }
        set {
            if team == .team1 { team1 = newValue } else { team2 = newValue }
        }
    }

    /// Součet obou čísel (např. kolik gemů se v setu už odehrálo).
    public var total: Int { team1 + team2 }

    /// Náskok daného týmu (může být i záporný).
    public func lead(of team: Team) -> Int {
        self[team] - self[team.opponent]
    }
}
