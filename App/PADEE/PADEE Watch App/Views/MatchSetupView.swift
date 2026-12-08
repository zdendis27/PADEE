// Obrazovka W2: nastavení zápasu (formát, pravidla bodu, rozhodující set, podání).
//
// Používáme systémové `Picker`y: na hodinkách se po ťuknutí otevře seznam
// možností a dá se listovat i korunkou (Digital Crown).

import SwiftUI
import PadelEngine

struct MatchSetupView: View {
    let flow: MatchFlowViewModel
    /// `@State` = View vlastní tento ViewModel a drží ho po celou dobu, co je
    /// obrazovka otevřená. Výchozí pravidla: Golden Point, celý třetí set.
    @State private var setup = MatchSetupViewModel()

    var body: some View {
        // `@Bindable` umožní napojit Picker přímo na vlastnost ViewModelu (`$setup.rules…`).
        @Bindable var setup = setup

        List {
            Picker("Formát", selection: $setup.rules.bestOf) {
                ForEach(MatchRules.BestOf.allCases, id: \.self) { Text($0.title).tag($0) }
            }

            Picker("Shoda 40:40", selection: $setup.rules.deuceRule) {
                // Golden Point první, protože je výchozí.
                ForEach([MatchRules.DeuceRule.goldenPoint, .advantage, .starPoint], id: \.self) {
                    Text($0.title).tag($0)
                }
            }

            if setup.showsFinalSetOption {
                Picker("Rozhodující set", selection: $setup.rules.finalSet) {
                    ForEach(MatchRules.FinalSetFormat.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }

            Picker("Podává", selection: $setup.firstServer) {
                ForEach(Team.allCases, id: \.self) { Text($0.title).tag($0) }
            }

            Button {
                flow.startMatch(rules: setup.rules, firstServer: setup.firstServer)
            } label: {
                Text("Hrát")
                    .font(.padee(16, weight: .heavy))
                    .foregroundStyle(PadeeTheme.green)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(Capsule().fill(PadeeTheme.lime))
        }
        .tint(PadeeTheme.lime)
        .navigationTitle("Zápas")
    }
}

#Preview {
    NavigationStack {
        MatchSetupView(flow: MatchFlowViewModel(store: MatchStore(defaults: .init(suiteName: "preview")!)))
    }
}
