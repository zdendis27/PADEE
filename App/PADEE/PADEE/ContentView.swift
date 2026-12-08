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
                SignedInView(auth: auth, profile: profile)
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

/// Dočasná obrazovka po přihlášení: ukáže PADEE ID a jde se odhlásit.
/// Skutečné záložky (Domů, Zápasy, Žebříčky, Profil) přijdou v dalších týdnech.
private struct SignedInView: View {
    let auth: AuthViewModel
    let profile: Profile?

    var body: some View {
        VStack(spacing: 16) {
            if let profile {
                Text("Ahoj, \(profile.displayName ?? "hráči")!")
                    .font(.title2.bold())
                Text("Tvoje PADEE ID")
                    .foregroundStyle(.secondary)
                Text(profile.padeeId)
                    .font(.system(.largeTitle, design: .monospaced).bold())
                    .textSelection(.enabled)
            } else {
                ProgressView("Načítám profil…")
            }

            if let message = auth.errorMessage {
                Text(message).font(.footnote).foregroundStyle(.red)
            }

            WatchSyncStatusView()

            Button("Odhlásit se", role: .destructive) {
                Task { await auth.signOut() }
            }
            .padding(.top, 32)
        }
        .padding(24)
    }
}

/// Stav nahrávání zápasů z hodinek. Dočasně tady, než vznikne obrazovka historie zápasů.
private struct WatchSyncStatusView: View {
    @Environment(MatchSyncService.self) private var matchSync

    var body: some View {
        VStack(spacing: 6) {
            Label("Zápasy z hodinek", systemImage: "applewatch")
                .font(.headline)
            if matchSync.pendingCount > 0 {
                Text("Čeká na nahrání: \(matchSync.pendingCount)")
                Button("Nahrát teď") {
                    Task { await matchSync.uploadPending() }
                }
            } else if let date = matchSync.lastUploadAt {
                Text("Vše nahráno · poslední \(date.formatted(date: .abbreviated, time: .shortened))")
                    .foregroundStyle(.secondary)
            } else {
                Text("Žádný zápas nečeká na nahrání")
                    .foregroundStyle(.secondary)
            }
            if let message = matchSync.errorMessage {
                Text(message).font(.footnote).foregroundStyle(.red)
            }
        }
        .font(.subheadline)
        .padding(.top, 24)
    }
}

#Preview {
    ContentView()
        .environment(MatchSyncService())
}
