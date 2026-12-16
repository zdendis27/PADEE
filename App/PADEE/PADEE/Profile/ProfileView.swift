//
//  ProfileView.swift
//  PADEE
//
//  P6 Profil: PADEE ID, celkové statistiky a odhlášení.
//

import SwiftUI

struct ProfileView: View {
    let auth: AuthViewModel
    let profile: Profile?
    let history: MatchHistoryViewModel

    private var stats: PlayerStats { history.stats }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    identityCard
                    statsCard
                    Button("Odhlásit se", role: .destructive) {
                        Task { await auth.signOut() }
                    }
                    .padding(.top, 8)
                    if let message = auth.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .background(PadeeTheme.background)
            .navigationTitle("Profil")
            .refreshable { await history.load() }
        }
    }

    private var identityCard: some View {
        VStack(spacing: 8) {
            Text(String((profile?.displayName ?? "P").prefix(1)))
                .font(.title.bold())
                .frame(width: 72, height: 72)
                .background(PadeeTheme.green, in: .circle)
                .foregroundStyle(PadeeTheme.lime)
            Text(profile?.displayName ?? "Hráč")
                .font(.title3.bold())
            if let level = profile?.level {
                Text(level.title).foregroundStyle(PadeeTheme.secondaryText)
            }
            if let padeeId = profile?.padeeId {
                VStack(spacing: 2) {
                    Text("Tvoje PADEE ID")
                        .font(.caption)
                        .foregroundStyle(PadeeTheme.secondaryText)
                    Text(padeeId)
                        .font(.system(.title, design: .monospaced).bold())
                        .textSelection(.enabled) // dlouhým podržením jde zkopírovat
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padeeCard()
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Statistiky").font(.subheadline.weight(.semibold))
            // Mřížka 3 × 2 čísel.
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 14) {
                GridRow {
                    StatNumber(value: "\(stats.matchesPlayed)", label: "zápasů")
                    StatNumber(value: "\(stats.wins):\(stats.losses)", label: "výhry:prohry")
                    StatNumber(value: stats.winRate.map(PadeeFormat.percent) ?? "–", label: "úspěšnost")
                }
                GridRow {
                    StatNumber(value: "\(stats.setsWon):\(stats.setsLost)", label: "sety")
                    StatNumber(value: "\(stats.gamesWon):\(stats.gamesLost)", label: "gamy")
                    StatNumber(value: streakText, label: "série")
                }
            }
        }
        .padeeCard()
    }

    /// „3 V“ = tři výhry v řadě, „2 P“ = dvě prohry v řadě.
    private var streakText: String {
        switch stats.streak {
        case 0: "–"
        case 1...: "\(stats.streak) V"
        default: "\(-stats.streak) P"
        }
    }
}
