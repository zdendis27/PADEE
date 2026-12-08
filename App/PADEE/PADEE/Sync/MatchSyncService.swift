//
//  MatchSyncService.swift
//  PADEE
//
//  Nahrávání zápasů z hodinek do Supabase.
//
//  Postup:
//  1. `PhoneMatchReceiver` přijme zápas z hodinek → `receive(_:)`.
//  2. Zápas se uloží do fronty (`MatchOutbox`), aby se neztratil.
//  3. `uploadPending()` zkusí nahrát všechno z fronty. Volá se po přijetí
//     zápasu, po přihlášení a při každém návratu do aplikace.
//  4. Nahraný zápas se z fronty smaže. Nepovedené nahrání zůstane ve frontě
//     a zkusí se příště znovu.
//

import Foundation
import Observation
import PadelSync
import Supabase

/// Cokoli, co umí nahrát zápas. Testy použijí falešnou verzi bez sítě.
protocol MatchUploading {
    /// Je uživatel přihlášený (bez přihlášení databáze zápas nepřijme)?
    var canUpload: Bool { get }
    func upload(_ match: MatchUpload) async throws
}

@Observable
final class MatchSyncService {

    /// Kolik zápasů čeká na nahrání.
    private(set) var pendingCount = 0
    /// Kdy se naposledy povedlo nahrát zápas. Pamatuje si to i po restartu
    /// aplikace (UserDefaults), aby bylo vidět, že synchronizace proběhla.
    private(set) var lastUploadAt: Date? {
        didSet { defaults.set(lastUploadAt, forKey: Self.lastUploadKey) }
    }
    /// Chyba posledního pokusu o nahrání (pro zobrazení v aplikaci).
    private(set) var errorMessage: String?

    @ObservationIgnored private let outbox: MatchOutbox
    @ObservationIgnored private let uploader: MatchUploading
    @ObservationIgnored private let defaults: UserDefaults
    private static let lastUploadKey = "padee.lastMatchUploadAt"
    @ObservationIgnored private var receiver: PhoneMatchReceiver?
    /// Běží právě nahrávání? Zabrání dvěma souběžným pokusům o stejný zápas.
    @ObservationIgnored private var isUploading = false

    init(
        outbox: MatchOutbox = .standard(),
        uploader: MatchUploading = SupabaseMatchUploader(),
        defaults: UserDefaults = .standard
    ) {
        self.outbox = outbox
        self.uploader = uploader
        self.defaults = defaults
        pendingCount = outbox.load().count
        lastUploadAt = defaults.object(forKey: Self.lastUploadKey) as? Date
    }

    /// Zapne příjem zápasů z hodinek. Volá se jednou při startu aplikace.
    func startReceivingFromWatch() {
        guard receiver == nil else { return }
        let receiver = PhoneMatchReceiver { [weak self] match in
            self?.receive(match)
        }
        receiver.activate()
        self.receiver = receiver
    }

    /// Přijatý zápas: uložit do fronty a hned zkusit nahrát.
    func receive(_ match: CompletedMatch) {
        outbox.add(match)
        pendingCount = outbox.load().count
        Task { await uploadPending() }
    }

    /// Nahraje všechny zápasy z fronty, nejstarší první.
    func uploadPending() async {
        guard !isUploading, uploader.canUpload else { return }
        isUploading = true
        defer { isUploading = false }

        for match in outbox.load() {
            do {
                try await uploader.upload(MatchUpload(match))
                outbox.remove(id: match.id)
                lastUploadAt = .now
                errorMessage = nil
            } catch {
                // Typicky chybí internet. Zápas zůstane ve frontě a zkusí se
                // příště; další zápasy teď nezkoušíme, nejspíš by selhaly taky.
                errorMessage = "Zápas se nepodařilo nahrát: \(error.localizedDescription)"
                break
            }
        }
        pendingCount = outbox.load().count
    }
}

/// Nahrávání do Supabase přes databázovou funkci `save_watch_match`.
///
/// Funkce uloží zápas, sety i body v jedné transakci: buď se uloží všechno,
/// nebo nic. Když stejný zápas přijde podruhé, funkce ho přeskočí.
/// Viz supabase/migrations/20261208120000_ulozeni_zapasu_z_hodinek.sql.
struct SupabaseMatchUploader: MatchUploading {

    /// Parametry funkce; název `p_match` musí sedět s parametrem v SQL.
    // `nonisolated`: data se kódují mimo hlavní vlákno (viz Profile.swift).
    nonisolated private struct Params: Encodable, Sendable {
        let p_match: MatchUpload
    }

    var canUpload: Bool {
        SupabaseManager.client.auth.currentSession != nil
    }

    func upload(_ match: MatchUpload) async throws {
        try await SupabaseManager.client
            .rpc("save_watch_match", params: Params(p_match: match))
            .execute()
    }
}
