import AppKit
import DaybreakCore
import Foundation
import ServiceManagement

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var error: UsageError?
    /// The `claude` that was asked last, shown beside a problem.
    @Published private(set) var cliPath: String?
    @Published private(set) var isRefreshing = false
    @Published private(set) var now = Date()
    // Kept here and not in the views: in the macOS 27 SDK, @State needs a plugin that only Xcode has,
    // and Daybreak should build with the Command Line Tools alone.
    @Published var showsSettings = false
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    @Published var preferences: Preferences {
        didSet {
            guard preferences != oldValue else { return }
            preferences.save()
            if preferences.cliPath != oldValue.cliPath { cli = nil }
            onChange?()
        }
    }

    var onChange: (() -> Void)?
    let pinger = Pinger()

    private var cli: ClaudeCLI?
    private var nextRefresh = Date.distantPast
    private var sessionWatcher: ResetWatcher
    private var weekWatcher: ResetWatcher
    private var timer: Timer?
    private var activity: NSObjectProtocol?

    init() {
        preferences = .load()
        snapshot = Self.load("snapshot")
        sessionWatcher = Self.load("sessionWatcher") ?? ResetWatcher()
        weekWatcher = Self.load("weekWatcher") ?? ResetWatcher()
    }

    func start() {
        pinger.askPermission()
        // Without this, macOS slows the timer of an app with no windows, and the ping comes late.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Watching for the usage reset")
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        timer.tolerance = 3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(macWoke),
                                                          name: NSWorkspace.didWakeNotification, object: nil)
        tick()
    }

    @objc private func macWoke() {
        nextRefresh = Date().addingTimeInterval(10) // give the network time to come back
        tick()
    }

    private func tick() {
        now = Date()
        checkResets(with: nil)
        if now >= nextRefresh { refresh() }
        onChange?()
    }

    // MARK: Reading the usage

    func panelOpened() {
        now = Date()
        // Claude Code keeps an answer for a minute, so asking more often brings nothing new.
        if now.timeIntervalSince(snapshot?.fetchedAt ?? .distantPast) > 60, error != .cliTooOld { refresh() }
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        nextRefresh = Date().addingTimeInterval(Double(preferences.refreshMinutes) * 60)
        let known = cli
        let customPath = preferences.cliPath

        Task {
            let (cli, snapshot, error) = await Task.detached(priority: .utility) {
                Self.read(known: known, customPath: customPath)
            }.value
            finish(cli: cli, snapshot: snapshot, error: error)
        }
    }

    private func finish(cli: ClaudeCLI?, snapshot new: UsageSnapshot?, error: UsageError?) {
        now = Date()
        isRefreshing = false
        self.error = error
        cliPath = cli?.path
        self.cli = error == nil ? cli : nil // look for it again after a failure: it may have moved
        if let new {
            snapshot = new
            Self.save(new, "snapshot")
            checkResets(with: new)
        }
        // This Claude Code would spend tokens on each question. Ask only when the person presses Refresh.
        if error == .cliTooOld { nextRefresh = .distantFuture }
        onChange?()
    }

    private nonisolated static func read(known: ClaudeCLI?, customPath: String)
        -> (ClaudeCLI?, UsageSnapshot?, UsageError?) {
        // An empty folder of its own, so that no project is opened.
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Daybreak", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var asked: ClaudeCLI?
        var problem = UsageError.cliNotFound
        // The person's shell is asked only if Claude Code isn't found, or isn't signed in, without it.
        for askShell in [false, true] {
            let candidate = askShell ? nil : known
            guard let cli = candidate ?? ClaudeCLI.find(custom: customPath, askShell: askShell) else { continue }
            asked = cli
            do {
                return (cli, try cli.usage(workingDirectory: folder), nil)
            } catch {
                problem = error as? UsageError ?? .failed(error.localizedDescription)
            }
            if problem != .notSignedIn { break }
        }
        return (asked, nil, problem)
    }

    // MARK: Resets

    private func checkResets(with new: UsageSnapshot?) {
        let session = sessionWatcher.check(new?.session, now: now)
        let week = weekWatcher.check(new?.week, now: now)
        if new != nil || session != nil || week != nil {
            Self.save(sessionWatcher, "sessionWatcher")
            Self.save(weekWatcher, "weekWatcher")
        }
        guard session != nil || week != nil else { return }
        if new == nil { nextRefresh = now.addingTimeInterval(65) } // past Claude Code's one-minute cache

        // Both at once is one piece of news.
        if let week, preferences.pingOnWeek, week.wasBlocked || !preferences.onlyIfBlocked {
            pinger.ping(title: week.wasBlocked ? "Claude is ready again" : "Your Claude week has reset",
                        body: "Your weekly limit \(moment(week)).", sound: preferences.sound)
        } else if let session, preferences.pingOnReset, session.wasBlocked || !preferences.onlyIfBlocked {
            if let week = snapshot?.current(at: now).week, week.isFull {
                let until = week.resetsAt.map { " until \(clock($0))" } ?? ""
                pinger.ping(title: "Your 5-hour window has reset",
                            body: "Your weekly limit is still used up\(until).", sound: preferences.sound)
            } else {
                pinger.ping(title: session.wasBlocked ? "Claude is ready again" : "Your 5-hour window has reset",
                            body: "Your 5-hour window \(moment(session)).", sound: preferences.sound)
            }
        }
    }

    private func moment(_ event: ResetWatcher.Event) -> String {
        event.early ? "was reset early" : "reset at \(event.at.formatted(date: .omitted, time: .shortened))"
    }

    func testPing() {
        pinger.ping(title: "Claude is ready again", body: "This is what a reset looks and sounds like.",
                    sound: preferences.sound)
    }

    // MARK: Open at login

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSSound.beep()
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled // what macOS really did
    }

    // MARK: What to show

    var current: UsageSnapshot? { snapshot?.current(at: now) }
    var phase: Phase { Phase.of(snapshot, at: now, lowThreshold: preferences.lowThreshold) }

    /// The numbers are old enough that they may be wrong.
    var isStale: Bool {
        guard let snapshot else { return error != nil }
        return now.timeIntervalSince(snapshot.fetchedAt) > Double(preferences.refreshMinutes) * 60 * 3
    }

    var headline: String {
        guard let current else { return error == nil ? "Checking" : "No reading yet" }
        switch phase {
        case .fresh: return "Fresh 5-hour window"
        case .active: return "\(Int(current.session.percentUsed))% of 5 hours used"
        case .low: return "Running low"
        case .blocked: return current.session.isFull ? "5-hour limit reached" : "Weekly limit reached"
        case .unknown: return "No reading yet"
        }
    }

    var detail: String {
        guard let snapshot, let current else { return "" }
        if phase == .blocked, let date = unblockDate(snapshot, at: now) {
            return "Back at \(clock(date)), in \(Wording.left(until: date, now: now))"
        }
        if phase == .fresh { return "The clock starts with your next message" }
        return current.session.resetsAt.map { "Resets at \(clock($0)), in \(Wording.left(until: $0, now: now))" } ?? ""
    }

    var menuBarText: String {
        guard let snapshot, let current else { return "" }
        switch preferences.menuText {
        case .none:
            return ""
        case .percent:
            return "\(Int(current.session.percentUsed))%"
        case .timeLeft:
            let date = unblockDate(snapshot, at: now) ?? current.session.resetsAt
            return date.map { Wording.left(until: $0, now: now).replacingOccurrences(of: "under a minute", with: "<1m") } ?? ""
        }
    }

    /// "7:31 AM" today, "Fri 7:31 AM" on another day.
    func clock(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDate(date, inSameDayAs: now) { return time }
        return "\(date.formatted(.dateTime.weekday(.abbreviated))) \(time)"
    }

    // MARK: Saving

    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private static func save<T: Encodable>(_ value: T, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
