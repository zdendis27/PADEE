//
//  HomeView.swift
//  PADEE
//
//  P1 Domů: zelená karta s míčkem a krátkým shrnutím, poslední zápasy
//  jako velké karty a stav nahrávání z hodinek.
//  Feed kamarádů přijde s přáteli (T13).
//

import SwiftUI

struct HomeView: View {
    let history: MatchHistoryViewModel
    let profile: Profile?

    /// Kolik posledních zápasů ukážeme.
    private let recentCount = 3

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    greetingCard

                    if let userId = history.userId {
                        ForEach(history.matches.prefix(recentCount)) { match in
                            NavigationLink(value: match) {
                                MatchCard(match: match, userId: userId)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    WatchSyncStatusView()
                        .padeeCard()
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .jungleBackground(.home)
            .navigationTitle("Domů")
            .refreshable { await history.load() }
            .navigationDestination(for: MatchRecord.self) { match in
                if let userId = history.userId {
                    MatchDetailView(viewModel: MatchDetailViewModel(match: match, userId: userId))
                }
            }
        }
    }

    /// Zelená karta s míčkem: pozdrav a co se tento týden odehrálo.
    private var greetingCard: some View {
        HStack(spacing: 14) {
            MascotBall(size: 50)
            VStack(alignment: .leading, spacing: 2) {
                // Úzká mezera na konci: tahy písma Caveat přečnívají rámeček textu.
                Text("Ahoj, \(profile?.displayName ?? "hráči")!\u{2009}")
                    .font(.handwritten(26))
                    .foregroundStyle(PadeeTheme.lime)
                Text(weekSummary)
                    .font(.subheadline)
                    .foregroundStyle(.white)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PadeeTheme.green, in: .rect(cornerRadius: PadeeTheme.cardRadius))
    }

    /// „Tento týden: 2 zápasy, 1 výhra.“
    private var weekSummary: String {
        guard let userId = history.userId,
              let weekStart = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start
        else { return "" }
        let thisWeek = history.matches.filter { $0.startedAt >= weekStart }
        if thisWeek.isEmpty {
            return history.matches.isEmpty
                ? "Zapiš první zápas na hodinkách."
                : "Tento týden ještě žádný zápas. Kdy na kurt?"
        }
        let wins = thisWeek.filter { $0.didWin(userId) == true }.count
        return "Tento týden: \(Czech.count(thisWeek.count, "zápas", "zápasy", "zápasů")), "
            + "\(Czech.count(wins, "výhra", "výhry", "výher"))."
    }
}

/// Velká karta zápasu na Domů (jako ve wireframu P1).
private struct MatchCard: View {
    let match: MatchRecord
    let userId: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(PadeeFormat.shortDay(match.startedAt).capitalized(with: PadeeFormat.locale))
                    .font(.footnote)
                    .foregroundStyle(PadeeTheme.secondaryText)
                Spacer()
                ResultChip(won: match.didWin(userId))
            }
            Text(match.scoreline(for: userId))
                .font(.padeeScore(36))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(match.teamsLine(for: userId))
                .font(.subheadline)
                .foregroundStyle(Color(hex: 0x3A3A3C))
        }
        .padeeCard()
        .contentShape(.rect)
    }
}

/// Štítek Výhra / Prohra / Nedohraný.
struct ResultChip: View {
    let won: Bool?

    var body: some View {
        Text(won == true ? "Výhra" : won == false ? "Prohra" : "Nedohraný")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(won == true ? PadeeTheme.lime.opacity(0.45) : PadeeTheme.chip, in: .capsule)
            .foregroundStyle(won == true ? PadeeTheme.green : PadeeTheme.secondaryText)
    }
}

/// AI míček PADEE, varianta „A · Mrk“: limetkový míček, krémové švy
/// a oči jako dvě krátké svislé čárky.
struct MascotBall: View {
    var size: CGFloat = 50

    var body: some View {
        ZStack {
            Circle().fill(PadeeTheme.lime)
            // Švy míčku: dva oblouky po stranách (středy kružnic leží mimo míček).
            Path { path in
                let r = size * 0.5
                path.addArc(center: CGPoint(x: -size * 0.25, y: r), radius: r,
                            startAngle: .degrees(-50), endAngle: .degrees(50), clockwise: false)
                path.move(to: CGPoint(x: size * 1.25 + r * cos(.pi * 130 / 180),
                                      y: r + r * sin(.pi * 130 / 180)))
                path.addArc(center: CGPoint(x: size * 1.25, y: r), radius: r,
                            startAngle: .degrees(130), endAngle: .degrees(230), clockwise: false)
            }
            .stroke(PadeeTheme.background, lineWidth: size * 0.05)
            // Oči.
            HStack(spacing: size * 0.16) {
                Capsule().frame(width: size * 0.07, height: size * 0.2)
                Capsule().frame(width: size * 0.07, height: size * 0.2)
            }
            .foregroundStyle(PadeeTheme.green)
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

/// Čeština má tři tvary podle počtu: 1 zápas, 2–4 zápasy, 0 a 5+ zápasů.
enum Czech {
    static func count(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let word = switch n {
        case 1: one
        case 2...4: few
        default: many
        }
        return "\(n) \(word)"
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

#Preview {
    HomeView(history: {
        let vm = MatchHistoryViewModel(repository: PreviewMatchRepository())
        Task { await vm.load() }
        return vm
    }(), profile: nil)
    .environment(MatchSyncService())
}
