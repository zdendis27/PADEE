// ViewModel obrazovky W2 (nastavení zápasu).
//
// Drží pravidla, která si hráč vybírá před začátkem hry.
// Výchozí hodnoty: Golden Point a celý třetí set s tiebreakem
// (`MatchRules.standard`), přepnout jde na výhody / Star Point
// a na super tiebreak.

import Observation
import PadelEngine

@Observable
final class MatchSetupViewModel {
    /// Pravidla zápasu. Jednotlivé volby níže je upravují.
    var rules: MatchRules
    /// Kdo podává první gem.
    var firstServer: Team

    init(rules: MatchRules = .standard, firstServer: Team = .team1) {
        self.rules = rules
        self.firstServer = firstServer
    }

    /// Volba „rozhodující set“ má smysl jen u zápasu na víc setů.
    var showsFinalSetOption: Bool {
        rules.bestOf != .one
    }
}
