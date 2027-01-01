// Cvičení (workout) během zápasu přes HealthKit.
//
// K čemu to je:
// - Hodinky měří tep a kalorie a zápas se počítá do kroužků aktivity.
// - Dokud cvičení běží, zůstane padee na displeji i po sklopení zápěstí
//   (Always-On) a systém aplikaci neuspí.
//
// Hlavní postavy z HealthKitu:
//   HKHealthStore         vstup do databáze Zdraví, řeší oprávnění
//   HKWorkoutSession      běžící cvičení (zapíná senzory)
//   HKLiveWorkoutBuilder  sbírá naměřená data a na konci z nich uloží cvičení
//
// Když hráč přístup ke Zdraví nepovolí nebo cokoli selže, chybu jen zapíšeme
// do logu. Počítání skóre na cvičení nikdy nezávisí.

import Foundation
import HealthKit

/// Co se za zápas naměřilo. `nil` = neznáme.
struct WorkoutSummary: Equatable {
    var averageHeartRate: Int?
    var activeCalories: Int?
}

/// Cokoli, co umí měřit zápas. V testech je místo HealthKitu jednoduchá náhrada.
protocol WorkoutTracking: AnyObject {
    /// Dosud naměřené hodnoty.
    var summary: WorkoutSummary { get }
    /// Začne nové cvičení (na začátku zápasu).
    func start(at date: Date)
    /// Po novém spuštění aplikace naváže na cvičení, které běželo před pádem.
    func recover(for situation: WorkoutRecovery)
    /// Obrazovka konce zápasu: přestane měřit, ale jde se vrátit do hry.
    func pause()
    func resume()
    /// Uloží cvičení do Zdraví.
    func finish(at date: Date)
    /// Zahodí cvičení bez uložení.
    func discard()
}

/// V jakém stavu se aplikace po spuštění ocitla.
enum WorkoutRecovery {
    /// Pokračuje se v rozehraném zápase.
    case playing
    /// Je vidět konec zápasu, čeká se na rozhodnutí hráče.
    case summary
    /// Žádný zápas není; případné osiřelé cvičení se má uložit a ukončit.
    case noMatch
}

final class HealthWorkoutTracker: NSObject, WorkoutTracking {

    static let shared = HealthWorkoutTracker()

    private let healthStore = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    /// Spouštění cvičení je asynchronní (čeká se třeba na povolení od hráče).
    /// Úlohu si pamatujeme, abychom ji při zahození zápasu mohli zrušit.
    private var startTask: Task<Void, Never>?
    /// Ukládání předchozího cvičení. HealthKit dovolí jen jedno cvičení
    /// najednou, takže další začne až po něm.
    private var finishTask: Task<Void, Never>?
    /// Má být cvičení pozastavené? Platí i pro cvičení, které se teprve spouští.
    private var isPaused = false
    private var pausedAt: Date?

    private let heartRate = HKQuantityType(.heartRate)
    private let activeEnergy = HKQuantityType(.activeEnergyBurned)

    // MARK: - Naměřené hodnoty

    var summary: WorkoutSummary {
        let beatsPerMinute = HKUnit.count().unitDivided(by: .minute())
        let pulse = builder?.statistics(for: heartRate)?.averageQuantity()?.doubleValue(for: beatsPerMinute)
        let energy = builder?.statistics(for: activeEnergy)?.sumQuantity()?.doubleValue(for: .kilocalorie())
        return WorkoutSummary(
            averageHeartRate: pulse.map { Int($0.rounded()) },
            activeCalories: energy.map { Int($0.rounded()) }
        )
    }

    // MARK: - Průběh

    func start(at date: Date) {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        isPaused = false
        pausedAt = nil
        run { try await self.beginWorkout(at: date) }
    }

