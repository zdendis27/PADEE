// Haptika (vibrace) na hodinkách.
//
// Na kurtu se hráč na hodinky skoro nedívá, proto každý bod potvrdí
// jemné ťuknutí a důležité chvíle (gem, set, mečbol) výraznější vibrace.

import WatchKit

/// Druhy vibrací, které aplikace používá. Vlastní `enum` místo přímého
/// `WKHapticType` nám dovolí v testech ověřit, co se mělo zahrát.
enum HapticEvent: Equatable {
    /// Připsaný bod.
    case point
    /// Vyhraný gem.
    case game
    /// Vyhraný set nebo zápas.
    case set
    /// Příští bod rozhoduje set nebo zápas (setbol, mečbol).
    case bigPoint
    /// Vrácený bod.
    case undo
}

/// Cokoli, co umí zahrát vibraci. Ve hře je to `WatchHaptics`,
/// v testech jednoduchá „nahrávačka“, která si události jen zapíše.
protocol HapticPlaying {
    func play(_ event: HapticEvent)
}

/// Skutečná haptika přes WatchKit.
struct WatchHaptics: HapticPlaying {
    func play(_ event: HapticEvent) {
        let type: WKHapticType = switch event {
        case .point: .click
        case .game: .directionUp
        case .set: .success
        case .bigPoint: .notification
        case .undo: .retry
        }
        WKInterfaceDevice.current().play(type)
    }
}
