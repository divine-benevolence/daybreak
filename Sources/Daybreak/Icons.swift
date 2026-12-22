import AppKit
import DaybreakCore
import SwiftUI

enum Icons {
    /// Offered in Settings. Any other SF Symbol name or emoji can be typed.
    static let suggestions = [
        "sunrise.fill", "sun.horizon.fill", "sun.max.fill", "sunset.fill", "cloud.sun.fill",
        "cloud.fill", "cloud.rain.fill", "cloud.bolt.fill", "cloud.snow.fill",
        "moon.fill", "moon.stars.fill", "moon.zzz.fill",
        "sparkles", "bolt.fill", "flame.fill", "leaf.fill", "cup.and.saucer.fill", "hourglass", "lock.fill",
    ]

    /// SF Symbol names are plain ASCII, so anything else is drawn as text.
    static func isEmoji(_ value: String) -> Bool {
        !value.isEmpty && value.unicodeScalars.contains { !$0.isASCII }
    }

    static func isSymbol(_ value: String) -> Bool {
        NSImage(systemSymbolName: value, accessibilityDescription: nil) != nil
    }

    static func isValid(_ value: String) -> Bool { isEmoji(value) || isSymbol(value) }

    /// The icon itself, or the default one while a name is mistyped or half typed.
    static func symbolName(_ value: String, phase: Phase) -> String {
        isSymbol(value) ? value : IconSet.sky[phase]
    }

    static func menuBarImage(_ value: String, phase: Phase, colored: Bool) -> NSImage? {
        let base = NSImage(systemSymbolName: symbolName(value, phase: phase), accessibilityDescription: nil)
        let size = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        guard colored else {
            let image = base?.withSymbolConfiguration(size)
            image?.isTemplate = true // takes the color of the menu bar
            return image
        }
        let image = base?.withSymbolConfiguration(size.applying(.init(paletteColors: palette(phase))))
        image?.isTemplate = false
        return image
    }

    static func palette(_ phase: Phase) -> [NSColor] {
        switch phase {
        case .fresh: return [.systemOrange, .systemYellow]
        case .active: return [.systemYellow, .systemOrange]
        case .low: return [.systemGray, .systemOrange]
        case .blocked: return [.systemGray, .systemBlue]
        case .unknown: return [.systemGray, .systemGray]
        }
    }
}

struct PhaseIcon: View {
    var value: String
    var phase: Phase
    var size: CGFloat

    var body: some View {
        Group {
            if Icons.isEmoji(value) {
                Text(value)
            } else {
                Image(systemName: Icons.symbolName(value, phase: phase))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color(nsColor: Icons.palette(phase)[0]), Color(nsColor: Icons.palette(phase)[1]))
            }
        }
        .font(.system(size: size))
        .accessibilityHidden(true)
    }
}
