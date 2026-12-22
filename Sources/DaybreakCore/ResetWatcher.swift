import Foundation

/// Remembers the window that is running and says, once, when it has reset.
/// It is Codable, so a reset that happens while the Mac sleeps is still noticed.
public struct ResetWatcher: Codable, Equatable, Sendable {
    public struct Event: Equatable, Sendable {
        public var at: Date
        /// The limit had been hit, so the person was waiting for this.
        public var wasBlocked: Bool
        /// It came before its time, for example when Anthropic resets everybody's limits.
        public var early: Bool
    }

    private var running: UsageWindow?

    public init() {}

    /// Call with each new reading, and with nil as time passes.
    public mutating func check(_ reading: UsageWindow?, now: Date) -> Event? {
        var event: Event?

        if let old = running, let due = old.resetsAt {
            if now >= due {
                event = Event(at: due, wasBlocked: old.isFull, early: false)
                running = nil
            } else if let new = reading, new.percentUsed < old.percentUsed, movedOn(from: due, to: new.resetsAt) {
                event = Event(at: now, wasBlocked: old.isFull, early: true)
                running = nil
            }
        }

        // An old reading can still describe the window that just ended: don't follow it again.
        if let new = reading, let due = new.resetsAt, due > now { running = new }

        // Nobody needs to hear about a reset of two days ago.
        if let e = event, now.timeIntervalSince(e.at) > 12 * 3600 { return nil }
        return event
    }

    private func movedOn(from old: Date, to new: Date?) -> Bool {
        guard let new else { return true }
        return new.timeIntervalSince(old) > 15 * 60
    }
}
