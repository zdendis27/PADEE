// Obrazovka W3: počítání skóre během hry.
//
// Ergonomie na kurtu: celá obrazovka jsou dvě velká tlačítka (levá polovina
// = bod pro nás, pravá = bod pro soupeře), takže se dá trefit i v pohybu
// a bez dívání. Nahoře je skóre setů a gemů, dole „zpět“ a stavový pruh.
//
// Always-On: se sklopeným zápěstím displej ztmavne, ale nezhasne. Zelená
// a šedá plocha zmizí (svítící plocha žere baterii), tlačítka taky, a zůstane
// čitelné skóre. Že k tomu došlo, řekne SwiftUI hodnotou `isLuminanceReduced`.

import SwiftUI
import PadelEngine

struct ScoreView: View {
    /// ViewModel s logikou. View z něj jen čte a volá jeho metody.
    let score: ScoreViewModel
    /// Zavolá se, když má přijít obrazovka konce zápasu.
    var onEnd: () -> Void

    /// `true` = zápěstí je dole a displej svítí jen tlumeně (Always-On).
    @Environment(\.isLuminanceReduced) private var isDimmed

    /// Potvrzení předčasného ukončení (ať se zápas neukončí omylem).
    @State private var confirmingEnd = false

    var body: some View {
        ZStack {
            // Dvě poloviny pro připsání bodu.
            HStack(spacing: 3) {
                pointButton(for: .team1, background: PadeeTheme.green, nameColor: PadeeTheme.lime)
                pointButton(for: .team2, background: PadeeTheme.opponent, nameColor: PadeeTheme.secondaryText)
            }
            // Barevné poloviny jdou až k okrajům displeje.
            .ignoresSafeArea()

            VStack {
                scoreCapsule
                Spacer()
                bottomBar
                    // `opacity` místo `if`: rozložení obrazovky se nehne.
                    .opacity(isDimmed ? 0 : 1)
            }
            // Kapsle je posunutá pod systémové hodiny v pravém horním rohu
            // (bezpečná oblast hodinek je pro ni zbytečně velká).
            .padding(.top, 34)
            .padding([.horizontal, .bottom], 10)
            .ignoresSafeArea()
        }
        .background(.black)
        .toolbar(.hidden, for: .navigationBar)
        // Po posledním bodu zápasu automaticky na obrazovku konce.
        .onChange(of: score.isFinished) { _, finished in
            if finished { onEnd() }
        }
        .confirmationDialog("Ukončit zápas?", isPresented: $confirmingEnd) {
            Button("Ukončit", role: .destructive, action: onEnd)
            Button("Hrát dál", role: .cancel) {}
        }
    }

    // MARK: - Části obrazovky

    /// Jedna polovina obrazovky: jméno týmu, tečka podání a velké skóre.
    private func pointButton(for team: Team, background: Color, nameColor: Color) -> some View {
        Button {
            score.scorePoint(for: team)
        } label: {
            VStack(spacing: 2) {
                Text(team.title.uppercased() + (score.isServing(team) ? " ●" : ""))
                    .font(.padee(13, weight: .bold))
                    .foregroundStyle(nameColor)
                Text(score.pointLabel(for: team))
                    .font(.padee(54, weight: .heavy))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    // Plynulá animace změny čísla (15 → 30).
                    .contentTransition(.numericText())
            }
            .foregroundStyle(isDimmed ? Color(white: 0.75) : .white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isDimmed ? .black : background)
            // Celý obdélník je klikací, ne jen text uprostřed.
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: score.pointLabel(for: team))
        .accessibilityLabel(team == .team1 ? "Bod pro nás" : "Bod pro soupeře")
        .accessibilityValue(score.pointLabel(for: team))
    }

    /// Horní skleněná kapsle se sety a gemy.
    private var scoreCapsule: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(score.setsLabel)
                .font(.padee(11, weight: .semibold))
                .foregroundStyle(PadeeTheme.secondaryText)
            Text(score.gamesLabel)
                .font(.padee(15, weight: .heavy))
                .monospacedDigit()
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        // Liquid Glass (watchOS 26+): průsvitné „sklo“ nad barevnými polovinami.
        .glassEffect(.regular, in: .capsule)
        // Kapsle nesmí zachytávat ťuknutí určená polovinám obrazovky.
        .allowsHitTesting(false)
    }

    /// Spodní řádek: vrácení bodu a stavový pruh (zároveň tlačítko „konec“).
    private var bottomBar: some View {
        HStack(spacing: 6) {
            Button(action: score.undo) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .disabled(!score.canUndo)
            .opacity(score.canUndo ? 1 : 0.4)
            .accessibilityLabel("Vrátit bod")

            Button {
                confirmingEnd = true
            } label: {
                Text(score.statusText ?? "Konec")
                    .font(.padee(12, weight: .semibold))
                    .foregroundStyle(score.isBigPoint ? PadeeTheme.lime : Color(white: 0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityHint("Ukončí zápas")
        }
    }
}

#Preview("Rozehraný zápas") {
    let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: .temporary())
    for team in [Team.team1, .team1, .team2] { score.scorePoint(for: team) }
    return ScoreView(score: score, onEnd: {})
}

#Preview("Always-On") {
    let score = ScoreViewModel(rules: .standard, firstServer: .team1, store: .temporary())
    for team in [Team.team1, .team1, .team2] { score.scorePoint(for: team) }
    return ScoreView(score: score, onEnd: {})
        .environment(\.isLuminanceReduced, true)
}
