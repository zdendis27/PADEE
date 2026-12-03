// Řídí, která obrazovka hodinek je právě vidět: start → hra → konec.
//
// Obrazovky W1 (start) a W2 (nastavení) jsou v jednom NavigationStacku,
// hra (W3) a konec (W4) se zobrazují samostatně přes celou obrazovku,
// aby na kurtu nešlo omylem odejít gestem „zpět“.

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

    init(store: MatchStore = MatchStore(), haptics: HapticPlaying = WatchHaptics()) {
        self.store = store
        self.haptics = haptics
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

    /// Ukončí zápas a vrátí se na start. Uložení do historie (iPhone, Supabase)
    /// doplní úkol synchronizace; zatím se jen uvolní lokální „pojistka“.
    func finish() {
        store.clearCurrentMatch()
        screen = .start
    }
}
