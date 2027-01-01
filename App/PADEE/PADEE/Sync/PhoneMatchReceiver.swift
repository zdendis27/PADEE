//
//  PhoneMatchReceiver.swift
//  PADEE
//
//  Příjem dokončených zápasů z Apple Watch (WatchConnectivity).
//
//  Hodinky posílají zápas přes `sendMessage` (hned) a `transferUserInfo`
//  (fronta jako záloha), viz MatchSync.swift v hodinkové aplikaci. Systém ho doručí, i když aplikace na iPhonu
//  zrovna neběží: spustí ji na pozadí a zavolá delegáta níže. Proto se
//  `WCSession` musí aktivovat hned při startu aplikace (v PADEEApp).
//

import Foundation
import PadelSync
import WatchConnectivity

/// Poslouchá `WCSession` a každý přijatý zápas předá dál (do `MatchSyncService`).
final class PhoneMatchReceiver: NSObject, WCSessionDelegate {

    /// Co udělat s přijatým zápasem. Volá se na hlavním vlákně.
    private let onReceive: (CompletedMatch) -> Void

    init(onReceive: @escaping (CompletedMatch) -> Void) {
        self.onReceive = onReceive
        super.init()
    }

    /// Zapne spojení s hodinkami. Na iPadu (bez hodinek) nedělá nic.
    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - WCSessionDelegate
    //
    // Systém volá delegáta na vedlejším vlákně, proto `nonisolated`
    // a návrat na hlavní vlákno přes `Task { @MainActor in … }`.

    /// Zápas z fronty `transferUserInfo` (doručí se i později).
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handle(userInfo)
    }

    /// Zápas poslaný přímo přes `sendMessage` (jen když je iPhone dosažitelný).
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handle(message)
    }

    /// Totéž, ale hodinky čekají na potvrzení. Odpovíme až ve chvíli, kdy je
    /// zápas uložený ve frontě na disku; hodinky ho pak už nemusí posílat znovu.
    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        guard let match = decode(message) else {
            replyHandler([:]) // bez id = nepřijato
            return
        }
        Task { @MainActor in
            self.onReceive(match)
            replyHandler([CompletedMatch.matchIdKey: match.id.uuidString])
        }
    }

    /// Společné zpracování obou cest. Stejný zápas může přijít dvakrát
    /// (jednou každou cestou); fronta i databáze ho poznají podle id.
    nonisolated private func handle(_ payload: [String: Any]) {
        guard let match = decode(payload) else { return }
        Task { @MainActor in
            self.onReceive(match)
            // Zápas je uložený na disku, dáme hodinkám vědět. Potvrzení jde taky
            // frontou, takže dorazí, i když teď hodinky nejsou v dosahu.
            WCSession.default.transferUserInfo([CompletedMatch.matchIdKey: match.id.uuidString])
        }
    }

    /// Vytáhne zápas ze slovníku. Neplatná data (např. jiná verze aplikace
    /// na hodinkách) zahodíme a vrátíme `nil`.
    nonisolated private func decode(_ payload: [String: Any]) -> CompletedMatch? {
        guard let data = payload[CompletedMatch.userInfoKey] as? Data else { return nil }
        do {
            return try CompletedMatch.decoded(from: data)
        } catch {
            print("PADEE: zápas z hodinek nejde přečíst: \(error)")
            return nil
        }
    }

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: (any Error)?
    ) {
        if let error { print("PADEE: WatchConnectivity se nezapnulo: \(error)") }
    }

    /// Na iPhonu jsou povinné i tyhle dvě metody: volají se při přepnutí
    /// na jiné hodinky. Po deaktivaci je potřeba spojení znovu zapnout.
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
}
