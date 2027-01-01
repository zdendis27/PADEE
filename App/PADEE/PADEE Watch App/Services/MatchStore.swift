// Ukládání zápasů přímo v hodinkách.
//
// - Rozehraný zápas: po každém bodu se přepíše, takže když aplikace spadne
//   nebo ji systém ukončí, po dalším spuštění se skóre obnoví.
// - Ukončené zápasy: zůstanou tu, dokud iPhone nepotvrdí, že je má
//   (odesílání viz MatchSync.swift).
//
// Zápasy jsou v databázi SwiftData (viz StoredMatch.swift). Poslední nastavení
// pravidel je jen drobná předvolba, pro tu stačí `UserDefaults`.

import Foundation
import PadelEngine
import PadelSync
import SwiftData

/// Rozehraný zápas tak, jak se uloží na disk.
struct SavedMatch: Codable, Equatable {
    /// Id zápasu; stejné id dostane zápas i v Supabase.
    var id: UUID
    var match: PadelMatch
    /// Kdy zápas začal (pro délku zápasu na konci).
    var startedAt: Date
    /// Čas každého bodu, ve stejném pořadí jako `match.points`.
    var pointTimes: [Date]
}

/// Úložiště zápasů. Je to třída (ne `struct`), protože celá aplikace sdílí
/// jednu otevřenou databázi.
final class MatchStore {

    /// Úložiště skutečné aplikace.
    static let shared = MatchStore(container: makeContainer(inMemory: false), defaults: .standard)

    /// Kolik doručených zápasů si hodinky nechají jako zálohu.
    static let keptDeliveredMatches = 20

    private let container: ModelContainer
    /// „Pracovní plocha“ databáze: přes ni se čte a zapisuje.
    private var context: ModelContext { container.mainContext }
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Key {
        static let lastRules = "padee.lastRules"
        static let lastFirstServer = "padee.lastFirstServer"
    }

    init(container: ModelContainer, defaults: UserDefaults) {
        self.container = container
        self.defaults = defaults
    }

    /// Prázdné úložiště jen v paměti, pro testy a náhledy v Xcode.
    static func temporary() -> MatchStore {
        MatchStore(
            container: makeContainer(inMemory: true),
            defaults: UserDefaults(suiteName: "padee.temporary.\(UUID().uuidString)")!
        )
    }

    private static func makeContainer(inMemory: Bool) -> ModelContainer {
        // Jméno odliší databáze v paměti od sebe, jinak by je testy sdílely.
        let name = inMemory ? UUID().uuidString : "PadeeMatches"
        do {
            return try ModelContainer(
                for: StoredMatch.self,
                configurations: ModelConfiguration(name, isStoredInMemoryOnly: inMemory)
            )
        } catch {
            // Databáze nejde otevřít (třeba plný disk). Ať se dá aspoň počítat
            // skóre: pokračujeme s databází v paměti. Kdyby selhala i ta,
            // je v aplikaci chyba, se kterou nic neuděláme.
            print("PADEE: databáze zápasů nejde otevřít: \(error)")
            guard !inMemory else { fatalError("SwiftData nefunguje ani v paměti: \(error)") }
            return makeContainer(inMemory: true)
        }
    }

    // MARK: Rozehraný zápas

    /// Rozehraný zápas, pokud nějaký je.
    func loadCurrentMatch() -> SavedMatch? {
        let newestFirst = SortDescriptor(\StoredMatch.startedAt, order: .reverse)
        let rows = fetch(FetchDescriptor(predicate: #Predicate { $0.endedAt == nil }, sortBy: [newestFirst]))
        // `try?` = když data nejdou načíst (třeba po změně formátu), prostě
        // začneme znovu, místo aby aplikace spadla.
        return rows.first.flatMap { try? decoder.decode(SavedMatch.self, from: $0.payload) }
    }

    func saveCurrentMatch(_ saved: SavedMatch) {
        guard let data = try? encoder.encode(saved) else { return }
        if let row = row(id: saved.id) {
            row.payload = data
        } else {
            context.insert(StoredMatch(id: saved.id, startedAt: saved.startedAt, payload: data))
        }
        persist()
    }

    /// Smaže rozehraný zápas („Zahodit“). Ukončených zápasů se nedotkne.
    func clearCurrentMatch() {
        fetch(FetchDescriptor(predicate: #Predicate { $0.endedAt == nil })).forEach(context.delete)
        persist()
    }

    // MARK: Ukončené zápasy

    /// Z rozehraného zápasu udělá ukončený, který čeká na doručení do iPhonu.
    func complete(_ match: CompletedMatch) {
        guard let data = try? match.encoded() else { return }
        let stored: StoredMatch
        if let existing = row(id: match.id) {
            stored = existing
            stored.payload = data
        } else {
            stored = StoredMatch(id: match.id, startedAt: match.startedAt, payload: data)
            context.insert(stored)
        }
        stored.endedAt = match.endedAt
        persist()
    }

    /// Zápasy, které iPhone ještě nepotvrdil, nejstarší první.
    func undeliveredMatches() -> [CompletedMatch] {
        fetch(FetchDescriptor(
            predicate: #Predicate { $0.endedAt != nil && $0.deliveredAt == nil },
            sortBy: [SortDescriptor(\.startedAt)]
        ))
        .compactMap { try? CompletedMatch.decoded(from: $0.payload) }
    }

    /// iPhone potvrdil přijetí. Zápas si ještě necháme jako zálohu,
    /// ale jen posledních pár, ať databáze neroste donekonečna.
    func markDelivered(id: UUID, at date: Date = .now) {
        guard let row = row(id: id), row.endedAt != nil, row.deliveredAt == nil else { return }
        row.deliveredAt = date
        persist()

        let delivered = fetch(FetchDescriptor(
            predicate: #Predicate { $0.deliveredAt != nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        ))
        delivered.dropFirst(Self.keptDeliveredMatches).forEach(context.delete)
        persist()
    }

    /// Kolik doručených zápasů v databázi zůstává.
    var deliveredCount: Int {
        fetch(FetchDescriptor(predicate: #Predicate { $0.deliveredAt != nil })).count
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

    // MARK: Pomocné

    private func fetch(_ descriptor: FetchDescriptor<StoredMatch>) -> [StoredMatch] {
        do {
            return try context.fetch(descriptor)
        } catch {
            print("PADEE: čtení zápasů selhalo: \(error)")
            return []
        }
    }

    private func row(id: UUID) -> StoredMatch? {
        fetch(FetchDescriptor(predicate: #Predicate { $0.id == id })).first
    }

    /// SwiftData ukládá samo „někdy později“. My chceme mít každý bod na disku
    /// hned, proto zápis vynutíme.
    private func persist() {
        do {
            try context.save()
        } catch {
            print("PADEE: uložení zápasu selhalo: \(error)")
        }
    }
}
