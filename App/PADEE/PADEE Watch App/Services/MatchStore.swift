// Ukládání rozehraného zápasu a posledních pravidel přímo v hodinkách.
//
// Proč: když aplikace spadne nebo ji systém ukončí uprostřed zápasu,
// po dalším spuštění se skóre obnoví. `PadelMatch` je `Codable` a ukládá
// jen pravidla a seznam vítězů bodů, takže zápis je malý a vždy platný.
//
// Dokončený zápas odtud odchází do iPhonu (viz MatchSync.swift); tady jde
// jen o lokální „pojistku“ během hry.

import Foundation
import PadelEngine

/// Rozehraný zápas tak, jak se uloží na disk.
struct SavedMatch: Codable, Equatable {
    /// Id zápasu; stejné id dostane zápas i v Supabase.
    var id: UUID
    var match: PadelMatch
    /// Kdy zápas začal (pro délku zápasu na konci).
    var startedAt: Date
    /// Čas každého bodu, ve stejném pořadí jako `match.points`.
    var pointTimes: [Date]

    init(id: UUID = UUID(), match: PadelMatch, startedAt: Date, pointTimes: [Date] = []) {
        self.id = id
        self.match = match
        self.startedAt = startedAt
        self.pointTimes = pointTimes
    }

    /// Vlastní načtení kvůli zápasům uloženým starší verzí aplikace,
    /// která ještě neukládala `id` a `pointTimes`. Místo chyby (a ztráty
    /// rozehraného zápasu) jim doplníme výchozí hodnoty.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        match = try container.decode(PadelMatch.self, forKey: .match)
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        pointTimes = try container.decodeIfPresent([Date].self, forKey: .pointTimes) ?? []
    }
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
