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
// iPhone zápas přijme v `PhoneMatchReceiver` a nahraje ho do Supabase.

import Foundation
import PadelSync
import WatchConnectivity

/// Cokoli, co umí odeslat dokončený zápas. Díky protokolu můžou testy
/// místo skutečné WatchConnectivity použít falešný odesílač.
protocol MatchSending {
    func send(_ match: CompletedMatch)
}

/// Skutečné odesílání přes WatchConnectivity.
///
/// `NSObject` je potřeba, protože delegát `WCSession` je protokol
/// z Objective-C. Jedna instance (`shared`) na celou aplikaci, protože
/// `WCSession` smí mít jen jednoho delegáta.
final class WatchMatchSender: NSObject, MatchSending, WCSessionDelegate {

    static let shared = WatchMatchSender()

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
            let payload: [String: Any] = [CompletedMatch.userInfoKey: try match.encoded()]
            let session = WCSession.default
            if session.isReachable {
                // Rychlá cesta. Chybu jen zapíšeme do logu, záložní fronta níže zápas doručí.
                session.sendMessage(payload, replyHandler: nil) { error in
                    print("PADEE: přímé odeslání zápasu selhalo: \(error)")
                }
            }
            // Záložní cesta vždy: fronta doručí zápas i později.
            session.transferUserInfo(payload)
        } catch {
            // Zakódování `CompletedMatch` selhat nemá (jsou to jen čísla a data).
            // Kdyby přece, nechceme kvůli tomu shodit aplikaci na kurtu.
            print("PADEE: zápas se nepodařilo zabalit: \(error)")
        }
    }

    // MARK: - WCSessionDelegate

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
