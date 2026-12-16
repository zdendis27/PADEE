//
//  ContentView.swift
//  PADEE
//
//  Kořenová obrazovka: podle stavu přihlášení ukáže přihlášení, nebo aplikaci.
//

import SwiftUI

struct ContentView: View {
    /// `@State` drží ViewModel naživu po celou dobu, co je ContentView na obrazovce.
    @State private var auth = AuthViewModel()
    /// Služba z PADEEApp, předaná přes `.environment(...)`.
    @Environment(MatchSyncService.self) private var matchSync
    /// Je aplikace na popředí, na pozadí, nebo neaktivní?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch auth.state {
            case .loading:
                ProgressView()
            case .signedOut:
                SignInView(auth: auth)
            case .signedIn(let profile):
                MainTabView(auth: auth, profile: profile)
            }
        }
        // Spustí se při zobrazení a běží, dokud View existuje.
        .task { await auth.observeAuthChanges() }
        // Zápasy z hodinek nahrajeme po přihlášení a při každém návratu do aplikace.
        .onChange(of: auth.state) { _, state in
            if case .signedIn = state { Task { await matchSync.uploadPending() } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await matchSync.uploadPending() } }
        }
    }
}

#Preview {
    ContentView()
        .environment(MatchSyncService())
}
