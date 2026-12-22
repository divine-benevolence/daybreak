import Foundation

/// The icon for each phase: the name of an SF Symbol ("sunrise.fill") or an emoji.
public struct IconSet: Codable, Equatable, Sendable {
    public var fresh, active, low, blocked, unknown: String

    public init(fresh: String, active: String, low: String, blocked: String, unknown: String) {
        self.fresh = fresh
        self.active = active
        self.low = low
        self.blocked = blocked
        self.unknown = unknown
    }

    public subscript(phase: Phase) -> String {
        get {
            switch phase {
            case .fresh: return fresh
            case .active: return active
            case .low: return low
            case .blocked: return blocked
            case .unknown: return unknown
            }
        }
        set {
            switch phase {
            case .fresh: fresh = newValue
            case .active: active = newValue
            case .low: low = newValue
            case .blocked: blocked = newValue
            case .unknown: unknown = newValue
            }
        }
    }

    public static let sky = IconSet(fresh: "sunrise.fill", active: "sun.max.fill", low: "cloud.sun.fill",
                                    blocked: "cloud.fill", unknown: "sun.haze")
    public static let storm = IconSet(fresh: "sunrise", active: "sun.max", low: "cloud.sun",
                                      blocked: "cloud.bolt.rain.fill", unknown: "cloud.fog")
    public static let night = IconSet(fresh: "moon.stars.fill", active: "moon.fill", low: "cloud.moon.fill",
                                      blocked: "moon.zzz.fill", unknown: "moon")
    public static let battery = IconSet(fresh: "battery.100", active: "battery.50", low: "battery.25",
                                        blocked: "battery.0", unknown: "bolt.slash")
    public static let emoji = IconSet(fresh: "🌅", active: "☀️", low: "⛅️", blocked: "☁️", unknown: "🌫️")

    public static let presets: [(name: String, icons: IconSet)] = [
        ("Sky", sky), ("Storm", storm), ("Night", night), ("Battery", battery), ("Emoji", emoji),
    ]
}
