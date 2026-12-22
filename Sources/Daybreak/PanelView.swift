import AppKit
import DaybreakCore
import SwiftUI

struct PanelView: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        Group {
            if store.showsSettings {
                SettingsView(store: store)
            } else {
                usage
            }
        }
        .frame(width: 320)
    }

    private var usage: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                PhaseIcon(value: store.preferences.icons[store.phase], phase: store.phase, size: 30)
                    .frame(width: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.headline).font(.headline)
                    if !store.detail.isEmpty {
                        Text(store.detail).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }

            if let current = store.current {
                VStack(alignment: .leading, spacing: 12) {
                    WindowRow(title: "5-hour window", window: current.session, store: store)
                    if let week = current.week {
                        WindowRow(title: "This week", window: week, store: store)
                    }
                    ForEach(current.others, id: \.name) { window in
                        WindowRow(title: "This week, \(window.name)", window: window, store: store)
                    }
                }
            }

            if let error = store.error { ErrorNote(error: error, cliPath: store.cliPath) }

            Divider()
            footer
        }
        .padding(16)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text(updated).font(.caption).foregroundStyle(.secondary)
            Spacer()
            if store.isRefreshing {
                ProgressView().controlSize(.small)
            } else {
                Button { store.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .help("Refresh")
                    .accessibilityLabel("Refresh")
            }
            Button { store.showsSettings = true } label: { Image(systemName: "gearshape") }
                .help("Settings")
                .accessibilityLabel("Settings")
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .help("Quit Daybreak")
                .accessibilityLabel("Quit Daybreak")
        }
        .buttonStyle(.borderless)
    }

    private var updated: String {
        guard let date = store.snapshot?.fetchedAt else { return "" }
        return "Updated \(store.clock(date))"
    }
}

@MainActor
struct WindowRow: View {
    var title: String
    var window: UsageWindow
    var store: UsageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(window.percentUsed))%").monospacedDigit()
            }
            .font(.callout)
            ProgressView(value: min(window.percentUsed, 100), total: 100).tint(barColor)
            Text(reset).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var reset: String {
        guard let date = window.resetsAt else { return window.percentUsed > 0 ? "Reset time unknown" : "Not started" }
        return "Resets \(store.clock(date)), in \(Wording.left(until: date, now: store.now))"
    }

    private var barColor: Color {
        if window.isFull { return .red }
        return window.percentUsed >= store.preferences.lowThreshold ? .orange : .accentColor
    }
}

struct ErrorNote: View {
    var error: UsageError
    var cliPath: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(message, systemImage: "exclamationmark.triangle").font(.callout)
            if let cliPath {
                Text("Asked \(cliPath)").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var message: String {
        switch error {
        case .cliNotFound:
            return "Claude Code isn't on this Mac, or Daybreak can't find it. Install it from claude.com/claude-code, or set its path in Settings."
        case .cliTooOld:
            return "Your Claude Code is too old to share usage. Run \"claude update\" in Terminal, then press Refresh."
        case .notSignedIn:
            return "Claude Code answered without any plan usage. Check in Terminal that \"claude\" is signed in with a Claude plan and not an API key."
        case .unavailable:
            return "Claude didn't send any numbers. Daybreak will try again."
        case .unexpected(let answer):
            return answer.isEmpty ? "Claude Code gave an empty answer." : "Claude Code answered: \(answer)"
        case .timedOut:
            return "Claude Code took too long to answer. Daybreak will try again."
        case .failed(let reason):
            return reason
        }
    }
}
