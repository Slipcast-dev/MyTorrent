import Foundation
import UserNotifications

final class NotificationManager {
    static let shared = NotificationManager()
    private init() {}

    func requestPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func notifyCompleted(torrentName: String, lang: AppLanguage) {
        let l = L10n(lang: lang)
        send(title: l.notifCompletedTitle, body: torrentName)
    }

    func notifyError(torrentName: String, error: String, lang: AppLanguage) {
        let l = L10n(lang: lang)
        send(title: l.notifErrorTitle, body: "\(torrentName): \(error)")
    }

    private func send(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}
