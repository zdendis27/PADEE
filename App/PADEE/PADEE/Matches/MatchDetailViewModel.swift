//
//  MatchDetailViewModel.swift
//  PADEE
//
//  ViewModel pro detail zápasu (P3). Zápas samotný už máme ze seznamu,
//  dotahujeme jen body pro graf momenta.
//

import Foundation
import Observation

@Observable
final class MatchDetailViewModel {

    let match: MatchRecord
    let userId: UUID

    /// Průběh zápasu pro graf. Prázdný, dokud se body nenačtou.
    private(set) var momentum: [MomentumPoint] = []
    /// Kolik bodů se v zápase odehrálo.
    private(set) var pointCount: Int?
    private(set) var errorMessage: String?

    @ObservationIgnored private let repository: MatchRepository

    init(match: MatchRecord, userId: UUID, repository: MatchRepository = SupabaseMatchRepository()) {
        self.match = match
        self.userId = userId
        self.repository = repository
    }

    /// Náš tým (1 nebo 2).
    var myTeam: Int { match.team(of: userId) ?? 1 }

    /// Nadpis nad skóre: „Výhra“, „Prohra“, nebo „Nedohraný“.
    var resultTitle: String {
        switch match.didWin(userId) {
        case true?: "Výhra"
        case false?: "Prohra"
        case nil: "Nedohraný"
        }
    }

    /// Text ke sdílení (tlačítko Sdílet).
    var shareText: String {
        "\(resultTitle) \(match.scoreline(for: userId)) · \(match.teamsLine(for: userId)) · zapsáno v padee"
    }

    func loadPoints() async {
        do {
            let points = try await repository.fetchPoints(matchId: match.id)
            pointCount = points.count
            momentum = Momentum.series(points: points, myTeam: myTeam)
        } catch is CancellationError {
        } catch {
            errorMessage = "Průběh zápasu se nepodařilo načíst."
        }
    }
}
