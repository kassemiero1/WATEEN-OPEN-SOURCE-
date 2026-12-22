import Foundation
import UserNotifications

/// Free Apple ID sideloads stop opening after 7 days. Reads the expiry from
/// this install's embedded.mobileprovision and reminds a day before. The date
/// changes with every reinstall, so the reminder is rescheduled each launch.
enum SigningExpiry {
    private static let notificationID = "signing.expiry"

    /// nil on App Store/TestFlight-style installs (no embedded profile) or if unreadable.
    static let expiry: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        // The profile is a signed CMS blob with a plain XML plist inside.
        let text = String(decoding: data, as: UTF8.self)
        guard let start = text.range(of: "<?xml"), let end = text.range(of: "</plist>", range: start.upperBound..<text.endIndex),
              let plist = text[start.lowerBound..<end.upperBound].data(using: .utf8),
              let dict = try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any] else { return nil }
        return dict["ExpirationDate"] as? Date
    }()

    static func reschedule() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        guard let expiry, let fire = Fmt.calendar.date(byAdding: .hour, value: -24, to: expiry), fire > .now else { return }
        center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            guard ok else { return }
            let content = UNMutableNotificationContent()
            content.title = tr("Wateen stops opening tomorrow")
            content.body = tr("Reinstall it with iloader-health on your Mac before %@. Your data stays.", expiry.wDateTime)
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fire.timeIntervalSinceNow, repeats: false)
            center.add(UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger))
        }
    }
}
