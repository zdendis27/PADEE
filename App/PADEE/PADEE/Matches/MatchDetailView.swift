//
//  MatchDetailView.swift
//  PADEE
//
//  P3 Detail zápasu: zelená hlavička s výsledkem, týmy, sety,
//  graf momenta (průběh bodů) a čísla ze zápasu.
//  AI rozbor od míčku přijde v samostatném kroku.
//

import Charts
import SwiftUI

struct MatchDetailView: View {
    /// `@State`: ViewModel vznikne s obrazovkou a žije, dokud je otevřená.
    @State var viewModel: MatchDetailViewModel

    private var match: MatchRecord { viewModel.match }
    private var userId: UUID { viewModel.userId }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                VStack(spacing: 14) {
                    teamsCard
                    setsCard
                    momentumCard
                    numbers
                }
                .padding(.horizontal, 18)
            }
            .padding(.bottom, 24)
        }
        .jungleBackground(.detail)
        .ignoresSafeArea(edges: .top) // zelená hlavička až pod hodiny a Dynamic Island
        .toolbar {
            // Systémové sdílení (Zprávy, WhatsApp, …) s textem výsledku.
            ShareLink(item: viewModel.shareText) {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await viewModel.loadPoints() }
    }

    // MARK: - Hlavička

    private var header: some View {
        VStack(spacing: 4) {
            Text(viewModel.resultTitle)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(PadeeTheme.lime)
            Text(match.scoreline(for: userId))
                .font(.padeeScore(56))
                .minimumScaleFactor(0.5) // tři sety se musí vejít na jeden řádek
                .lineLimit(1)
            Text(headerSubtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.top, 120)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity)
        .background { headerBackground }
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 40, bottomTrailingRadius: 40))
        .accessibilityElement(children: .combine)
    }

    /// Zelená plocha s tmavými palmovými listy a obrysem kurtu (jako P3).
    private var headerBackground: some View {
        ZStack {
            PadeeTheme.green
            LeavesLayer(leaves: [
                LeafPlacement(kind: .palmDark, x: -0.08, y: 0.05, length: 230, angle: 140),
                LeafPlacement(kind: .palmDark, x: 1.10, y: 0.78, length: 220, angle: -55, mirrored: true),
            ])
            CourtLines()
                .stroke(PadeeTheme.background.opacity(0.2), lineWidth: 2)
                .padding(.horizontal, 30)
                .padding(.top, 40)
                .padding(.bottom, -80) // kurt pokračuje pod okraj hlavičky
        }
    }

    private var headerSubtitle: String {
        var parts = [PadeeFormat.dayAndTime(match.startedAt)]
        if let duration = match.duration { parts.append(PadeeFormat.duration(duration)) }
        return parts.joined(separator: " · ")
    }

    // MARK: - Týmy

    private var teamsCard: some View {
        let partners = match.partners(of: userId).map(\.name)
        let opponents = match.opponents(of: userId).map(\.name)
        return HStack {
            TeamView(names: ["Ty"] + partners, highlighted: true, alignment: .leading)
            Spacer()
            Text("vs.").font(.footnote).foregroundStyle(PadeeTheme.secondaryText)
            Spacer()
            TeamView(names: opponents.isEmpty ? ["Soupeři"] : opponents, highlighted: false, alignment: .trailing)
        }
        .padeeCard()
    }

    // MARK: - Sety

    private var setsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sety").font(.subheadline.weight(.semibold))
            ForEach(match.orderedSets, id: \.setNumber) { set in
                HStack {
                    Text("\(set.setNumber). set")
                        .foregroundStyle(PadeeTheme.secondaryText)
                    Spacer()
                    Text(set.text(for: viewModel.myTeam))
                        .font(.padeeScore(20))
                    // Body tiebreaku v běžném setu (7:6) ukážeme malým písmem.
                    if max(set.team1Games, set.team2Games) > 1,
                       let t1 = set.team1Tiebreak, let t2 = set.team2Tiebreak {
                        let (my, other) = viewModel.myTeam == 1 ? (t1, t2) : (t2, t1)
                        Text("TB \(my):\(other)")
                            .font(.caption)
                            .foregroundStyle(PadeeTheme.secondaryText)
                    }
                }
            }
            if match.orderedSets.isEmpty {
                Text("Zápas skončil dřív, než začal první set.")
                    .font(.footnote).foregroundStyle(PadeeTheme.secondaryText)
            }
        }
        .padeeCard()
    }

    // MARK: - Momentum

    private var momentumCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Momentum").font(.subheadline.weight(.semibold))
            if viewModel.momentum.count > 1 {
                MomentumChart(points: viewModel.momentum)
                    .frame(height: 120)
                Text("Nad čárou vedete vy, pod čárou soupeři.")
                    .font(.caption)
                    .foregroundStyle(PadeeTheme.secondaryText)
            } else if let message = viewModel.errorMessage {
                Text(message).font(.footnote).foregroundStyle(.red)
            } else if viewModel.pointCount == 0 {
                Text("Zápas nemá zapsané body.")
                    .font(.footnote).foregroundStyle(PadeeTheme.secondaryText)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .padeeCard()
    }

    // MARK: - Čísla

    private var numbers: some View {
        HStack(spacing: 10) {
            if let heartRate = match.avgHeartRate {
                NumberTile(value: "\(heartRate)", label: "Ø tep")
            }
            if let calories = match.activeCalories {
                NumberTile(value: "\(calories)", label: "kcal")
            }
            NumberTile(value: viewModel.pointCount.map(String.init) ?? "–", label: "bodů")
            NumberTile(value: "\(gamesWon):\(gamesLost)", label: "gamy")
        }
    }

    private var gamesWon: Int { match.sets.reduce(0) { $0 + $1.games(of: viewModel.myTeam) } }
    private var gamesLost: Int { match.sets.reduce(0) { $0 + $1.games(of: viewModel.myTeam == 1 ? 2 : 1) } }
}

