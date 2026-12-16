//
//  HomeView.swift
//  PADEE
//
//  P1 Domů (první jednoduchá verze): pozdrav, poslední zápas a stav
//  nahrávání z hodinek. Feed kamarádů přijde s přáteli (T13).
//

import SwiftUI

struct HomeView: View {
    let history: MatchHistoryViewModel
    let profile: Profile?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Ahoj, \(profile?.displayName ?? "hráči")!")
                        .font(.title2.bold())

                    if let match = history.latestMatch, let userId = history.userId {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Poslední zápas")
                                .font(.subheadline.weight(.semibold))
                            NavigationLink(value: match) {
                                MatchRow(match: match, userId: userId)
                                    .padding(.horizontal, -18) // řádek má vlastní okraje
                            }
                            .buttonStyle(.plain)
                        }
                        .padeeCard()
                    }

                    WatchSyncStatusView()
                        .padeeCard()
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .background(PadeeTheme.background)
            .navigationTitle("Domů")
            .refreshable { await history.load() }
            .navigationDestination(for: MatchRecord.self) { match in
                if let userId = history.userId {
                    MatchDetailView(viewModel: MatchDetailViewModel(match: match, userId: userId))
                }
            }
        }
    }
}

/// Stav nahrávání zápasů z hodinek do Supabase.
struct WatchSyncStatusView: View {
    @Environment(MatchSyncService.self) private var matchSync

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Zápasy z hodinek", systemImage: "applewatch")
                .font(.subheadline.weight(.semibold))
            if matchSync.pendingCount > 0 {
                Text("Čeká na nahrání: \(matchSync.pendingCount)")
                Button("Nahrát teď") {
                    Task { await matchSync.uploadPending() }
                }
                .tint(PadeeTheme.green)
            } else if let date = matchSync.lastUploadAt {
                Text("Vše nahráno · naposledy \(PadeeFormat.dayAndTime(date).lowercased())")
                    .foregroundStyle(PadeeTheme.secondaryText)
            } else {
                Text("Žádný zápas nečeká na nahrání.")
                    .foregroundStyle(PadeeTheme.secondaryText)
            }
            if let message = matchSync.errorMessage {
                Text(message).font(.footnote).foregroundStyle(.red)
            }
        }
        .font(.subheadline)
    }
}
