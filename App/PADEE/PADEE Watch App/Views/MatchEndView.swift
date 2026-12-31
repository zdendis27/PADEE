// Obrazovka W4: konec zápasu. Ukáže výsledek a délku zápasu.
//
// - Dohraný zápas: „Uložit“ (odešle ho do iPhonu), nebo „Vrátit bod“, když byl
//   poslední bod zadaný omylem.
// - Předčasně ukončený zápas: „Uložit jako nedohraný“, nebo „Zpět do hry“.
// - „Zahodit“ zápas smaže (s potvrzením).

import SwiftUI
import PadelEngine

struct MatchEndView: View {
    let score: ScoreViewModel
    let flow: MatchFlowViewModel

    @State private var confirmingDiscard = false

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                VStack(spacing: 2) {
                    Text(title)
                        .font(.padee(30, weight: .heavy))
                        .foregroundStyle(PadeeTheme.lime)
                    Text(score.scoreSummary)
                        .font(.padee(24, weight: .heavy))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(durationText)
                        .font(.padee(12))
                        .foregroundStyle(PadeeTheme.secondaryText)
                    if let workoutText {
                        Text(workoutText)
                            .font(.padee(12))
                            .foregroundStyle(PadeeTheme.secondaryText)
                    }
                }
                .padding(.vertical, 6)

                Button {
                    flow.save(score)
                } label: {
                    Text(score.isFinished ? "Uložit" : "Uložit jako nedohraný")
                        .font(.padee(16, weight: .heavy))
                        .foregroundStyle(PadeeTheme.green)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(PadeeTheme.lime, in: .capsule)
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    secondaryButton(score.isFinished ? "Vrátit bod" : "Zpět do hry") {
                        // U dohraného zápasu vrátíme poslední bod, jinak jen pokračujeme.
                        if score.isFinished { score.undo() }
                        flow.resume(score)
                    }
                    secondaryButton("Zahodit", color: PadeeTheme.destructive) {
                        confirmingDiscard = true
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Zahodit zápas?", isPresented: $confirmingDiscard) {
            Button("Zahodit", role: .destructive) { flow.discard() }
            Button("Zrušit", role: .cancel) {}
        }
    }

    /// Menší skleněné tlačítko ve spodním řádku.
    private func secondaryButton(_ title: String, color: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.padee(11, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var title: String {
        switch score.winner {
        case .team1: "Výhra"
        case .team2: "Prohra"
        case nil: "Nedohraný"
        }
    }

    /// Délka zápasu, např. „1 h 12 min“.
    private var durationText: String {
        let duration = score.endDate().timeIntervalSince(score.startedAt)
        return Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// Tep a kalorie, např. „Ø 142 tepů · 610 kcal“. Bez povoleného Zdraví `nil`.
    private var workoutText: String? {
        let workout = flow.workoutSummary
        let parts = [
            workout.averageHeartRate.map { "Ø \($0) tepů" },
            workout.activeCalories.map { "\($0) kcal" },
        ].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

#Preview {
    let store = MatchStore.temporary()
    let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: store)
    return MatchEndView(score: score, flow: MatchFlowViewModel(store: store))
}
