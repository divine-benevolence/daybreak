import Foundation

/// One limit, such as the 5-hour session or the week.
public struct UsageWindow: Codable, Equatable, Sendable {
    public var name: String
    public var percentUsed: Double
    /// Nil when the window has not started yet: nothing has been used, so nothing is due to reset.
    public var resetsAt: Date?

    public init(name: String, percentUsed: Double, resetsAt: Date?) {
        self.name = name
        self.percentUsed = percentUsed
        self.resetsAt = resetsAt
    }

    /// The window as it stands at `now`. Once its reset time has passed it is empty again,
    /// even if Claude has not been asked since.
    public func current(at now: Date) -> UsageWindow {
        guard let resetsAt, now >= resetsAt else { return self }
        return UsageWindow(name: name, percentUsed: 0, resetsAt: nil)
    }

    public var isFull: Bool { percentUsed >= 100 }
}

public struct UsageSnapshot: Codable, Equatable, Sendable {
    public var session: UsageWindow
    public var week: UsageWindow?
    /// Limits for a single model. They are shown, but they don't change the icon.
    public var others: [UsageWindow]
    public var fetchedAt: Date

    public init(session: UsageWindow, week: UsageWindow?, others: [UsageWindow] = [], fetchedAt: Date) {
        self.session = session
        self.week = week
        self.others = others
        self.fetchedAt = fetchedAt
    }

    public func current(at now: Date) -> UsageSnapshot {
        UsageSnapshot(session: session.current(at: now), week: week?.current(at: now),
                      others: others.map { $0.current(at: now) }, fetchedAt: fetchedAt)
    }
}

/// What the menu bar icon stands for.
public enum Phase: String, CaseIterable, Codable, Sendable {
    case fresh, active, low, blocked, unknown

    public static func of(_ snapshot: UsageSnapshot?, at now: Date, lowThreshold: Double = 80) -> Phase {
        guard let s = snapshot?.current(at: now) else { return .unknown }
        if s.session.isFull || s.week?.isFull == true { return .blocked }
        if max(s.session.percentUsed, s.week?.percentUsed ?? 0) >= lowThreshold { return .low }
        return s.session.percentUsed == 0 ? .fresh : .active
    }
}

/// When Claude can be used again, if it is blocked: the later of the full windows' resets.
public func unblockDate(_ snapshot: UsageSnapshot, at now: Date) -> Date? {
    let s = snapshot.current(at: now)
    return [s.session, s.week].compactMap { $0 }.filter(\.isFull).compactMap(\.resetsAt).max()
}
