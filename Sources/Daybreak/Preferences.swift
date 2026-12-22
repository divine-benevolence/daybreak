import DaybreakCore
import Foundation

enum MenuText: String, Codable, CaseIterable {
    case none, percent, timeLeft

    var title: String {
        switch self {
        case .none: return "Icon only"
        case .percent: return "Percent used"
        case .timeLeft: return "Time to reset"
        }
    }
}

struct Preferences: Codable, Equatable {
    var pingOnReset = true
    var onlyIfBlocked = false
    var pingOnWeek = true
    /// The name of a system sound, the path of an audio file, or empty for silence.
    var sound = "Glass"
    var icons = IconSet.sky
    var colorIcons = true
    var menuText = MenuText.percent
    var lowThreshold = 80.0
    var refreshMinutes = 5
    var cliPath = ""

    private static let key = "preferences"

    static func load() -> Preferences {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode(Preferences.self, from: data) else { return Preferences() }
        return saved
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}
