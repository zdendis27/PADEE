// České názvy pravidel pro zobrazení na hodinkách.
//
// PadelEngine o textech nic neví (je to čistá logika), proto si názvy
// přidáváme až tady v aplikaci pomocí `extension`.

import PadelEngine

extension MatchRules.DeuceRule {
    /// Název pravidla pro shodu 40:40.
    var title: String {
        switch self {
        case .goldenPoint: "Golden Point"
        case .advantage: "Výhody"
        case .starPoint: "Star Point"
        }
    }
}

extension MatchRules.FinalSetFormat {
    /// Jak se hraje rozhodující set.
    var title: String {
        switch self {
        case .fullSet: "Celý set"
        case .superTiebreak: "Super tiebreak"
        }
    }
}

extension MatchRules.BestOf {
    /// Formát zápasu, např. „2 vítězné sety“.
    var title: String {
        switch self {
        case .one: "1 set"
        case .three: "2 vítězné sety"
        case .five: "3 vítězné sety"
        }
    }

    /// Krátká verze pro řádek v nastavení.
    var shortTitle: String {
        switch self {
        case .one: "1 set"
        case .three: "2 sety"
        case .five: "3 sety"
        }
    }
}

extension Team {
    /// Tým 1 jsme vždycky „my“ (hráč s hodinkami), tým 2 jsou „oni“.
    var title: String {
        self == .team1 ? "My" : "Oni"
    }
}
