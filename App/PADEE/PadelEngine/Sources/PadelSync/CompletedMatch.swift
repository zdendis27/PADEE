// Dokončený zápas tak, jak ho hodinky pošlou do iPhonu.
//
// Cesta dat:  hodinky (ScoreViewModel) → CompletedMatch → WatchConnectivity
//             → iPhone (fronta) → MatchUpload → Supabase (funkce save_watch_match)
//
// Posíláme jen to nejnutnější: pravidla, kdo podával první a seznam vítězů bodů
// (uvnitř `PadelMatch`), plus čas. Sety a jednotlivé body si iPhone dopočítá
// přehráním zápasu v PadelEngine, takže hodinky a telefon nikdy nemůžou mít
// každý jiné skóre.

import Foundation
import PadelEngine

/// Zápas ukončený na hodinkách (dohraný, nebo uložený jako nedohraný).
public struct CompletedMatch: Codable, Equatable, Sendable, Identifiable {

    /// Jednoznačné id zápasu. Vzniká na hodinkách při startu zápasu a stejné
    /// id dostane i řádek v tabulce `matches`. Díky tomu dvojí doručení
    /// téhož zápasu nevytvoří v databázi dva zápasy.
    public let id: UUID
    /// Pravidla, první podávající a body v pořadí.
    public let match: PadelMatch
    /// Kdy zápas začal.
    public let startedAt: Date
    /// Kdy zápas skončil (u dohraného zápasu čas posledního bodu).
    public let endedAt: Date
    /// Čas každého bodu, ve stejném pořadí jako `match.points`.
    /// Může být prázdné (např. zápas rozehraný ve starší verzi aplikace).
    public let pointTimes: [Date]

    /// Průměrný tep za zápas (tepy za minutu). `nil` = hodinky ho nezměřily,
    /// nebo hráč nepovolil přístup ke Zdraví.
    public let averageHeartRate: Int?
    /// Aktivní kalorie spálené během zápasu (kcal), nebo `nil`.
    public let activeCalories: Int?

    public init(
        id: UUID, match: PadelMatch, startedAt: Date, endedAt: Date, pointTimes: [Date],
        averageHeartRate: Int? = nil, activeCalories: Int? = nil
    ) {
        self.id = id
        self.match = match
        self.startedAt = startedAt
        // Pojistka: konec nesmí být před začátkem (databáze by zápas odmítla),
        // což se může stát třeba po ručním posunu hodin v hodinkách.
        self.endedAt = max(endedAt, startedAt)
        self.pointTimes = pointTimes
        self.averageHeartRate = averageHeartRate
        self.activeCalories = activeCalories
    }

    /// Dohrál se zápas až do konce? Jinak jde do databáze jako nedohraný.
    public var isFinished: Bool { match.isFinished }

    // MARK: - Převod na data pro WatchConnectivity

    /// Klíč ve slovníku, který se posílá přes `WCSession.transferUserInfo`.
    public static let userInfoKey = "padee.completedMatch"

    /// Klíč s id zápasu (text). Hodinky podle něj poznají, který zápas z fronty
    /// už se doručil, aniž by musely rozbalovat celý JSON.
    public static let matchIdKey = "padee.matchId"

    /// Zabalí zápas do JSONu (WatchConnectivity umí posílat jen jednoduché typy, např. `Data`).
    public func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// Rozbalí zápas z JSONu. Neplatná data (např. body po konci zápasu)
    /// vyhodí chybu, protože `PadelMatch` se při načtení celý přehraje.
    public static func decoded(from data: Data) throws -> CompletedMatch {
        try JSONDecoder().decode(CompletedMatch.self, from: data)
    }
}
