//
//  MatchListView.swift
//  PADEE
//
//  P2 Zápasy: nahoře karta s formou a čísly, pod ní přepínač a seznam zápasů.
//

import SwiftUI

struct MatchListView: View {
    let history: MatchHistoryViewModel

    var body: some View {
        // `@Bindable` umožní napojit přepínač (Picker) přímo na `history.filter`.
        @Bindable var history = history

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    FormCard(stats: history.stats)

                    CapsulePicker(
                        options: MatchHistoryViewModel.Filter.allCases,
                        selection: $history.filter,
                        title: \.rawValue
                    )

                    content
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .jungleBackground(.matches)
            .navigationTitle("Zápasy")
            // Stažením dolů se seznam obnoví.
            .refreshable { await history.load() }
            // Kliknutí na řádek otevře detail. `MatchRecord` je hodnota,
            // podle které NavigationStack pozná, co zobrazit.
            .navigationDestination(for: MatchRecord.self) { match in
                if let userId = history.userId {
                    MatchDetailView(viewModel: MatchDetailViewModel(match: match, userId: userId))
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch history.state {
        case .idle, .loading:
            ProgressView().padding(.top, 40)
        case .failed(let message) where history.matches.isEmpty:
            ContentUnavailableView {
                Label("Nepovedlo se", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Zkusit znovu") { Task { await history.load() } }
            }
        default:
            if history.filteredMatches.isEmpty {
                ContentUnavailableView(
                    "Zatím žádné zápasy",
                    systemImage: "applewatch",
                    description: Text("Zapiš zápas na hodinkách a po skončení se objeví tady.")
                )
            } else if let userId = history.userId {
                LazyVStack(spacing: 0) {
                    ForEach(history.filteredMatches) { match in
                        NavigationLink(value: match) {
                            MatchRow(match: match, userId: userId)
                        }
                        .buttonStyle(.plain)
                        if match.id != history.filteredMatches.last?.id {
                            Divider().overlay(PadeeTheme.separator)
                        }
                    }
                }
                .padeeCard(padding: 0)
            }
        }
    }
}

/// Karta „Forma, posledních 8“: sloupce zápasů a tři čísla pod nimi.
struct FormCard: View {
    let stats: PlayerStats

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Forma, posledních \(PlayerStats.formLength)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let remark {
                    // Tahy písma Caveat přečnívají rámeček textu a SwiftUI je ořízne.
                    // Úzká mezera na konci (\u{2009}) jim dá místo.
                    Text(remark + "\u{2009}")
                        .font(.handwritten(21))
                        .foregroundStyle(PadeeTheme.green)
                        .lineLimit(1)
                        .fixedSize()
                }
            }

            FormBars(form: stats.form)
                .frame(height: 84)

            HStack {
                StatNumber(value: "\(stats.matchesPlayed)", label: "zápasů")
                StatNumber(value: stats.winRate.map(PadeeFormat.percent) ?? "–", label: "výher")
                StatNumber(value: "\(stats.setsWon):\(stats.setsLost)", label: "sety")
            }
        }
        .padeeCard()
    }

    /// Ručně psaná poznámka v rohu karty, podle posledních výsledků.
    private var remark: String? {
        guard let last = stats.form.last else { return nil }
        if stats.streak >= 3 {
            // Čeština: 3–4 výhry, 5 a víc výher.
            return "\(stats.streak) \(stats.streak < 5 ? "výhry" : "výher") v řadě!"
        }
        if last.won, stats.form.count >= 2 { return "jde to nahoru!" }
        return last.won ? "dobrý start!" : "příště to vyjde!"
    }
}

/// Sloupce formy. Výška = podíl vyhraných gamů, barva = výhra / prohra,
/// poslední zápas je limetkový. Každý sloupec má pevnou šířku (1/8 karty),
/// takže i s jedním zápasem je jasné, že je to graf.
struct FormBars: View {
    let form: [PlayerStats.FormEntry]
    private let spacing: CGFloat = 8

    var body: some View {
        if form.isEmpty {
            Text("Po prvním dohraném zápase tu uvidíš svoji formu.")
                .font(.footnote)
                .foregroundStyle(PadeeTheme.secondaryText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // `GeometryReader` zjistí, kolik místa graf má.
            GeometryReader { proxy in
                let slots = CGFloat(PlayerStats.formLength)
                let barWidth = (proxy.size.width - spacing * (slots - 1)) / slots
                HStack(alignment: .bottom, spacing: spacing) {
                    ForEach(form) { entry in
                        RoundedRectangle(cornerRadius: 8)
                            .fill(color(for: entry))
                            // Aspoň 25 %, ať je vidět i úplně prohraný zápas.
                            .frame(width: barWidth,
                                   height: proxy.size.height * max(0.25, entry.gameShare))
                            .accessibilityLabel(entry.won ? "Výhra" : "Prohra")
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomLeading)
            }
        }
    }

    private func color(for entry: PlayerStats.FormEntry) -> Color {
        if entry.id == form.last?.id { return PadeeTheme.lime }
        return entry.won ? PadeeTheme.green : PadeeTheme.loss
    }
}

/// Velké číslo s popiskem pod ním.
struct StatNumber: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.title2.bold())
            Text(label).font(.caption).foregroundStyle(PadeeTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Jeden řádek seznamu: tečka výhra/prohra, skóre, týmy a den.
struct MatchRow: View {
    let match: MatchRecord
    let userId: UUID

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(match.didWin(userId) == true ? PadeeTheme.green : PadeeTheme.loss)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 2) {
                Text(match.scoreline(for: userId))
                    .font(.padeeScore(20))
                Text("\(match.teamsLine(for: userId)) · \(PadeeFormat.shortDay(match.startedAt))")
                    .font(.footnote)
                    .foregroundStyle(PadeeTheme.secondaryText)
                    .lineLimit(1)
            }

            Spacer()

            if match.status != .finished {
                Text("Nedohraný")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PadeeTheme.secondaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(PadeeTheme.chip, in: .capsule)
            } else {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .contentShape(.rect) // celý řádek je klikací, i prázdné místo
    }
}

#Preview {
    MatchListView(history: {
        let vm = MatchHistoryViewModel(repository: PreviewMatchRepository())
        Task { await vm.load() }
        return vm
    }())
}
