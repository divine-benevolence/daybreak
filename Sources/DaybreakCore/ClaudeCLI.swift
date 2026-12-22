import Foundation

/// Asks Claude Code, already signed in on this Mac, for the usage numbers.
/// Daybreak never sees a password, token or cookie: Claude Code does the asking.
/// It runs with the person's own settings, hooks included.
public struct ClaudeCLI: Sendable {
    /// `/usage` is answered by Claude Code itself. No model runs and no tokens are used.
    static let arguments = ["-p", "/usage", "--output-format", "json", "--no-session-persistence"]

    public var path: String
    var shell: ShellSettings

    public init(path: String) { self.init(path: path, shell: ShellSettings()) }

    init(path: String, shell: ShellSettings) {
        self.path = path
        self.shell = shell
    }

    /// What Terminal knows and an app opened from the Finder doesn't.
    struct ShellSettings: Equatable, Sendable {
        var searchPath: [String] = []
        /// Claude Code keeps its sign-in here if the person has moved it with CLAUDE_CONFIG_DIR.
        var configFolder: String?

        static let marker = "__DAYBREAK__"

        static func read() -> ShellSettings {
            let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
            let script = #"printf '\n\#(marker)%s\n' "$PATH" "$CLAUDE_CONFIG_DIR""#
            guard let data = try? run(shell, ["-ilc", script], timeout: 10) else { return ShellSettings() }
            return parse(String(decoding: data, as: UTF8.self))
        }

        /// Skips whatever else the person's shell prints when it starts.
        static func parse(_ output: String) -> ShellSettings {
            let values = output.split(whereSeparator: \.isNewline).map(String.init)
                .filter { $0.hasPrefix(marker) }.map { String($0.dropFirst(marker.count)) }
            guard values.count == 2 else { return ShellSettings() }
            return ShellSettings(searchPath: values[0].split(separator: ":").map(String.init),
                                 configFolder: values[1].isEmpty ? nil : values[1])
        }
    }

    /// The person's own path, or else the usual places. Their shell is left alone unless `askShell` is set.
    /// Then the `claude` that Terminal would run comes first.
    public static func find(custom: String = "", askShell: Bool = false) -> ClaudeCLI? {
        let shell = askShell ? ShellSettings.read() : ShellSettings()
        let home = NSHomeDirectory()
        if !custom.isEmpty {
            let path = custom.hasPrefix("~/") ? home + custom.dropFirst(1) : custom
            return isRunnable(path) ? ClaudeCLI(path: path, shell: shell) : nil
        }
        let usual = ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
                     "\(home)/.claude/local/claude", "\(home)/.npm-global/bin/claude", "\(home)/.bun/bin/claude"]
        let places = shell.searchPath.filter { $0.hasPrefix("/") }.map { "\($0)/claude" } + usual
        return places.first(where: isRunnable).map { ClaudeCLI(path: $0, shell: shell) }
    }

    /// Blocks until Claude Code answers. Call it off the main thread.
    public func usage(workingDirectory: URL, timeout: TimeInterval = 45) throws -> UsageSnapshot {
        // Apps opened from the Finder get a bare PATH, and an npm install needs to find node.
        var env = ProcessInfo.processInfo.environment
        let folder = URL(fileURLWithPath: path).deletingLastPathComponent().path
        let usual = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        env["PATH"] = ([folder] + shell.searchPath + usual).joined(separator: ":")
        if let configFolder = shell.configFolder { env["CLAUDE_CONFIG_DIR"] = configFolder }
        let data = try Self.run(path, Self.arguments, environment: env, directory: workingDirectory, timeout: timeout)
        return try UsageParser.parse(json: data, now: Date())
    }

    private static func isRunnable(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue
            && FileManager.default.isExecutableFile(atPath: path)
    }

    static func run(_ path: String, _ arguments: [String], environment: [String: String]? = nil,
                    directory: URL? = nil, timeout: TimeInterval) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        if let environment { process.environment = environment }
        if let directory { process.currentDirectoryURL = directory }
        let output = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do { try process.run() } catch { throw UsageError.failed("Claude Code could not be started.") }

        let done = DispatchSemaphore(value: 0)
        let box = Box()
        DispatchQueue.global(qos: .utility).async {
            box.data = output.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }
        if done.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            throw UsageError.timedOut
        }
        process.waitUntilExit()
        if box.data.isEmpty { throw UsageError.failed("Claude Code gave no answer.") }
        return box.data
    }

    /// Written once before the semaphore is signalled and read once after it.
    private final class Box: @unchecked Sendable { var data = Data() }
}
