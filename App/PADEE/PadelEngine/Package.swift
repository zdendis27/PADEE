// swift-tools-version: 6.0
// Package.swift popisuje Swift Package: z čeho se balíček skládá a pro jaké platformy je.
// PadelEngine je čistý Swift bez UI, takže ho sdílí aplikace pro iPhone i pro hodinky
// a testy se dají spustit i bez simulátoru příkazem `swift test`.
//
// Balíček má dvě knihovny:
//   PadelEngine  pravidla a počítání skóre (bez data, času a sítě)
//   PadelSync    dokončený zápas, jak putuje z hodinek do iPhonu a dál do Supabase

import PackageDescription

let package = Package(
    name: "PadelEngine",
    platforms: [
        .iOS(.v17),
        .watchOS(.v10),
        .macOS(.v14), // kvůli `swift test` přímo na Macu
    ],
    products: [
        // Knihovny, které si aplikace přidají jako závislost.
        .library(name: "PadelEngine", targets: ["PadelEngine"]),
        .library(name: "PadelSync", targets: ["PadelSync"]),
    ],
    targets: [
        .target(name: "PadelEngine"),
        .target(name: "PadelSync", dependencies: ["PadelEngine"]),
        .testTarget(name: "PadelEngineTests", dependencies: ["PadelEngine"]),
        .testTarget(name: "PadelSyncTests", dependencies: ["PadelSync"]),
    ]
)
