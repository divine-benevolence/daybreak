import AppKit
import DaybreakCore
import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // menu bar only: no Dock icon, no windows
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let store = UsageStore()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var clickMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        item.button?.imagePosition = .imageLeading
        statusItem = item

        let host = NSHostingController(rootView: PanelView(store: store))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.delegate = self

        store.onChange = { [weak self] in self?.updateStatusItem() }
        store.start()
        updateStatusItem()
    }

    @objc private func togglePanel() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        store.panelOpened()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        watchForClicksOutside()
    }

    // MARK: Closing the panel

    /// `.transient` should do this, but it often misses clicks when the app has no Dock icon.
    /// The monitor sees only mouse clicks in other apps, and only while the panel is open.
    private func watchForClicksOutside() {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in self?.clickedOutside() }
        }
    }

    private func clickedOutside() {
        // A click on our own icon is left to togglePanel, or the panel would close and open again.
        if let icon = statusItem?.button?.window?.frame, icon.contains(NSEvent.mouseLocation) { return }
        popover.performClose(nil)
    }

    func applicationDidResignActive(_ notification: Notification) {
        if popover.isShown { popover.performClose(nil) }
    }

    func popoverDidClose(_ notification: Notification) {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }
        let phase = store.phase
        let value = store.preferences.icons[phase]
        let text = store.menuBarText

        if Icons.isEmoji(value) {
            button.image = nil
            button.title = text.isEmpty ? value : "\(value) \(text)"
        } else {
            button.image = Icons.menuBarImage(value, phase: phase, colored: store.preferences.colorIcons)
            button.title = text.isEmpty ? "" : " \(text)"
        }
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.appearsDisabled = store.isStale
        button.toolTip = "Claude usage: \(store.headline)"
        button.setAccessibilityLabel("Claude usage: \(store.headline)")
    }
}
