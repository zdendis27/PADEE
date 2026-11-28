// Pravidla zápasu, která si hráč nastaví na hodinkách před začátkem hry.

/// Nastavení pravidel jednoho zápasu.
///
/// Všechno je hodnotový typ (`struct`), takže se pravidla dají snadno uložit
/// (`Codable`), porovnat (`Equatable`) a poslat mezi hodinkami a telefonem.
public struct MatchRules: Equatable, Hashable, Codable, Sendable {

    /// Co se stane, když je v gemu stav 40:40 (shoda, „deuce“).
    public enum DeuceRule: String, CaseIterable, Codable, Sendable {
        /// Klasické výhody: gem vyhraje, kdo získá dva body v řadě po shodě.
        case advantage
        /// Golden Point: při 40:40 se hraje jediný rozhodující bod.
        case goldenPoint
        /// Star Point (pravidlo FIP od 2026): dvakrát se hraje na výhody,
        /// při třetí shodě rozhoduje jediný bod.
        case starPoint

        /// Kolikátá shoda v gemu už je rozhodující bod. `nil` = nikdy.
        var decidingDeuce: Int? {
            switch self {
            case .advantage: nil
            case .goldenPoint: 1
            case .starPoint: 3
            }
        }
    }

    /// Jak se hraje rozhodující set (např. třetí set při 1:1 na sety).
    public enum FinalSetFormat: String, CaseIterable, Codable, Sendable {
        /// Normální set do 6 gemů (s tiebreakem podle `tiebreakAtSixAll`).
        case fullSet
        /// Místo setu se hraje super tiebreak do 10 bodů (rozdíl 2).
        case superTiebreak
    }

    /// Na kolik setů se hraje: 1, 3 nebo 5 (zápas vyhraje, kdo získá většinu).
    public var bestOfSets: Int
    /// Pravidlo pro shodu 40:40.
    public var deuceRule: DeuceRule
    /// `true` = při 6:6 se hraje tiebreak do 7. `false` = set se hraje,
    /// dokud někdo nevede o dva gemy (např. 8:6).
    public var tiebreakAtSixAll: Bool
    /// Formát rozhodujícího setu.
    public var finalSet: FinalSetFormat

    /// Kolik gemů je potřeba na výhru setu.
    public static let gamesPerSet = 6
    /// Do kolika bodů se hraje tiebreak za stavu 6:6.
    public static let tiebreakPoints = 7
    /// Do kolika bodů se hraje super tiebreak.
    public static let superTiebreakPoints = 10

    public init(
        bestOfSets: Int = 3,
        deuceRule: DeuceRule = .goldenPoint,
        tiebreakAtSixAll: Bool = true,
        finalSet: FinalSetFormat = .fullSet
    ) {
        // `precondition` zastaví program při chybě programátora (např. bestOfSets = 2).
        precondition([1, 3, 5].contains(bestOfSets), "bestOfSets musí být 1, 3 nebo 5")
        self.bestOfSets = bestOfSets
        self.deuceRule = deuceRule
        self.tiebreakAtSixAll = tiebreakAtSixAll
        self.finalSet = finalSet
    }

    /// Výchozí pravidla: na 3 sety, Golden Point, tiebreak při 6:6, celý třetí set.
    /// Odpovídá výchozím hodnotám v tabulce `matches` (golden_point, tiebreak, planned_sets).
    public static let standard = MatchRules()

    /// Kolik setů musí tým vyhrát, aby vyhrál zápas (2 z 3, 3 z 5).
    public var setsToWin: Int { bestOfSets / 2 + 1 }
}
