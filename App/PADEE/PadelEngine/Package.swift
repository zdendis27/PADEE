// swift-tools-version: 6.0
// Package.swift popisuje Swift Package: z čeho se balíček skládá a pro jaké platformy je.
// PadelEngine je čistý Swift bez UI, takže ho sdílí aplikace pro iPhone i pro hodinky
// a testy se dají spustit i bez simulátoru příkazem `swift test`.

import PackageDescription

let package = Package(
    name: "PadelEngine",
    platforms: [
        .iOS(.v17),
        .watchOS(.v10),
        .macOS(.v14), // kvůli `swift test` přímo na Macu
    ],
    products: [
        // Knihovna, kterou si aplikace přidají jako závislost.
        .library(name: "PadelEngine", targets: ["PadelEngine"]),
    ],
    targets: [
        .target(name: "PadelEngine"),
        .testTarget(name: "PadelEngineTests", dependencies: ["PadelEngine"]),
    ]
)
