//
//  MatchOutbox.swift
//  PADEE
//
//  Fronta zápasů z hodinek, které ještě nejsou v Supabase.
//
//  Proč fronta: zápas z hodinek může dorazit, když telefon nemá signál
//  nebo hráč není přihlášený. Zápas si proto nejdřív uložíme do souboru
//  a smažeme ho až po úspěšném nahrání. Nic se tak neztratí ani po
//  ukončení aplikace.
//

import Foundation
import PadelSync

/// Fronta uložená jako jeden JSON soubor (pole `CompletedMatch`).
///
/// Zápasů ve frontě bývá jen pár, takže stačí celý soubor načíst a zapsat znovu.
struct MatchOutbox {
    let fileURL: URL

    /// Výchozí umístění: složka Application Support aplikace (uživatel ji nevidí,
    /// systém ji zálohuje a nemaže jako mezipaměť).
    static func standard() -> MatchOutbox {
        let folder = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return MatchOutbox(fileURL: folder.appending(path: "match-outbox.json"))
    }

    /// Všechny zápasy čekající na nahrání, nejstarší první.
    func load() -> [CompletedMatch] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        // Poškozený soubor raději ignorujeme, než aby aplikace spadla.
        return (try? JSONDecoder().decode([CompletedMatch].self, from: data)) ?? []
    }

    /// Přidá zápas. Když už ve frontě je (hodinky ho poslaly dvakrát), nahradí ho.
    func add(_ match: CompletedMatch) {
        var matches = load().filter { $0.id != match.id }
        matches.append(match)
        save(matches)
    }

    /// Odebere zápas po úspěšném nahrání.
    func remove(id: UUID) {
        save(load().filter { $0.id != id })
    }

    private func save(_ matches: [CompletedMatch]) {
        guard let data = try? JSONEncoder().encode(matches) else { return }
        // `.atomic` = zapíše se nejdřív do dočasného souboru a ten se pak
        // přejmenuje. Při pádu uprostřed zápisu tak zůstane starý celý soubor.
        try? data.write(to: fileURL, options: .atomic)
    }
}
