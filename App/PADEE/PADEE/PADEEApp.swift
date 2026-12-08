//
//  PADEEApp.swift
//  PADEE
//
//  Created by Zdeněk Vacek on 09.11.2026.
//

import SwiftUI

@main
struct PADEEApp: App {
    /// Nahrávání zápasů z hodinek žije po celou dobu běhu aplikace.
    @State private var matchSync = MatchSyncService()

    init() {
        // Příjem z hodinek zapínáme hned při startu: když hodinky pošlou zápas
        // a aplikace neběží, systém ji spustí na pozadí a zápas doručí.
        // Pozn.: `_matchSync.wrappedValue` = hodnota uvnitř @State (v init
        // se k ní jinak dostat nejde).
        _matchSync.wrappedValue.startReceivingFromWatch()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Předáme službu všem obrazovkám přes prostředí (environment).
                .environment(matchSync)
        }
    }
}
