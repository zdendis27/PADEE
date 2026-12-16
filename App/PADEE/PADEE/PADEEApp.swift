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
    ///
    /// Schválně `let` a ne `@State`: u `@State` vytvoří SwiftUI skutečný objekt
    /// až při zobrazení, takže objekt, na kterém bychom v `init` zapnuli příjem,
    /// by byl jen dočasná kopie a hned by zanikl. `WCSession` drží delegáta jen
    /// slabě (weak), takže by zůstala bez delegáta a zápasy z hodinek by zahodila.
    /// Struktura `App` vzniká za běhu aplikace jen jednou, proto `let` stačí.
    private let matchSync: MatchSyncService

    init() {
        // Ručně psané písmo z wireframů (Caveat) musí být k dispozici dřív,
        // než se vykreslí první obrazovka.
        PadeeFonts.register()

        // Příjem z hodinek zapínáme hned při startu: když hodinky pošlou zápas
        // a aplikace neběží, systém ji spustí na pozadí a zápas doručí.
        let sync = MatchSyncService()
        sync.startReceivingFromWatch()
        matchSync = sync
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Předáme službu všem obrazovkám přes prostředí (environment).
                .environment(matchSync)
        }
    }
}
