// Kořenová obrazovka hodinkové aplikace: podle stavu `MatchFlowViewModel`
// ukáže start (W1 + W2), hru (W3), nebo konec zápasu (W4).

import SwiftUI

struct ContentView: View {
    @State private var flow = MatchFlowViewModel()

    var body: some View {
        switch flow.screen {
        case .start:
            StartView(flow: flow)
        case .playing(let score):
            ScoreView(score: score) { flow.showSummary(for: score) }
        case .summary(let score):
            MatchEndView(score: score, flow: flow)
        }
    }
}

#Preview {
    ContentView()
}