/// Obrys padelového kurtu shora: vnější čára, síť a čáry podání.
private struct CourtLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: 6)
        let serviceLineY = rect.minY + rect.height * 0.14
        let netY = rect.minY + rect.height * 0.39
        path.move(to: CGPoint(x: rect.minX, y: serviceLineY))
        path.addLine(to: CGPoint(x: rect.maxX, y: serviceLineY))
        path.move(to: CGPoint(x: rect.minX, y: netY))
        path.addLine(to: CGPoint(x: rect.maxX, y: netY))
        path.move(to: CGPoint(x: rect.midX, y: serviceLineY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

/// Překrývající se kolečka s iniciálami hráčů a pod nimi jména týmu.
private struct TeamView: View {
    let names: [String]
    let highlighted: Bool
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 6) {
            HStack(spacing: -10) { // záporná mezera = kolečka se překrývají
                ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                    Text(String(name.prefix(1)))
                        .font(.subheadline.bold())
                        .frame(width: 36, height: 36)
                        .background(highlighted ? PadeeTheme.green : PadeeTheme.chip, in: .circle)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                        .foregroundStyle(highlighted ? PadeeTheme.lime : PadeeTheme.green)
                }
            }
            Text(names.joined(separator: " + "))
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names.joined(separator: " a "))
    }
}

/// Malá bílá dlaždice s číslem.
private struct NumberTile: View {
    let value: String
    let label: String

    var body: some View {
        StatNumber(value: value, label: label)
            .padeeCard(padding: 14)
    }
}

/// Graf momenta: čára průběžného rozdílu bodů (Swift Charts).
struct MomentumChart: View {
    let points: [MomentumPoint]

    var body: some View {
        Chart {
            // Nulová čára = vyrovnaný stav.
            RuleMark(y: .value("Vyrovnáno", 0))
                .foregroundStyle(PadeeTheme.loss)
            ForEach(points) { point in
                LineMark(x: .value("Bod", point.index), y: .value("Vedení", point.lead))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(PadeeTheme.green)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            // Největší vedení zvýrazníme limetkovou tečkou jako ve wireframu.
            if let best = points.max(by: { $0.lead < $1.lead }), best.lead > 0 {
                PointMark(x: .value("Bod", best.index), y: .value("Vedení", best.lead))
                    .foregroundStyle(PadeeTheme.lime)
                    .symbolSize(120)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityLabel("Graf průběhu zápasu")
    }
}

#Preview {
    NavigationStack {
        MatchDetailView(viewModel: MatchDetailViewModel(
            match: PreviewData.matches[0],
            userId: PreviewData.me,
            repository: PreviewMatchRepository()
        ))
    }
}
