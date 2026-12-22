import AppIntents
import Foundation
import SwiftUI
import UserNotifications
import WateenCore
#if canImport(AlarmKit)
import AlarmKit
#endif

// MARK: - iPhone wake alarm with a breathing check
//
// iOS 26+: a real system alarm through AlarmKit. It rings through Silent mode
// and Focus, like the Clock app. Pressing Stop opens Wateen on the breathing
// check; until that's done, Wateen sets a follow-up alarm 3 minutes later, so
// you can't switch it off half asleep.
// Older iOS: falls back to notifications (they follow Silent mode).

enum PhoneAlarm {
    static let followUpDelay: TimeInterval = 180
    private static let idsKey = "alarm.phoneIDs"
    private static let followUpKey = "alarm.followUpID"

    static var breathCheckOn: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.breathCheck) as? Bool ?? true
    }

    /// Schedules (or clears) the alarm from the saved settings.
    @MainActor
    static func sync() async -> String {
        let d = UserDefaults.standard
        await cancelAll()
        guard d.bool(forKey: SettingsKey.phoneAlarmOn) else { return "iPhone alarm off." }
        let minutes = d.object(forKey: SettingsKey.alarmMinutes) as? Int ?? 7 * 60
        let mask = d.integer(forKey: SettingsKey.alarmDays)
        let days = (1...7).filter { mask & (1 << $0) != 0 }

        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return await AlarmKitBridge.schedule(hour: minutes / 60, minute: minutes % 60, weekdays: days)
        }
        #endif
        return await NotificationAlarm.schedule(hour: minutes / 60, minute: minutes % 60, weekdays: days)
    }

    @MainActor
    static func cancelAll() async {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { AlarmKitBridge.cancelAll() }
        #endif
        NotificationAlarm.cancelAll()
    }

    /// Called when the alarm is stopped: open the breathing check and arm a follow-up.
    @MainActor
    static func alarmStopped() async {
        guard breathCheckOn else { return }
        UserDefaults.standard.set(true, forKey: SettingsKey.pendingBreathCheck)
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            await AlarmKitBridge.scheduleFollowUp(in: followUpDelay)
            return
        }
        #endif
        await NotificationAlarm.scheduleFollowUps()
    }

    /// Breathing check done: clear the follow-up. (The screen clears the
    /// pending flag itself when you leave the good-morning page.)
    @MainActor
    static func breathCheckCompleted() async {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { AlarmKitBridge.cancelFollowUp() }
        #endif
        NotificationAlarm.cancelFollowUps()
    }

    // Stored ids
    static func saveIDs(_ ids: [UUID]) { UserDefaults.standard.set(ids.map(\.uuidString), forKey: idsKey) }
    static func savedIDs() -> [UUID] { (UserDefaults.standard.stringArray(forKey: idsKey) ?? []).compactMap(UUID.init) }
    static var followUpID: UUID? {
        get { UserDefaults.standard.string(forKey: followUpKey).flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: followUpKey) }
    }
}

// MARK: AlarmKit (iOS 26+)

#if canImport(AlarmKit)
@available(iOS 26.0, *)
struct WakeMetadata: AlarmMetadata {}

@available(iOS 26.0, *)
enum AlarmKitBridge {
    static func authorize() async -> Bool {
        switch AlarmManager.shared.authorizationState {
        case .authorized: return true
        case .denied: return false
        default: return ((try? await AlarmManager.shared.requestAuthorization()) ?? .denied) == .authorized
        }
    }

