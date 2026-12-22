import Foundation

public enum UsageError: Error, Equatable {
    case cliNotFound
    case cliTooOld
    case notSignedIn
    /// Claude Code answered, but had no numbers. Usually a network problem that passes.
    case unavailable
    /// Claude Code answered with something else. Holds the start of its answer.
    case unexpected(String)
    case timedOut
    case failed(String)
}

/// Reads the answer to `claude -p "/usage" --output-format json`.
///
/// The lines that matter look like this:
///
///     Current session: 34% used · resets Dec 22, 7:30am (America/Los_Angeles)
///     Current week (all models): 18% used · resets Jan 3, 2027, 5pm (America/Los_Angeles)
///     Current session: 40% used · 2h 5m of 5h · resets Dec 23 at 1:30am (UTC)
///     Current session: 0% used
public enum UsageParser {
    struct Reply: Decodable {
        var result: String?
        var num_turns: Int?
    }

    public static func parse(json data: Data, now: Date) throws -> UsageSnapshot {
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw UsageError.failed("Claude Code gave an answer that Daybreak can't read.")
        }
        do {
            return try parse(text: reply.result ?? "", now: now)
        } catch {
            // A Claude Code that doesn't know /usage here sends it to a model as a question.
            // That costs tokens, so the caller must stop asking.
            if (reply.num_turns ?? 0) > 0 { throw UsageError.cliTooOld }
            throw error
        }
    }

    public static func parse(text: String, now: Date) throws -> UsageSnapshot {
        var session: UsageWindow?
        var week: UsageWindow?
        var others: [UsageWindow] = []

        for line in text.split(whereSeparator: \.isNewline) {
            guard let window = parse(line: String(line), now: now) else { continue }
            let name = window.name.lowercased()
            if name == "current session" {
                session = window
            } else if name == "current week" || name == "current week (all models)" {
                week = window
            } else if name.hasPrefix("current week (") {
                var model = window
                model.name = String(window.name.dropFirst("current week (".count).dropLast())
                    .replacingOccurrences(of: " only", with: "")
                others.append(model)
            }
        }

        if let session {
            return UsageSnapshot(session: session, week: week, others: others, fetchedAt: now)
        }
        if text.contains("using your subscription") { throw UsageError.unavailable }
        // Without a plan, /usage gives only what this one session cost.
        if text.contains("Total duration") { throw UsageError.notSignedIn }
        let answer = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        throw UsageError.unexpected(String(answer.prefix(200)))
    }

    static func parse(line: String, now: Date) -> UsageWindow? {
        let pattern = #"^\s*(.+?):\s*(\d+(?:\.\d+)?)% used\s*(?:·(.*))?$"#
        guard let m = groups(pattern, in: line), let name = m[1], let percent = m[2].flatMap(Double.init) else {
            return nil
        }
        // The rest is a list in no fixed order. Only the part with the reset matters here.
        let reset = (m[3] ?? "").components(separatedBy: "·")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.lowercased().hasPrefix("resets ") }
            .map { String($0.dropFirst("resets ".count)) }
        return UsageWindow(name: name, percentUsed: percent, resetsAt: reset.flatMap { resetDate($0, now: now) })
    }

    /// Reads "Dec 22, 7:30am (America/Los_Angeles)", "Jan 3, 2027, 5pm (UTC)" or "5pm (UTC)".
    /// Claude Code cuts off the seconds, so a minute is added: better a moment late than early.
    static func resetDate(_ text: String, now: Date) -> Date? {
        let pattern = #"^(?:([A-Za-z]{3})[a-z]* (\d{1,2})(?:, (\d{4}))?(?:,| at) )?(\d{1,2})(?::(\d{2}))? ?([ap])m(?: \((.+)\))?$"#
        guard let m = groups(pattern, in: text), var hour = m[4].flatMap({ Int($0) }) else { return nil }
        hour = hour % 12 + (m[6]?.lowercased() == "p" ? 12 : 0)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = m[7].flatMap { TimeZone(identifier: $0) } ?? .current
        var parts = calendar.dateComponents([.year, .month, .day], from: now)
        parts.hour = hour
        parts.minute = m[5].flatMap { Int($0) } ?? 0
        let margin: TimeInterval = 60

        if let monthName = m[1] {
            let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            guard let month = months.firstIndex(of: monthName.lowercased()) else { return nil }
            parts.month = month + 1
            parts.day = m[2].flatMap { Int($0) }
            if let year = m[3].flatMap({ Int($0) }) {
                parts.year = year
            } else if let date = calendar.date(from: parts), date < now.addingTimeInterval(-180 * 86400) {
                parts.year = (parts.year ?? 0) + 1 // "Jan 2", read in December
            }
            return calendar.date(from: parts)?.addingTimeInterval(margin)
        }
        // Only a time of day: the next time the clock shows it.
        guard let date = calendar.date(from: parts)?.addingTimeInterval(margin) else { return nil }
        return date > now ? date : calendar.date(byAdding: .day, value: 1, to: date)
    }

    private static func groups(_ pattern: String, in text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { i in
            Range(match.range(at: i), in: text).map { String(text[$0]) }
        }
    }
}
