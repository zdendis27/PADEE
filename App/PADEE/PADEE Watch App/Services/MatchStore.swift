// Ukládání rozehraného zápasu a posledních pravidel přímo v hodinkách.
//
// Proč: když aplikace spadne nebo ji systém ukončí uprostřed zápasu,
// po dalším spuštění se skóre obnoví. `PadelMatch` je `Codable` a ukládá
// jen pravidla a seznam vítězů bodů, takže zápis je malý a vždy platný.
//
// Synchronizace s iPhonem a Supabase přijde v dalším úkolu; tady jde jen
// o lokální „pojistku“.

import Foundation
import PadelEngine

/// Rozehraný zápas tak, jak se uloží na disk.
struct SavedMatch: Codable, Equatable {
    var match: PadelMatch
    /// Kdy zápas začal (pro délku zápasu na konci).
    var startedAt: Date
}

/// Jednoduché úložiště nad `UserDefaults`.
///
/// `UserDefaults` se předává v `init`, takže testy můžou použít vlastní
/// oddělenou instanci a nepřepíšou data skutečné aplikace.
struct MatchStore {
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Key {
        static let currentMatch = "padee.currentMatch"
        static let lastRules = "padee.lastRules"
        static let lastFirstServer = "padee.lastFirstServer"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: Rozehraný zápas

    /// Rozehraný zápas, pokud nějaký je.
    func loadCurrentMatch() -> SavedMatch? {
        guard let data = defaults.data(forKey: Key.currentMatch) else { return nil }
        // `try?` = když data nejdou načíst (třeba po změně formátu), prostě
        // začneme znovu, místo aby aplikace spadla.
        return try? decoder.decode(SavedMatch.self, from: data)
    }

    func saveCurrentMatch(_ saved: SavedMatch) {
        guard let data = try? encoder.encode(saved) else { return }
        defaults.set(data, forKey: Key.currentMatch)
    }

    func clearCurrentMatch() {
        defaults.removeObject(forKey: Key.currentMatch)
    }

    // MARK: Poslední nastavení („Stejně jako minule“)

    /// Pravidla a podávající z posledního zápasu, nebo `nil`, pokud se ještě nehrálo.
    func loadLastSetup() -> (rules: MatchRules, firstServer: Team)? {
        guard let data = defaults.data(forKey: Key.lastRules),
              let rules = try? decoder.decode(MatchRules.self, from: data) else { return nil }
        let server = Team(rawValue: defaults.integer(forKey: Key.lastFirstServer)) ?? .team1
        return (rules, server)
    }

    func saveLastSetup(rules: MatchRules, firstServer: Team) {
        guard let data = try? encoder.encode(rules) else { return }
        defaults.set(data, forKey: Key.lastRules)
        defaults.set(firstServer.rawValue, forKey: Key.lastFirstServer)
    }
}
