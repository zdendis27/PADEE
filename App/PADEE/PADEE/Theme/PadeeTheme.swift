//
//  PadeeTheme.swift
//  PADEE
//
//  Barvy a společné styly iPhone aplikace podle schválených wireframů (P1–P6).
//  Všechno na jednom místě: když se design změní, upravuje se jen tento soubor.
//

import CoreText
import SwiftUI

enum PadeeTheme {
    /// Hlavní zelená PADEE (#0E3B2C).
    static let green = Color(hex: 0x0E3B2C)
    /// Limetková akcentní barva (#DDEB4E): poslední zápas ve formě, výhra v detailu.
    static let lime = Color(hex: 0xDDEB4E)
    /// Krémové pozadí obrazovek (#F6F3EA).
    static let background = Color(hex: 0xF6F3EA)
    /// Bílé karty na krémovém pozadí.
    static let card = Color.white
    /// Sloupec prohraného zápasu ve formě (#D9D4C6).
    static let loss = Color(hex: 0xD9D4C6)
    /// Podklad přepínače a štítků (#E9E5DA).
    static let chip = Color(hex: 0xE9E5DA)
    /// Sekundární text (#5C5C60), dost tmavý na kontrast 4.5:1 na bílé.
    static let secondaryText = Color(hex: 0x5C5C60)
    /// Oddělovač řádků v kartě (#EFEBE1).
    static let separator = Color(hex: 0xEFEBE1)

    /// Velké zaoblení karet z wireframů.
    static let cardRadius: CGFloat = 28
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
    /// Zaoblené písmo pro skóre (SF Pro Rounded), jako ve wireframech.
    static func padeeScore(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }
}

/// Bílá karta s velkým zaoblením. Použití: `.padeeCard()`.
struct PadeeCard: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PadeeTheme.card, in: .rect(cornerRadius: PadeeTheme.cardRadius))
    }
}

extension View {
    func padeeCard(padding: CGFloat = 18) -> some View {
        modifier(PadeeCard(padding: padding))
    }
}

/// Formátování data a času česky, ať je aplikace česky i v anglickém simulátoru.
enum PadeeFormat {
    static let locale = Locale(identifier: "cs_CZ")

    /// „dnes“, „včera“, jinak „út 8. 12.“.
    static func shortDay(_ date: Date, now: Date = .now) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "dnes" }
        if calendar.isDateInYesterday(date) { return "včera" }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.defaultDigits).locale(locale))
    }

    /// „Dnes 18:30“, jinak „8. 12. 2026 18:30“.
    static func dayAndTime(_ date: Date) -> String {
        let time = date.formatted(.dateTime.hour().minute().locale(locale))
        if Calendar.current.isDateInToday(date) { return "Dnes \(time)" }
        if Calendar.current.isDateInYesterday(date) { return "Včera \(time)" }
        return date.formatted(.dateTime.day().month(.defaultDigits).year().hour().minute().locale(locale))
    }

    /// „1 h 12 min“ nebo „48 min“.
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    /// „58 %“.
    static func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }
}

// MARK: - Ručně psané písmo (Caveat)

extension Font {
    /// Ručně psané písmo Caveat pro krátké poznámky („jde to nahoru!“),
    /// jako ve wireframech. Licence SIL OFL je ve Fonts/Caveat-OFL.txt.
    static func handwritten(_ size: CGFloat) -> Font {
        .custom("Caveat", size: size).weight(.bold)
    }
}

enum PadeeFonts {
    /// Zaregistruje písma přibalená v aplikaci. Volá se jednou při startu.
    ///
    /// Obvykle se písma zapisují do Info.plist (UIAppFonts). Projekt ale
    /// Info.plist generuje z nastavení, tak písmo registrujeme v kódu.
    static func register() {
        guard let url = Bundle.main.url(forResource: "Caveat", withExtension: "ttf") else {
            assertionFailure("V aplikaci chybí Fonts/Caveat.ttf")
            return
        }
        // `.process` = písmo platí jen pro tuto aplikaci, dokud běží.
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}
