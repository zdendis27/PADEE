// Řídí, která obrazovka hodinek je právě vidět: start → hra → konec.
//
// Obrazovky W1 (start) a W2 (nastavení) jsou v jednom NavigationStacku,
// hra (W3) a konec (W4) se zobrazují samostatně přes celou obrazovku,
// aby na kurtu nešlo omylem odejít gestem „zpět“.

import Foundation
import Observation
import PadelEngine

@Observable
final class MatchFlowViewModel {

    /// Co je na obrazovce.
    enum Screen {
        case start
        case playing(ScoreViewModel)
        case summary(ScoreViewModel)
    }

    private(set) var screen: Screen = .start

    @ObservationIgnored private let store: MatchStore
    @ObservationIgnored private let haptics: HapticPlaying
    @ObservationIgnored private let sender: MatchSending

    init(
        store: MatchStore = MatchStore(),
        haptics: HapticPlaying = WatchHaptics(),
        sender: MatchSending = WatchMatchSender.shared
    ) {
        self.store = store
        self.haptics = haptics
        self.sender = sender
        // Byl uložený rozehraný zápas? Pokračujeme v něm.
        if let saved = store.loadCurrentMatch(), !saved.match.isFinished {
            screen = .playing(ScoreViewModel(restoring: saved, store: store, haptics: haptics))
        }
    }

    /// Nastavení z minulého zápasu pro tlačítko „Stejně jako minule“.
    var lastSetup: (rules: MatchRules, firstServer: Team)? {
        store.loadLastSetup()
    }

    /// Začne nový zápas s danými pravidly.
    func startMatch(rules: MatchRules, firstServer: Team) {
        store.saveLastSetup(rules: rules, firstServer: firstServer)
        screen = .playing(ScoreViewModel(rules: rules, firstServer: firstServer, store: store, haptics: haptics))
    }

    /// Ze hry na obrazovku konce (po posledním bodu, nebo předčasně ze stavového pruhu).
    func showSummary(for score: ScoreViewModel) {
        screen = .summary(score)
    }

    /// Z obrazovky konce zpátky do hry (nedohraný zápas nebo omylem zadaný poslední bod).
    func resume(_ score: ScoreViewModel) {
        screen = .playing(score)
    }

    /// „Uložit“: pošle zápas do iPhonu (a ten ho nahraje do Supabase)
    /// a vrátí se na start. Nedohraný zápas se uloží jako nedohraný.
    func save(_ score: ScoreViewModel, endedAt: Date = .now) {
        sender.send(score.completedMatch(endedAt: endedAt))
        store.clearCurrentMatch()
        screen = .start
    }

    /// „Zahodit“: zápas se nikam neposílá, jen se smaže z hodinek.
    func discard() {
        store.clearCurrentMatch()
        screen = .start
    }
}
