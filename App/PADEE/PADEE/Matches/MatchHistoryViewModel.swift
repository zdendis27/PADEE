//
//  MatchHistoryViewModel.swift
//  PADEE
//
//  ViewModel (MVVM) pro historii zápasů a statistiky (obrazovky P2 Zápasy
//  a P6 Profil). Načte zápasy jednou a obě obrazovky z nich čtou.
//

import Foundation
import Observation

@Observable
final class MatchHistoryViewModel {

    /// Co právě ukazujeme.
    enum LoadState: Equatable {
        case idle        // ještě jsme nenačítali
        case loading     // první načítání (pak už ukazujeme stará data)
        case loaded
        case failed(String)
    }

    /// Filtr seznamu (přepínač pod formou ve wireframu P2).
    enum Filter: String, CaseIterable, Identifiable {
        case all = "Vše"
        case wins = "Výhry"
        case unfinished = "Nedohrané"
        var id: Self { self }
    }

    private(set) var state: LoadState = .idle
    private(set) var matches: [MatchRecord] = []
    private(set) var stats = PlayerStats()
    var filter: Filter = .all

    @ObservationIgnored private let repository: MatchRepository

    init(repository: MatchRepository = SupabaseMatchRepository()) {
        self.repository = repository
    }

    /// Id přihlášeného hráče: podle něj víme, který tým je „náš“.
    var userId: UUID? { repository.currentUserId }

    /// Zápasy po použití filtru.
    var filteredMatches: [MatchRecord] {
        guard let userId else { return [] }
        switch filter {
        case .all: return matches
        case .wins: return matches.filter { $0.didWin(userId) == true }
        case .unfinished: return matches.filter { $0.status != .finished }
        }
    }

    /// Nejnovější zápas (pro obrazovku Domů).
    var latestMatch: MatchRecord? { matches.first }

    /// Načte zápasy ze Supabase a přepočítá statistiky.
    /// Volá se při zobrazení, při stažení seznamu dolů a po nahrání zápasu z hodinek.
    func load() async {
        guard let userId else {
            state = .failed("Nejsi přihlášený.")
            return
        }
        // Při obnovení necháme na obrazovce stará data, jen první načtení ukáže kolečko.
        if matches.isEmpty { state = .loading }
        do {
            let fetched = try await repository.fetchMyMatches()
            matches = fetched
            stats = PlayerStats.compute(from: fetched, userId: userId)
            state = .loaded
        } catch is CancellationError {
            // SwiftUI zrušilo úlohu (obrazovka zmizela). Není to chyba.
        } catch {
            state = .failed("Zápasy se nepodařilo načíst: \(error.localizedDescription)")
        }
    }
}
