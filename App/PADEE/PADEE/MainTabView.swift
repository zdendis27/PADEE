//
//  MainTabView.swift
//  PADEE
//
//  Hlavní obrazovka po přihlášení: plovoucí tab bar podle wireframů
//  (Domů, Zápasy, Žebříčky, Profil). Na iOS 26 ho systém sám vykreslí
//  ve stylu Liquid Glass, nic dalšího nastavovat nemusíme.
//

import SwiftUI

struct MainTabView: View {
    let auth: AuthViewModel
    let profile: Profile?

    /// Jeden ViewModel se zápasy pro všechny záložky, ať se načítají jen jednou.
    @State private var history = MatchHistoryViewModel()
    @Environment(MatchSyncService.self) private var matchSync

    var body: some View {
        TabView {
            Tab("Domů", systemImage: "house") {
                HomeView(history: history, profile: profile)
            }
            Tab("Zápasy", systemImage: "clock") {
                MatchListView(history: history)
            }
            Tab("Žebříčky", systemImage: "trophy") {
                RankingsPlaceholderView()
            }
            Tab("Profil", systemImage: "person") {
                ProfileView(auth: auth, profile: profile, history: history)
            }
        }
        .tint(PadeeTheme.green)
        .task { await history.load() }
        // Když se nahraje zápas z hodinek, obnovíme seznam i statistiky.
        .onChange(of: matchSync.lastUploadAt) {
            Task { await history.load() }
        }
    }
}

/// Žebříčky přijdou, až budou přátelé a potvrzování zápasů (T13).
private struct RankingsPlaceholderView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Žebříčky už brzy",
                systemImage: "trophy",
                description: Text("Až si přidáš kamarády, uvidíš tady, kdo s kým vyhrává.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .jungleBackground(.matches)
            .navigationTitle("Žebříčky")
        }
    }
}
