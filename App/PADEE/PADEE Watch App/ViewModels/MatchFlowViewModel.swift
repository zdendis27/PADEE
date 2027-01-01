// Řídí, která obrazovka hodinek je právě vidět: start → hra → konec.
//
// Obrazovky W1 (start) a W2 (nastavení) jsou v jednom NavigationStacku,
// hra (W3) a konec (W4) se zobrazují samostatně přes celou obrazovku,
// aby na kurtu nešlo omylem odejít gestem „zpět“.

import Foundation
import Observation
import PadelEngine
import PadelSync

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
    @ObservationIgnored private let workout: WorkoutTracking

    /// Kolik uložených zápasů ještě čeká na iPhone (řádek na úvodní obrazovce).
    private(set) var pendingCount = 0

    /// Po jak dlouhé pauze už rozehraný zápas nepovažujeme za probíhající.
    static let staleAfter: TimeInterval = 3 * 60 * 60

    init(
        store: MatchStore = .shared,
        haptics: HapticPlaying = WatchHaptics(),
        sender: MatchSending = WatchMatchSender.shared,
        workout: WorkoutTracking = HealthWorkoutTracker.shared,
        now: Date = .now
    ) {
        self.store = store
        self.haptics = haptics
        self.sender = sender
        self.workout = workout
        restoreMatch(now: now)
        connectSender()
        deliverPending()
    }

    /// Byl uložený rozehraný zápas? Pokračujeme v něm.
    ///
    /// Dohraný (ale neuložený) zápas nebo zápas, na který se dlouho nesáhlo,
    /// otevřeme rovnou na obrazovce konce. Hráč ho tam uloží, zahodí, nebo se
    /// vrátí do hry, a mezitím se zbytečně neměří tep.
    private func restoreMatch(now: Date) {
        guard let saved = store.loadCurrentMatch() else {
            workout.recover(for: .noMatch)
            return
        }
        let score = ScoreViewModel(restoring: saved, store: store, haptics: haptics)
        let isStale = now.timeIntervalSince(score.lastActivity) > Self.staleAfter
        if score.isFinished || isStale {
            screen = .summary(score)
            workout.recover(for: .summary)
        } else {
            screen = .playing(score)
            workout.recover(for: .playing)
        }
    }

    /// Napojí se na zprávy od odesílače.
    private func connectSender() {
        // `[weak self]`: odesílač žije déle než ViewModel a nemá ho držet v paměti.
        sender.onDelivered = { [weak self] id in
            guard let self else { return }
            store.markDelivered(id: id)
            pendingCount = store.undeliveredMatches().count
        }
        sender.onReachable = { [weak self] in self?.deliverPending() }
    }

    /// Pošle (znovu) zápasy, u kterých iPhone ještě nepotvrdil přijetí.
    private func deliverPending() {
        let pending = store.undeliveredMatches()
        pendingCount = pending.count
        pending.forEach(sender.send)
    }

    /// Nastavení z minulého zápasu pro tlačítko „Stejně jako minule“.
    var lastSetup: (rules: MatchRules, firstServer: Team)? {
        store.loadLastSetup()
    }

    /// Začne nový zápas s danými pravidly.
    func startMatch(rules: MatchRules, firstServer: Team) {
        store.saveLastSetup(rules: rules, firstServer: firstServer)
        let score = ScoreViewModel(rules: rules, firstServer: firstServer, store: store, haptics: haptics)
        workout.start(at: score.startedAt)
        screen = .playing(score)
    }

    /// Ze hry na obrazovku konce (po posledním bodu, nebo předčasně ze stavového pruhu).
    func showSummary(for score: ScoreViewModel) {
        workout.pause()
        screen = .summary(score)
    }

    /// Co hodinky za zápas naměřily (pro obrazovku konce).
    var workoutSummary: WorkoutSummary { workout.summary }

    /// Z obrazovky konce zpátky do hry (nedohraný zápas nebo omylem zadaný poslední bod).
    func resume(_ score: ScoreViewModel) {
        workout.resume()
        screen = .playing(score)
    }

    /// „Uložit“: uloží zápas v hodinkách, pošle ho do iPhonu (a ten ho nahraje
    /// do Supabase) a vrátí se na start. Nedohraný zápas se uloží jako nedohraný.
    func save(_ score: ScoreViewModel, now: Date = .now) {
        let completed = score.completedMatch(now: now, workout: workout.summary)
        // Nejdřív na disk, teprve potom odeslat: kdyby aplikace mezi tím
        // spadla, zápas se pošle při příštím spuštění.
        store.complete(completed)
        pendingCount = store.undeliveredMatches().count
        sender.send(completed)
        workout.finish(at: completed.endedAt)
        screen = .start
    }

    /// „Zahodit“: zápas se nikam neposílá, jen se smaže z hodinek
    /// (a cvičení se neuloží do Zdraví).
    func discard() {
        workout.discard()
        store.clearCurrentMatch()
        screen = .start
    }
}
