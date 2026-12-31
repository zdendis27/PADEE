// Zápas v databázi hodinek (SwiftData).
//
// SwiftData je databáze od Applu přímo v zařízení. Třída s `@Model` je
// zároveň tabulka: každý objekt = jeden řádek, každá vlastnost = sloupec.
// Všechno funguje bez signálu i bez iPhonu.
//
// Jeden zápas projde třemi stavy:
//   rozehraný   endedAt == nil                       (průběžně se přepisuje)
//   čeká        endedAt != nil, deliveredAt == nil   (iPhone ho ještě nemá)
//   doručený    deliveredAt != nil                   (iPhone přijetí potvrdil)

import Foundation
import SwiftData

@Model
final class StoredMatch {
    /// Id zápasu, stejné jako v iPhonu a v Supabase. `.unique` = databáze
    /// nedovolí dva řádky se stejným id.
    @Attribute(.unique) var id: UUID
    var startedAt: Date
    /// Kdy zápas skončil; `nil` = ještě se hraje.
    var endedAt: Date?
    /// Kdy iPhone potvrdil přijetí; `nil` = ještě ne.
    var deliveredAt: Date?
    /// Obsah zápasu jako JSON: u rozehraného `SavedMatch`, u ukončeného
    /// `CompletedMatch`. Body nedáváme do vlastní tabulky, protože zápas se
    /// vždy načítá celý a `PadelMatch` si při načtení ověří, že dává smysl.
    var payload: Data

    init(id: UUID, startedAt: Date, payload: Data) {
        self.id = id
        self.startedAt = startedAt
        self.payload = payload
    }
}
