//
//  JungleBackground.swift
//  PADEE
//
//  Ploché listí z džungle, které vykukuje od okrajů obrazovek (P1–P6),
//  a jemný rozmazaný stín listí přes obsah, jako by na telefon svítilo slunce
//  skrz palmu. Listy jsou vektorové obrázky v Assets.xcassets/Jungle,
//  vygenerované skriptem design/listi-leaves.py.
//

import SwiftUI

/// Jeden list na obrazovce.
struct LeafPlacement {
    enum Kind: String {
        case banana = "leaf-banana"
        case palm = "leaf-palm"
        case fern = "leaf-fern"
        case palmDark = "leaf-palm-dark"
        case shadow = "leaf-palm-shadow"
    }

    let kind: Kind
    /// Kde je stopka listu, jako podíl šířky a výšky obrazovky (0…1).
    /// Hodnoty mimo 0…1 = stopka je za okrajem a list jen vykukuje.
    let x: CGFloat
    let y: CGFloat
    /// Délka listu v bodech.
    let length: CGFloat
    /// Natočení ve stupních: 0 = list roste nahoru, 90 = doprava, −90 = doleva.
    let angle: Double
    /// Zrcadlově otočený list, ať nejsou všechny stejné.
    var mirrored = false
}

/// Rozložení listí pro jednotlivé obrazovky (podle wireframů).
enum JungleLayout {
    case home, matches, detail, profile

    /// Listí za obsahem.
    var leaves: [LeafPlacement] {
        switch self {
        case .home:
            [LeafPlacement(kind: .palm, x: 1.08, y: 0.02, length: 260, angle: -140),
             LeafPlacement(kind: .banana, x: -0.06, y: 0.98, length: 300, angle: 35),
             LeafPlacement(kind: .fern, x: 1.04, y: 0.66, length: 200, angle: -65, mirrored: true)]
        case .matches:
            [LeafPlacement(kind: .banana, x: 1.12, y: -0.03, length: 300, angle: -145),
             LeafPlacement(kind: .palm, x: -0.08, y: 1.03, length: 360, angle: 25),
             LeafPlacement(kind: .fern, x: 1.05, y: 0.70, length: 180, angle: -75)]
        case .detail:
            [LeafPlacement(kind: .banana, x: 1.10, y: 1.02, length: 320, angle: -35),
             LeafPlacement(kind: .fern, x: -0.06, y: 0.86, length: 220, angle: 60, mirrored: true)]
        case .profile:
            [LeafPlacement(kind: .palm, x: -0.08, y: -0.02, length: 260, angle: 145, mirrored: true),
             LeafPlacement(kind: .banana, x: 1.10, y: 0.70, length: 300, angle: -60),
             LeafPlacement(kind: .fern, x: -0.04, y: 0.98, length: 200, angle: 30)]
        }
    }

    /// Rozmazaný stín palmy přes horní část obrazovky.
    var shadow: LeafPlacement {
        switch self {
        case .home, .matches, .detail:
            LeafPlacement(kind: .shadow, x: 1.15, y: -0.02, length: 520, angle: -120)
        case .profile:
            LeafPlacement(kind: .shadow, x: -0.15, y: 0.05, length: 480, angle: 125, mirrored: true)
        }
    }
}

/// Vykreslí listy do celé plochy. Na rozměry si sáhne přes `GeometryReader`.
struct LeavesLayer: View {
    let leaves: [LeafPlacement]

    var body: some View {
        GeometryReader { proxy in
            ForEach(Array(leaves.enumerated()), id: \.offset) { _, leaf in
                LeafView(leaf: leaf)
                    // `position` umísťuje střed rámečku. Chceme ale, aby na
                    // zadaném bodě byla stopka (spodek listu), proto o půl délky výš.
                    .position(x: proxy.size.width * leaf.x,
                              y: proxy.size.height * leaf.y - leaf.length / 2)
            }
        }
        .allowsHitTesting(false)      // listí nesmí chytat dotyky
        .accessibilityHidden(true)    // je jen ozdoba, VoiceOver ho přeskočí
    }
}

private struct LeafView: View {
    let leaf: LeafPlacement

    var body: some View {
        Image(leaf.kind.rawValue)
            .resizable()
            .scaledToFit()
            .frame(height: leaf.length)
            .scaleEffect(x: leaf.mirrored ? -1 : 1)
            // Otáčíme kolem stopky (spodek obrázku), ať zůstane na místě.
            .rotationEffect(.degrees(leaf.angle), anchor: .bottom)
    }
}

extension View {
    /// Krémové pozadí s listím a jemným stínem listí. Obojí leží za obsahem,
    /// takže bílé karty zůstanou čisté a listí vykukuje jen mezi nimi a od okrajů.
    func jungleBackground(_ layout: JungleLayout) -> some View {
        background {
            ZStack {
                PadeeTheme.background
                // Stín: tmavá silueta palmy, rozmazaná a skoro průhledná.
                // Režim `multiply` ztmaví jen krémové pozadí pod ní, jako skutečný stín.
                LeavesLayer(leaves: [layout.shadow])
                    .blur(radius: 6)
                    .opacity(0.13)
                    .blendMode(.multiply)
                LeavesLayer(leaves: layout.leaves)
                    // Dole listí plynule mizí, aby neprosvítalo skleněným tab barem
                    // (zelená za ním vypadala jako vybraná záložka).
                    .mask {
                        VStack(spacing: 0) {
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: 140)
                        }
                    }
            }
            .ignoresSafeArea()
        }
    }
}
