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
                VStack(spacing: 14) {
                    header
                    idCard
                    HStack(spacing: 10) {
                        StatNumber(value: "\(stats.matchesPlayed)", label: "zápasů").padeeCard(padding: 14)
                        StatNumber(value: stats.winRate.map(PadeeFormat.percent) ?? "–", label: "výher").padeeCard(padding: 14)
                        StatNumber(value: streakText, label: "série").padeeCard(padding: 14)
                    }
                    statsCard
                    signOutCard
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .jungleBackground(.profile)
            .refreshable { await history.load() }
            // Profil nemá nadpis v liště, jméno je velké přímo v obsahu.
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    /// Jméno z profilu; dokud ho hráč nevyplní, „Hráč“ (i pro iniciálu).
    private var displayName: String {
        guard let name = profile?.displayName, !name.isEmpty else { return "Hráč" }
        return name
    }

    /// Velké kolečko s iniciálou, jméno a úroveň.
    private var header: some View {
        VStack(spacing: 6) {
            Text(String(displayName.prefix(1)))
                .font(.system(size: 34, weight: .bold))
                .frame(width: 76, height: 76)
                .background(PadeeTheme.green, in: .circle)
                .foregroundStyle(PadeeTheme.lime)
            Text(displayName)
                .font(.title2.bold())
            if let level = profile?.level {
                Text(level.title)
                    .font(.subheadline)
                    .foregroundStyle(PadeeTheme.secondaryText)
            }
        }
        .padding(.top, 24)
        .accessibilityElement(children: .combine)
    }

    /// Karta s PADEE ID a tlačítkem Sdílet (kamarád si podle ID přidá hráče).
    @ViewBuilder
    private var idCard: some View {
        if let padeeId = profile?.padeeId {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    // Značka se píše vždy malými písmeny („padee“), proto tu
                    // není celý popisek verzálkami jako dřív.
                    Text("Moje padee ID")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.5)
                        .foregroundStyle(PadeeTheme.secondaryText)
                    Text(padeeId)
                        .font(.system(size: 30, weight: .heavy, design: .monospaced))
                        .textSelection(.enabled) // dlouhým podržením jde zkopírovat
                }
                Spacer()
                ShareLink(item: "Přidej si mě v padee, moje ID je \(padeeId).") {
                    Text("Sdílet")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(PadeeTheme.green, in: .capsule)
                        .foregroundStyle(.white)
                }
            }
            .padeeCard()
        }
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Statistiky").font(.subheadline.weight(.semibold))
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 14) {
                GridRow {
                    StatNumber(value: "\(stats.wins):\(stats.losses)", label: "výhry:prohry")
                    StatNumber(value: "\(stats.setsWon):\(stats.setsLost)", label: "sety")
                    StatNumber(value: "\(stats.gamesWon):\(stats.gamesLost)", label: "gamy")
                }
            }
        }
        .padeeCard()
    }

    private var signOutCard: some View {
        VStack(spacing: 6) {
            Button("Odhlásit se", role: .destructive) {
                Task { await auth.signOut() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let message = auth.errorMessage {
                Text(message).font(.footnote).foregroundStyle(.red)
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