    private static var attributes: AlarmAttributes<WakeMetadata> {
        let label = LocalizedStringResource(String.LocalizationValue(tr(PhoneAlarm.breathCheckOn ? "Breathe to stop" : "Stop")))
        let stop = AlarmButton(text: label,
                               textColor: .white, systemImageName: PhoneAlarm.breathCheckOn ? "wind" : "stop.fill")
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(String.LocalizationValue(tr("Good morning"))), stopButton: stop)
        return AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: WakeMetadata(),
                               tintColor: Color(red: 0.49, green: 0.49, blue: 1))
    }

    static func schedule(hour: Int, minute: Int, weekdays: [Int]) async -> String {
        guard await authorize() else { return tr("Allow Alarms for Wateen in Settings to use the iPhone alarm.") }
        let time = Alarm.Schedule.Relative.Time(hour: hour, minute: minute)
        let all: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        let recurrence: Alarm.Schedule.Relative.Recurrence = weekdays.isEmpty ? .never : .weekly(weekdays.map { all[$0 - 1] })
        let schedule = Alarm.Schedule.relative(Alarm.Schedule.Relative(time: time, repeats: recurrence))
        let id = UUID()
        do {
            let config = AlarmManager.AlarmConfiguration<WakeMetadata>(schedule: schedule, attributes: attributes,
                                                                      stopIntent: WakeStopIntent())
            _ = try await AlarmManager.shared.schedule(id: id, configuration: config)
            PhoneAlarm.saveIDs([id])
            return tr("iPhone alarm set. It rings even in Silent mode.")
        } catch {
            return tr("iOS didn't accept the alarm: %@", error.localizedDescription)
        }
    }

    static func scheduleFollowUp(in seconds: TimeInterval) async {
        guard await authorize() else { return }
        cancelFollowUp()
        let id = UUID()
        let config = AlarmManager.AlarmConfiguration<WakeMetadata>(schedule: .fixed(Date.now.addingTimeInterval(seconds)),
                                                                  attributes: attributes, stopIntent: WakeStopIntent())
        if (try? await AlarmManager.shared.schedule(id: id, configuration: config)) != nil {
            PhoneAlarm.followUpID = id
        }
    }

    static func cancelFollowUp() {
        if let id = PhoneAlarm.followUpID { try? AlarmManager.shared.cancel(id: id) }
        PhoneAlarm.followUpID = nil
    }

    static func cancelAll() {
        for id in PhoneAlarm.savedIDs() { try? AlarmManager.shared.cancel(id: id) }
        PhoneAlarm.saveIDs([])
        cancelFollowUp()
    }
}

/// Runs when the alarm's Stop button is pressed; opens Wateen.
@available(iOS 26.0, *)
struct WakeStopIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop Wateen alarm"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await PhoneAlarm.alarmStopped()
        return .result()
    }
}
#endif

// MARK: Notification fallback (iOS 17-25)

enum NotificationAlarm {
    static let prefix = "wateen.alarm."

    static func schedule(hour: Int, minute: Int, weekdays: [Int]) async -> String {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else {
            return tr("Allow notifications for Wateen to use the iPhone alarm.")
        }
        let days: [Int?] = weekdays.isEmpty ? [nil] : weekdays
        for day in days {
            var comps = DateComponents(hour: hour, minute: minute)
            comps.weekday = day
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: day != nil)
            try? await center.add(UNNotificationRequest(identifier: prefix + "main.\(day ?? 0)", content: content(), trigger: trigger))
        }
        return tr("iPhone alarm set as a notification. Older iOS can't ring through Silent mode.")
    }

    static func content() -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = tr("Good morning")
        c.body = tr(PhoneAlarm.breathCheckOn ? "Open Wateen and breathe to stop the alarm." : "Time to wake up.")
        c.sound = .default
        c.interruptionLevel = .active
        return c
    }

    static func scheduleFollowUps() async {
        let center = UNUserNotificationCenter.current()
        // Matches the "rings again every 3 minutes" promise, for half an hour.
        for i in 1...10 {
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(i) * PhoneAlarm.followUpDelay, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + "follow.\(i)", content: content(), trigger: trigger))
        }
    }

    static func cancelFollowUps() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: (1...10).map { prefix + "follow.\($0)" })
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:
            (0...7).map { prefix + "main.\($0)" } + (1...10).map { prefix + "follow.\($0)" })
    }
}

/// Handles notification taps. Everything runs on the main thread and returns at once; the screen to
/// open goes to `AppRouter`, which RootView watches.
@MainActor
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        completionHandler()
        Task { @MainActor in
            if id.hasPrefix(NotificationAlarm.prefix) {
                await PhoneAlarm.alarmStopped()
            } else if let route = Self.route(for: id) {
                AppRouter.shared.open(route)
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    /// The page each notification opens, by its identifier.
    nonisolated static func route(for id: String) -> HealthRoute? {
        switch id {
        case "recovery.ready": .recovery
        case "smart.nap": .sleep
        case "smart.strainReached", "smart.strainOver", "smart.activity": .strain
        case "smart.highStress", "wateen.stress.evening": .stress
        case "smart.lowBattery", "band.offWrist": .band
        case "wateen.winddown", "wateen.recording": .alarm
        default: nil
        }
    }
}

/// A page to open from outside the app's own buttons (a notification tap).
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    @Published private(set) var request: (route: HealthRoute, id: UUID)?

    func open(_ route: HealthRoute) { request = (route, UUID()) }
}
