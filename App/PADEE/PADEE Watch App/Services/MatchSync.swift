// Odeslání dokončeného zápasu z hodinek do iPhonu (WatchConnectivity).
//
// Proč `transferUserInfo` a ne `sendMessage`:
// - `sendMessage` funguje jen tehdy, když iPhone je právě dosažitelný
//   (aplikace na telefonu běží a telefon je poblíž).
// - `transferUserInfo` zařadí data do fronty, kterou spravuje systém.
//   Fronta přežije i ukončení aplikace a doručí se, jakmile to jde
//   (třeba až hráč po zápase dojde ke stolku s telefonem).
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
            let data = try match.encoded()
            WCSession.default.transferUserInfo([CompletedMatch.userInfoKey: data])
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
