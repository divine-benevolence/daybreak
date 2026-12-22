import XCTest
@testable import DaybreakCore

final class CoreTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-22T13:06:00Z")! // 5:06 am in Los Angeles

    func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    func window(_ percent: Double, _ hours: Double?) -> UsageWindow {
        UsageWindow(name: "Current session", percentUsed: percent, resetsAt: hours.map { now.addingTimeInterval($0 * 3600) })
    }
    func snapshot(_ percent: Double, _ hours: Double?, week: Double = 18) -> UsageSnapshot {
        UsageSnapshot(session: window(percent, hours), week: window(week, 80), fetchedAt: now)
    }
    func json(_ result: String, turns: Int = 0) -> Data {
        try! JSONSerialization.data(withJSONObject: ["result": result, "num_turns": turns])
    }

    // MARK: Parser. The texts are what Claude Code 2.1.355 prints.

    func testReadsAllWindows() throws {
        let s = try UsageParser.parse(json: json("""
        You are currently using your subscription to power your Claude Code usage

        Current session: 34% used · resets Dec 22, 7:30am (America/Los_Angeles)
        Current week (all models): 18% used · resets Dec 25, 1:06pm (America/Los_Angeles)
        Current week (Sonnet only): 5% used · resets Dec 25, 1:06pm (America/Los_Angeles)
        """), now: now)
        XCTAssertEqual(s.session.percentUsed, 34)
        XCTAssertEqual(s.session.resetsAt, date("2026-12-22T15:31:00Z"))
        XCTAssertEqual(s.week?.percentUsed, 18)
        XCTAssertEqual(s.week?.resetsAt, date("2026-12-25T21:07:00Z"))
        XCTAssertEqual(s.others.map(\.name), ["Sonnet"])
    }

    /// Some plans get more parts in the line. The numbers are made up.
    func testReadsElapsedTimeBeforeTheReset() throws {
        let s = try UsageParser.parse(text: """
        Current session: 40% used · 2h 5m of 5h · resets Dec 23 at 1:30am (UTC)
        Current week (all models): 55% used · day 3 of 7 · resets Dec 27 at 6am (UTC)
        """, now: now)
        XCTAssertEqual(s.session.percentUsed, 40)
        XCTAssertEqual(s.session.resetsAt, date("2026-12-23T01:31:00Z"))
        XCTAssertEqual(s.week?.percentUsed, 55)
        XCTAssertEqual(s.week?.resetsAt, date("2026-12-27T06:01:00Z"))
    }

    func testUnusedWindowHasNoReset() throws {
        let s = try UsageParser.parse(text: "Current session: 0% used\nCurrent week (all models): 18% used · resets Dec 25, 1pm (UTC)", now: now)
        XCTAssertEqual(s.session.percentUsed, 0)
        XCTAssertNil(s.session.resetsAt)
        XCTAssertEqual(Phase.of(s, at: now), .fresh)
    }

    func testDates() {
        XCTAssertEqual(UsageParser.resetDate("Jan 3, 2027, 5:07pm (America/Los_Angeles)", now: now), date("2027-01-04T01:08:00Z"))
        XCTAssertEqual(UsageParser.resetDate("Jan 2, 5pm (UTC)", now: now), date("2027-01-02T17:01:00Z"))
        XCTAssertEqual(UsageParser.resetDate("Dec 22 at 5pm (UTC)", now: now), date("2026-12-22T17:01:00Z"))
        XCTAssertEqual(UsageParser.resetDate("12am (UTC)", now: now), date("2026-12-23T00:01:00Z"))
        XCTAssertEqual(UsageParser.resetDate("12:30pm (UTC)", now: now), date("2026-12-23T12:31:00Z"))
        XCTAssertNil(UsageParser.resetDate("soon", now: now))
    }

    func testErrors() {
        func error(_ data: Data) -> UsageError? {
            do { _ = try UsageParser.parse(json: data, now: now); return nil } catch { return error as? UsageError }
        }
        XCTAssertEqual(error(json("You are currently using your subscription to power your Claude Code usage")), .unavailable)
        XCTAssertEqual(error(json("Estimated cost:        $0.0000\nTotal duration (API):  0s")), .notSignedIn)
        XCTAssertEqual(error(json("I can help you check usage!", turns: 1)), .cliTooOld)
        XCTAssertEqual(error(json("Unknown command: /usage")), .unexpected("Unknown command: /usage"))
        XCTAssertNotNil(error(Data("nonsense".utf8)))
    }

    func testReadsShellSettingsPastTheNoise() {
        let s = ClaudeCLI.ShellSettings.parse("Welcome!\n\n__DAYBREAK__/a/bin:/b\n\n__DAYBREAK__/opt/claude-config\n")
        XCTAssertEqual(s, .init(searchPath: ["/a/bin", "/b"], configFolder: "/opt/claude-config"))
        XCTAssertNil(ClaudeCLI.ShellSettings.parse("\n__DAYBREAK__/a\n\n__DAYBREAK__\n").configFolder)
        XCTAssertEqual(ClaudeCLI.ShellSettings.parse("nothing"), .init())
    }

    // MARK: Phase

    func testPhases() {
        XCTAssertEqual(Phase.of(nil, at: now), .unknown)
        XCTAssertEqual(Phase.of(snapshot(0, nil), at: now), .fresh)
        XCTAssertEqual(Phase.of(snapshot(34, 2), at: now), .active)
        XCTAssertEqual(Phase.of(snapshot(85, 2), at: now), .low)
        XCTAssertEqual(Phase.of(snapshot(100, 2), at: now), .blocked)
        XCTAssertEqual(Phase.of(snapshot(0, nil, week: 100), at: now), .blocked)
    }

    func testCloudsPartAtTheResetWithNoNewReading() {
        let s = snapshot(100, 2)
        XCTAssertEqual(Phase.of(s, at: now.addingTimeInterval(7199)), .blocked)
        XCTAssertEqual(Phase.of(s, at: now.addingTimeInterval(7200)), .fresh)
        XCTAssertEqual(unblockDate(s, at: now), now.addingTimeInterval(7200))
    }

    // MARK: Resets

    func testPingsOnceAtTheReset() {
        var w = ResetWatcher()
        XCTAssertNil(w.check(window(100, 1), now: now))
        XCTAssertNil(w.check(nil, now: now.addingTimeInterval(3599)))
        XCTAssertEqual(w.check(nil, now: now.addingTimeInterval(3601)),
                       .init(at: now.addingTimeInterval(3600), wasBlocked: true, early: false))
        // The old reading comes back once more from Claude Code's cache.
        XCTAssertNil(w.check(window(100, 1), now: now.addingTimeInterval(3610)))
        XCTAssertNil(w.check(window(0, nil), now: now.addingTimeInterval(3700)))
    }

    func testNextWindowPingsToo() {
        var w = ResetWatcher()
        _ = w.check(window(50, 1), now: now)
        XCTAssertEqual(w.check(window(3, 6), now: now.addingTimeInterval(4000))?.wasBlocked, false)
        XCTAssertNotNil(w.check(nil, now: now.addingTimeInterval(6 * 3600 + 1)))
    }

    func testUnusedWindowNeverPings() {
        var w = ResetWatcher()
        XCTAssertNil(w.check(window(0, nil), now: now))
        XCTAssertNil(w.check(window(0, nil), now: now.addingTimeInterval(20 * 3600)))
    }

    func testEarlyReset() {
        var w = ResetWatcher()
        _ = w.check(window(90, 3), now: now)
        XCTAssertNil(w.check(window(92, 3.01), now: now.addingTimeInterval(60)))
        XCTAssertEqual(w.check(window(0, nil), now: now.addingTimeInterval(600))?.early, true)
    }

    func testSurvivesSleepButNotForDays() throws {
        var w = ResetWatcher()
        _ = w.check(window(100, 1), now: now)
        let saved = try JSONEncoder().encode(w)
        var morning = try JSONDecoder().decode(ResetWatcher.self, from: saved)
        var nextWeek = morning
        XCTAssertNotNil(morning.check(nil, now: now.addingTimeInterval(8 * 3600)))
        XCTAssertNil(nextWeek.check(nil, now: now.addingTimeInterval(7 * 86400)))
    }

    func testWording() {
        XCTAssertEqual(Wording.left(until: now.addingTimeInterval(30), now: now), "under a minute")
        XCTAssertEqual(Wording.left(until: now.addingTimeInterval(8040), now: now), "2h 14m")
        XCTAssertEqual(Wording.left(until: now.addingTimeInterval(7200), now: now), "2h")
        XCTAssertEqual(Wording.left(until: now.addingTimeInterval(76 * 3600), now: now), "3d 4h")
    }

    // MARK: Running Claude Code, with a stand-in script

    func testRunsTheCLI() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func script(_ name: String, _ body: String) throws -> String {
            let file = dir.appendingPathComponent(name)
            try "#!/bin/sh\n\(body)\n".write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            return file.path
        }
        let good = try script("good", #"[ "$2" = /usage ] && echo '{"result":"Current session: 7% used","num_turns":0}'"#)
        let cli = try XCTUnwrap(ClaudeCLI.find(custom: good))
        XCTAssertEqual(try cli.usage(workingDirectory: dir).session.percentUsed, 7)

        let slow = ClaudeCLI(path: try script("slow", "exec sleep 5"))
        XCTAssertThrowsError(try slow.usage(workingDirectory: dir, timeout: 0.3)) {
            XCTAssertEqual($0 as? UsageError, .timedOut)
        }
        XCTAssertNil(ClaudeCLI.find(custom: "/nowhere/claude"))
    }
}
