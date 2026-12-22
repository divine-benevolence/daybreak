import AppKit
import UserNotifications

/// Shows the notification and plays the sound.
@MainActor
final class Pinger: NSObject, UNUserNotificationCenterDelegate {
    static let systemSounds = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero",
                               "Morse", "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"]

    private var playing: NSSound?

    /// Nil outside an app bundle (`swift run`), where macOS has no notifications to offer.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
    }

    func askPermission() {
        center?.delegate = self
        center?.requestAuthorization(options: [.alert]) { _, _ in }
    }

    func ping(title: String, body: String, sound: String) {
        play(sound)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        center?.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Played by the app, not by the notification, so that any audio file will do.
    func play(_ sound: String) {
        guard !sound.isEmpty else { return }
        playing?.stop()
        playing = sound.hasPrefix("/")
            ? NSSound(contentsOfFile: sound, byReference: true)
            : NSSound(named: NSSound.Name(sound))
        playing?.play()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list]) // also while the panel is open
    }
}
