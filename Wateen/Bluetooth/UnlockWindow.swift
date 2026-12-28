import Foundation
import UserNotifications

/// The Whoop membership month and the band's unlock window.
/// Firmware 50.43+ releases history only for about 45 days after the official
/// app writes its token; Wateen notes when the band was first and last seen
/// unlocked.
enum UnlockWindow {
    static let windowDays = 45.0
    static let membershipDays = 30

    private static let d = UserDefaults.standard

    static var firstUnlocked: Date? { d.object(forKey: "band.unlockStart") as? Date }
    static var lastUnlocked: Date? { d.object(forKey: "band.lastUnlocked") as? Date }

    static var membershipStart: Date? {
        get { d.object(forKey: "whoop.membershipStart") as? Date }
        set {
            d.set(newValue, forKey: "whoop.membershipStart")
            scheduleReminder()
        }
    }

    static var membershipEnd: Date? {
        membershipStart.flatMap { Fmt.calendar.date(byAdding: .day, value: membershipDays, to: $0) }
    }

    /// History came through in the last three days: silence means nothing new, not a lock.
    static func recentlyUnlocked(now: Date = .now) -> Bool {
        lastUnlocked.map { now.timeIntervalSince($0) < 3 * 86400 } ?? false
    }

    static func sawUnlocked(now: Date = .now) {
        // A new window starts if the last one is long gone.
        if firstUnlocked == nil || (lastUnlocked.map { now.timeIntervalSince($0) > 60 * 86400 } ?? true) {
            d.set(now, forKey: "band.unlockStart")
        }
        d.set(now, forKey: "band.lastUnlocked")
    }

    /// Estimated end of the unlock window, from the first unlocked day.
    static var windowEnd: Date? { firstUnlocked.map { $0.addingTimeInterval(windowDays * 86400) } }

    static func daysLeft(until end: Date?, now: Date = .now) -> Int? {
        guard let end else { return nil }
        return max(0, Fmt.calendar.dateComponents([.day], from: Fmt.calendar.startOfDay(for: now),
                                                       to: Fmt.calendar.startOfDay(for: end)).day ?? 0)
    }

    /// The membership reminders were removed; this only
    /// clears any that an older build scheduled.
    static func scheduleReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            "whoop.membership.last", "whoop.membership.eve",
            "whoop.membership.week1", "whoop.membership.week2", "whoop.membership.week3"])
    }
}
