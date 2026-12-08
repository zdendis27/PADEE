// Barvy a drobné styly hodinkové aplikace podle schválených wireframů (W1–W4).
//
// Všechny barvy jsou na jednom místě, takže když se design změní,
// upravuje se jen tento soubor a ne každá obrazovka zvlášť.

import SwiftUI

enum PadeeTheme {
    /// Hlavní zelená PADEE (#0E3B2C) – polovina obrazovky „MY“.
    static let green = Color(hex: 0x0E3B2C)
    /// Limetková akcentní barva (#DDEB4E) – tlačítka a popisky.
    static let lime = Color(hex: 0xDDEB4E)
    /// Tmavě šedá (#2C2C2E) – polovina obrazovky „ONI“.
    static let opponent = Color(hex: 0x2C2C2E)
    /// Světle šedý sekundární text (#D1D1D6).
    static let secondaryText = Color(hex: 0xD1D1D6)
    /// Červená pro nevratné akce (Zahodit).
    static let destructive = Color(hex: 0xFF8A80)
}

extension Color {
    /// Barva z hexadecimálního zápisu, např. `Color(hex: 0x0E3B2C)`.
    ///
    /// Číslo má 24 bitů: horních 8 je červená, prostředních 8 zelená
    /// a spodních 8 modrá. Posunem (`>>`) a maskou (`& 0xFF`) je vytáhneme.
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension Font {
    /// Zaoblené písmo (SF Compact Rounded), které wireframy používají všude.
    static func padee(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
