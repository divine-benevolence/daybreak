import Foundation

public enum Wording {
    /// "2h 14m", "3d 4h", "under a minute". Rounds up, so it never says a reset is nearer than it is.
    public static func left(until date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds <= 60 { return "under a minute" }
        let minutes = Int((seconds / 60).rounded(.up))
        let (d, h, m) = (minutes / 1440, minutes % 1440 / 60, minutes % 60)
        if d > 0 { return h > 0 ? "\(d)d \(h)h" : "\(d)d" }
        if h > 0 { return m > 0 ? "\(h)h \(m)m" : "\(h)h" }
        return "\(m)m"
    }
}