    func recover(for situation: WorkoutRecovery) {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        isPaused = situation == .summary
        pausedAt = isPaused ? .now : nil
        run {
            let recovered = try await self.healthStore.recoverActiveWorkoutSession()
            try Task.checkCancellation()
            if let recovered {
                self.adopt(recovered)
                if situation == .noMatch { self.finish(at: .now) }
            } else if situation == .playing {
                // Cvičení se nedochovalo, měříme aspoň zbytek zápasu.
                try await self.beginWorkout(at: .now)
            }
        }
    }

    func pause() {
        isPaused = true
        pausedAt = .now
        session?.pause()
    }

    func resume() {
        isPaused = false
        pausedAt = nil
        if session != nil {
            session?.resume()
        } else if startTask == nil {
            // Zápas z obrazovky konce po restartu, kdy už žádné cvičení neběželo.
            start(at: .now)
        }
    }

    func finish(at date: Date) {
        // Cvičení nesmí skončit dřív než jeho poslední událost (pozastavení).
        let end = max(date, pausedAt ?? date)
        guard let (session, builder) = detach() else { return }

        finishTask = Task {
            do {
                session.stopActivity(with: end)
                try await builder.endCollection(at: end)
                // Název, pod kterým se cvičení ukáže v aplikaci Kondice.
                try await builder.addMetadata([HKMetadataKeyWorkoutBrandName: "Padel"])
                _ = try await builder.finishWorkout()
            } catch {
                print("PADEE: cvičení se nepodařilo uložit: \(error)")
            }
            // Až úplně nakonec: tím hodinky vypnou senzory a režim cvičení.
            session.end()
        }
    }

    func discard() {
        guard let (session, builder) = detach() else { return }
        session.end()
        builder.discardWorkout()
    }

    // MARK: - Pomocné

    /// Spustí asynchronní práci a pohlídá chyby.
    private func run(_ work: @escaping () async throws -> Void) {
        startTask?.cancel()
        let previous = finishTask
        startTask = Task {
            await previous?.value
            do {
                try Task.checkCancellation()
                try await work()
            } catch is CancellationError {
                return // zápas mezitím skončil, startTask už patří někomu jinému
            } catch {
                print("PADEE: cvičení se nepodařilo spustit: \(error)")
            }
            if !Task.isCancelled { startTask = nil }
        }
    }

    private func beginWorkout(at date: Date) async throws {
        // Poprvé ukáže systémovou obrazovku s povolením, pak už jen projde.
        try await healthStore.requestAuthorization(
            toShare: [HKQuantityType.workoutType()],
            read: [heartRate, activeEnergy]
        )
        try Task.checkCancellation()

        // Padel mezi sporty HealthKitu není; tenis má nejpodobnější pohyb.
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .tennis
        configuration.locationType = .unknown

        let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
        adopt(session)
        session.startActivity(with: date)
        if isPaused { session.pause() }
        try await builder?.beginCollection(at: date)
    }

    /// Převezme cvičení (nové i obnovené) a připojí k němu sběr dat.
    private func adopt(_ session: HKWorkoutSession) {
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(
            healthStore: healthStore,
            workoutConfiguration: session.workoutConfiguration
        )
        session.delegate = self
        self.session = session
        self.builder = builder
        if isPaused, session.state == .running { session.pause() }
        if !isPaused, session.state == .paused { session.resume() }
    }

    /// Odpojí běžící cvičení, aby další zápas mohl začít s čistým stavem.
    private func detach() -> (HKWorkoutSession, HKLiveWorkoutBuilder)? {
        startTask?.cancel()
        startTask = nil
        isPaused = false
        pausedAt = nil
        defer {
            session = nil
            builder = nil
        }
        guard let session, let builder else { return nil }
        return (session, builder)
    }
}

// Delegát je povinný, ale stačí nám zapisovat chyby. Systém ho volá na
// vedlejším vlákně, proto `nonisolated`.
extension HealthWorkoutTracker: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {}

    /// Typicky když hráč uprostřed zápasu spustí cvičení v jiné aplikaci.
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        print("PADEE: cvičení se přerušilo: \(error)")
    }
}
