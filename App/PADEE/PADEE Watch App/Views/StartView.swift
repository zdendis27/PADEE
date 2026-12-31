// Obrazovka W1: start. Velké tlačítko „Nový zápas“ a rychlá volba
// „Stejně jako minule“ (stejná pravidla i podávající jako posledně).

import SwiftUI
import PadelEngine

struct StartView: View {
    let flow: MatchFlowViewModel

    var body: some View {
        NavigationStack {
            VStack(spacing: 6) {
                NavigationLink {
                    MatchSetupView(flow: flow)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 30, weight: .bold))
                        Text("Nový zápas")
                            .font(.padee(19, weight: .heavy))
                    }
                    .foregroundStyle(PadeeTheme.green)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(PadeeTheme.lime, in: .rect(cornerRadius: 30))
                }
                .buttonStyle(.plain)

                if let last = flow.lastSetup {
                    Button {
                        flow.startMatch(rules: last.rules, firstServer: last.firstServer)
                    } label: {
                        VStack(spacing: 0) {
                            Text("Stejně jako minule")
                                .font(.padee(14, weight: .bold))
                            Text("\(last.rules.bestOf.shortTitle) · podává \(last.firstServer.title)")
                                .font(.padee(11))
                                .foregroundStyle(PadeeTheme.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }

                // Uložené zápasy, které iPhone ještě nemá. Nic se s nimi dělat
                // nemusí, řádek jen ujistí, že se neztratily.
                if flow.pendingCount > 0 {
                    Label("Čeká na iPhone: \(flow.pendingCount)", systemImage: "iphone")
                        .font(.padee(11))
                        .foregroundStyle(PadeeTheme.secondaryText)
                }
            }
            .padding(.horizontal, 4)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // Wordmark „padee“ z Assets (vektor, režim „template“),
                    // takže ho `.foregroundStyle` obarví limetkovou. Výška rámu
                    // zahrnuje i nožičku „p“, takže malá písmena mají jen ~59 %
                    // výšky. Při 18 bodech vyjdou ~10,5 bodu, zhruba jako
                    // verzálky dřívějšího textu velikosti 15 bodů.
                    Image("Wordmark")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 18)
                        .foregroundStyle(PadeeTheme.lime)
                        .accessibilityLabel("padee")
                }
            }
        }
    }
}

#Preview {
    StartView(flow: MatchFlowViewModel(store: .temporary()))
}
