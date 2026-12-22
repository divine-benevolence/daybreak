import AppKit
import DaybreakCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Settings").font(.headline)
                Spacer()
                Button("Done") { store.showsSettings = false }
            }
            alerts
            Divider()
            icons
            Divider()
            general
        }
        .padding(16)
    }

    // MARK: Alerts

    private var alerts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Alerts").font(.subheadline.bold())
            Toggle("Ping me when the 5-hour window resets", isOn: $store.preferences.pingOnReset)
            Toggle("Ping me when the week resets", isOn: $store.preferences.pingOnWeek)
            Toggle("Only if I had hit the limit", isOn: $store.preferences.onlyIfBlocked)
            HStack {
                Picker("Sound", selection: sound) {
                    Text("None").tag("")
                    ForEach(Pinger.systemSounds, id: \.self) { Text($0).tag($0) }
                    if store.preferences.sound.hasPrefix("/") {
                        Text(URL(fileURLWithPath: store.preferences.sound).lastPathComponent)
                            .tag(store.preferences.sound)
                    }
                }
                Button("Choose File…", action: chooseSound)
            }
            Button("Send a Test Ping") { store.testPing() }
        }
    }

    /// Plays each sound as it is picked.
    private var sound: Binding<String> {
        Binding(get: { store.preferences.sound }, set: {
            store.preferences.sound = $0
            store.pinger.play($0)
        })
    }

    private func chooseSound() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.message = "Choose the sound for a reset"
        if panel.runModal() == .OK, let url = panel.url { sound.wrappedValue = url.path }
    }

    // MARK: Icons

    private var icons: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Icons").font(.subheadline.bold())
                Spacer()
                Menu("Presets") {
                    ForEach(IconSet.presets, id: \.name) { preset in
                        Button(preset.name) { store.preferences.icons = preset.icons }
                    }
                }
                .fixedSize()
            }
            ForEach(Phase.allCases, id: \.self) { phase in
                IconRow(phase: phase, value: $store.preferences.icons[phase])
            }
            Text("Type any emoji or SF Symbol name.").font(.caption).foregroundStyle(.secondary)
            Toggle("Color in the menu bar", isOn: $store.preferences.colorIcons)
        }
    }

    // MARK: General

    private var general: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("General").font(.subheadline.bold())
            Picker("Next to the icon", selection: $store.preferences.menuText) {
                ForEach(MenuText.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Running low from", selection: $store.preferences.lowThreshold) {
                ForEach([60.0, 70, 80, 90], id: \.self) { Text("\(Int($0))%").tag($0) }
            }
            Picker("Check every", selection: $store.preferences.refreshMinutes) {
                ForEach([2, 5, 10, 30], id: \.self) { Text("\($0) minutes").tag($0) }
            }
            TextField("Path to claude (found automatically)", text: $store.preferences.cliPath)
                .textFieldStyle(.roundedBorder)
            Toggle("Open at login", isOn: Binding(get: { store.opensAtLogin }, set: { store.setOpensAtLogin($0) }))
        }
    }
}

struct IconRow: View {
    var phase: Phase
    @Binding var value: String

    var body: some View {
        HStack(spacing: 8) {
            PhaseIcon(value: value, phase: phase, size: 15).frame(width: 24)
            Text(title).frame(width: 84, alignment: .leading)
            TextField(title, text: $value)
                .textFieldStyle(.roundedBorder)
                .foregroundStyle(Icons.isValid(value) ? Color.primary : Color.red)
            Menu {
                ForEach(Icons.suggestions, id: \.self) { name in
                    Button { value = name } label: { Label(name, systemImage: name) }
                }
            } label: {
                Image(systemName: "chevron.down")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Suggestions for \(title)")
        }
        .font(.callout)
    }

    private var title: String {
        switch phase {
        case .fresh: return "Unused"
        case .active: return "In use"
        case .low: return "Running low"
        case .blocked: return "Limit reached"
        case .unknown: return "No reading"
        }
    }
}
