// Odeslání dokončeného zápasu z hodinek do iPhonu (WatchConnectivity).
//
// Posíláme dvěma cestami zároveň:
// - `sendMessage` doručí zápas hned, ale jen když je iPhone právě dosažitelný
//   (aplikace na telefonu běží a telefon je poblíž). Spolehlivě funguje
//   i v páru simulátorů v Xcode.
// - `transferUserInfo` zařadí data do fronty, kterou spravuje systém.
//   Fronta přežije i ukončení aplikace a doručí se, jakmile to jde
//   (třeba až hráč po zápase dojde ke stolku s telefonem).
// Když dorazí obě kopie, nevadí to: iPhone i databáze poznají stejný zápas
// podle id a podruhé ho neuloží.
//
// Potvrzení: zápas zůstává v databázi hodinek (MatchStore), dokud se nedozvíme,
// že ho aplikace na iPhonu opravdu uložila. Potvrzení (id zápasu) posílá ona
// sama: u `sendMessage` jako odpověď, u fronty stejnou cestou zpátky.
// Nepotvrzené zápasy se pošlou znovu při spuštění a když se iPhone objeví v dosahu.
//
// iPhone zápas přijme v `PhoneMatchReceiver` a nahraje ho do Supabase.

import Foundation
import PadelSync
import WatchConnectivity

/// Cokoli, co umí odeslat dokončený zápas. Díky protokolu můžou testy
/// místo skutečné WatchConnectivity použít falešný odesílač.
protocol MatchSending: AnyObject {
    /// Zavolá se s id zápasu, jakmile ho iPhone přijal.
    var onDelivered: ((UUID) -> Void)? { get set }
    /// Zavolá se, když se iPhone objeví v dosahu.
    var onReachable: (() -> Void)? { get set }
    func send(_ match: CompletedMatch)
}

/// Skutečné odesílání přes WatchConnectivity.
///
/// `NSObject` je potřeba, protože delegát `WCSession` je protokol
/// z Objective-C. Jedna instance (`shared`) na celou aplikaci, protože
/// `WCSession` smí mít jen jednoho delegáta.
final class WatchMatchSender: NSObject, MatchSending, WCSessionDelegate {

    static let shared = WatchMatchSender()

    var onDelivered: ((UUID) -> Void)?
    var onReachable: (() -> Void)?

    /// Zápasy uložené dřív, než se spojení stihlo aktivovat (krátce po startu aplikace).
    private var waiting: [CompletedMatch] = []

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ match: CompletedMatch) {
        guard WCSession.isSupported() else { return }
        if WCSession.default.activationState == .activated {
            transfer(match)
        } else {
            waiting.append(match)
        }
    }

    private func transfer(_ match: CompletedMatch) {
        do {
            let id = match.id.uuidString
            let payload: [String: Any] = [
                CompletedMatch.userInfoKey: try match.encoded(),
                CompletedMatch.matchIdKey: id,
            ]
            let session = WCSession.default
            if session.isReachable {
                // Rychlá cesta. Chybu jen zapíšeme do logu, záložní fronta níže zápas doručí.
                // `@Sendable`: systém oba bloky volá na vedlejším vlákně.
                session.sendMessage(payload, replyHandler: { @Sendable reply in
                    self.confirmDelivery(reply)
                }, errorHandler: { @Sendable error in
                    print("PADEE: přímé odeslání zápasu selhalo: \(error)")
                })
            }
            // Záložní cesta vždy: fronta doručí zápas i později. Jen ho tam
            // nedáváme podruhé, když už v ní z minula čeká.
            let isQueued = session.outstandingUserInfoTransfers.contains {
                $0.userInfo[CompletedMatch.matchIdKey] as? String == id
            }
            if !isQueued { session.transferUserInfo(payload) }
        } catch {
            // Zakódování `CompletedMatch` selhat nemá (jsou to jen čísla a data).
            // Kdyby přece, nechceme kvůli tomu shodit aplikaci na kurtu.
            print("PADEE: zápas se nepodařilo zabalit: \(error)")
        }
    }

    /// Vytáhne z potvrzení id zápasu a předá ho dál na hlavní vlákno.
    nonisolated private func confirmDelivery(_ payload: [String: Any]) {
        guard let text = payload[CompletedMatch.matchIdKey] as? String,
              let id = UUID(uuidString: text) else { return }
        Task { @MainActor in self.onDelivered?(id) }
    }

    // MARK: - WCSessionDelegate

    /// iPhone potvrzuje zápas, který dostal přes frontu `transferUserInfo`.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        confirmDelivery(userInfo)
    }

    /// Přenos z fronty skončil. Úspěch tady schválně neznamená „doručeno“:
    /// systém ho hlásí, i když aplikace na iPhonu zápas ještě neuložila.
    nonisolated func session(
        _ session: WCSession,
        didFinish userInfoTransfer: WCSessionUserInfoTransfer,
        error: (any Error)?
    ) {
        if let error { print("PADEE: přenos zápasu z fronty selhal: \(error)") }
    }

    /// iPhone se objevil v dosahu: dobrá chvíle doposlat, co mu chybí.
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in self.onReachable?() }
    }

    /// Systém volá delegáta na vedlejším vlákně. `nonisolated` říká, že metoda
    /// neběží na hlavním vlákně (výchozí izolace projektu je MainActor),
    /// a proto se na hlavní vlákno vracíme přes `Task { @MainActor in … }`.
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: (any Error)?
    ) {
        guard activationState == .activated else { return }
        Task { @MainActor in
            let pending = self.waiting
            self.waiting.removeAll()
            pending.forEach(self.transfer)
        }
    }
}
