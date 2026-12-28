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
// check; until that's done it rings again a minute after every Stop (WakeLoop.swift).
//
// iOS can skip an app's Stop action, so one backup ring is also set 10 minutes ahead.
// Only one, and not sooner: when a second alarm goes off while the first still rings,
// iOS can silence both (Apple developer forums, thread 845563).
// Older iOS: falls back to notifications (they follow Silent mode).

enum PhoneAlarm {
    static let followUpDelay: TimeInterval = 60
    static let backupDelay: TimeInterval = 600
    private static let idsKey = "alarm.phoneIDs"
    private static let followUpKey = "alarm.followUpID"
    private static let backupKey = "alarm.backupID"
    private static var chain: Task<String, Never>?

    static var breathCheckOn: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.breathCheck) as? Bool ?? true
    }

    /// The alarm only ends with the check.
    static var checkApplies: Bool { breathCheckOn && UserDefaults.standard.bool(forKey: SettingsKey.phoneAlarmOn) }

    /// Minutes after midnight for each picked weekday; the Schedule's own times win.
    private static var times: [Int: Int] {
        let d = UserDefaults.standard
        let usual = d.object(forKey: SettingsKey.alarmMinutes) as? Int ?? 7 * 60
        let mask = d.integer(forKey: SettingsKey.alarmDays), schedule = WakeSchedule.minutes
        return Dictionary(uniqueKeysWithValues: (1...7).filter { mask & (1 << $0) != 0 }.map { ($0, schedule[$0] ?? usual) })
    }

    /// Alarm times from yesterday to a week ahead, in order.
    private static func occurrences(around now: Date) -> [Date] {
        let cal = Fmt.calendar, picked = times
        let once = picked.isEmpty ? BandAlarmSync.wakeBy(now: now) : nil
        return (-1...8).compactMap { offset -> Date? in
            guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now)),
                  let m = once ?? picked[cal.component(.weekday, from: day)] else { return nil }
            return cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: day)
        }
    }
    static func latest(before now: Date) -> Date? { occurrences(around: now).last { $0 <= now } }
    static func next(after now: Date) -> Date? { occurrences(around: now).first { $0 > now } }

    /// Schedules (or clears) the alarm from the saved settings. One at a time: overlapping
    /// calls could leave an alarm set that Wateen no longer knows to cancel.
    @MainActor
    @discardableResult
    static func sync() async -> String {
        let previous = chain
        let task = Task { () -> String in
            _ = await previous?.value
            return await schedule()
        }
        chain = task
        return await task.value
    }

    @MainActor
    private static func schedule() async -> String {
        let on = UserDefaults.standard.bool(forKey: SettingsKey.phoneAlarmOn)
        await cancelAll(keepWaking: on)
        guard on else { return "iPhone alarm off." }
        WakeLoop.armed()
        // One alarm per different time, each on its own days.
        var plan = Dictionary(grouping: times.keys.sorted()) { times[$0] ?? 0 }
        if plan.isEmpty { plan = [BandAlarmSync.wakeBy(): []] }

        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            let result = await AlarmKitBridge.schedule(plan)
            await armBackup(oneTime: true)
            return result
        }
        #endif
        return await NotificationAlarm.schedule(plan)
    }

    /// When Wateen opens: set the backup ring for the next alarm, and once after
    /// updating, set the alarm again (its time could differ from the Sleep planner's).
    @MainActor
    static func refresh() async {
        let d = UserDefaults.standard
        guard d.bool(forKey: SettingsKey.phoneAlarmOn), d.integer(forKey: SettingsKey.alarmDays) != 0 else { return }
        if d.bool(forKey: "alarm.syncedV2") {
            await armBackup()
        } else {
            d.set(true, forKey: "alarm.syncedV2")
            await sync()
        }
    }

    /// A one-time alarm gets its backup only when it's set, or it would ring the next day too.
    @MainActor
    private static func armBackup(oneTime: Bool = false) async {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            guard checkApplies, !WakeLoop.shared.waking, oneTime || !times.isEmpty, let next = next(after: .now) else { return }
            await AlarmKitBridge.scheduleBackup(at: next.addingTimeInterval(backupDelay))
        }
        #endif
    }

    @MainActor
    static func cancelAll(keepWaking: Bool = false) async {
        let keep = keepWaking && WakeLoop.shared.waking
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { AlarmKitBridge.cancelAll(keepFollowUps: keep) }
        #endif
        NotificationAlarm.cancelAll(keepFollowUps: keep)
    }

    /// Called when the alarm is stopped: open the check and ring again in a minute.
    @MainActor
    static func alarmStopped() async {
        guard breathCheckOn else { return }
        WakeLoop.shared.begin()
        await ringAgain()
    }

    /// Someone is doing the check: quiet the iPhone alarm, and give them another minute.
    @MainActor
    static func ringAgain() async {
        guard WakeLoop.shared.waking else { return }
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            AlarmKitBridge.stopRinging()
            await AlarmKitBridge.scheduleFollowUp()
            return
        }
        #endif
        await NotificationAlarm.scheduleFollowUps()
    }

    /// Every few seconds until the check is done, whenever Wateen is awake.
    @MainActor
    static func keepRinging() async {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { await AlarmKitBridge.keepRinging() }
        #endif
    }

    /// The check is done: nothing rings until the next alarm.
    @MainActor
    static func breathCheckCompleted() async {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            AlarmKitBridge.stopRinging()
            AlarmKitBridge.cancelFollowUp()
            AlarmKitBridge.cancelBackup()
        }
        #endif
        NotificationAlarm.cancelFollowUps()
        await armBackup()
    }

    // Stored ids
    static func saveIDs(_ ids: [UUID]) { UserDefaults.standard.set(ids.map(\.uuidString), forKey: idsKey) }
    static func savedIDs() -> [UUID] { (UserDefaults.standard.stringArray(forKey: idsKey) ?? []).compactMap(UUID.init) }
    static var followUpID: UUID? {
        get { UserDefaults.standard.string(forKey: followUpKey).flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: followUpKey) }
    }
    static var backupID: UUID? {
        get { UserDefaults.standard.string(forKey: backupKey).flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: backupKey) }
    }
    static var allIDs: [UUID] { savedIDs() + [followUpID, backupID].compactMap { $0 } }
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

    /// Minutes after midnight, and the weekdays that ring then (none: once).
    @MainActor
    static func schedule(_ plan: [Int: [Int]]) async -> String {
        guard await authorize() else { return tr("Allow Alarms for Wateen in Settings to use the iPhone alarm.") }
        let all: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        var ids: [UUID] = []
        for (minutes, weekdays) in plan {
            let time = Alarm.Schedule.Relative.Time(hour: minutes / 60, minute: minutes % 60)
            let recurrence: Alarm.Schedule.Relative.Recurrence = weekdays.isEmpty ? .never : .weekly(weekdays.map { all[$0 - 1] })
            do {
                ids.append(try await add(.relative(Alarm.Schedule.Relative(time: time, repeats: recurrence))))
                PhoneAlarm.saveIDs(ids)
            } catch {
                return tr("iOS didn't accept the alarm: %@", error.localizedDescription)
            }
        }
        return tr("iPhone alarm set. It rings even in Silent mode.")
    }

    private static func add(_ schedule: Alarm.Schedule) async throws -> UUID {
        let id = UUID()
        let config = AlarmManager.AlarmConfiguration<WakeMetadata>(schedule: schedule, attributes: attributes,
                                                                  stopIntent: WakeStopIntent())
        _ = try await AlarmManager.shared.schedule(id: id, configuration: config)
        return id
    }

    /// Rings a minute from now, with the backup behind it. The old one goes only once the new one is set.
    @MainActor
    static func scheduleFollowUp() async {
        guard await authorize() else { return }
        if let id = try? await add(.fixed(Date.now.addingTimeInterval(PhoneAlarm.followUpDelay))) {
            // The check may have been finished while iOS was setting it.
            guard WakeLoop.shared.waking else { try? AlarmManager.shared.cancel(id: id); return }
            cancelFollowUp()
            PhoneAlarm.followUpID = id
        }
        await scheduleBackup(at: Date.now.addingTimeInterval(PhoneAlarm.backupDelay), waking: true)
    }

    @MainActor
    static func scheduleBackup(at date: Date, waking: Bool = false) async {
        guard let id = try? await add(.fixed(date)) else { return }
        guard WakeLoop.shared.waking == waking, PhoneAlarm.checkApplies || waking else { try? AlarmManager.shared.cancel(id: id); return }
        cancelBackup()
        PhoneAlarm.backupID = id
    }

    private static func ringing() -> [UUID] {
        let mine = Set(PhoneAlarm.allIDs)
        return ((try? AlarmManager.shared.alarms) ?? []).filter { $0.state == .alerting && mine.contains($0.id) }.map(\.id)
    }
    static var isRinging: Bool { !ringing().isEmpty }

    /// `stop` keeps a repeating alarm's other days.
    static func stopRinging() { for id in ringing() { try? AlarmManager.shared.stop(id: id) } }

    @MainActor
    static func keepRinging() async {
        let now = ringing()
        // Two at once can leave both silent: keep the newest.
        if now.count > 1 {
            let keep = [PhoneAlarm.backupID, PhoneAlarm.followUpID].compactMap { $0 }.first(where: now.contains) ?? now[0]
            for id in now where id != keep { try? AlarmManager.shared.stop(id: id) }
        }
        // Stopped, but iOS skipped the Stop action: ring again anyway.
        guard now.isEmpty, let all = try? AlarmManager.shared.alarms else { return }
        if !all.contains(where: { $0.id == PhoneAlarm.followUpID }) { await scheduleFollowUp() }
    }

    static func cancelFollowUp() {
        if let id = PhoneAlarm.followUpID { try? AlarmManager.shared.cancel(id: id) }
        PhoneAlarm.followUpID = nil
    }

    static func cancelBackup() {
        if let id = PhoneAlarm.backupID { try? AlarmManager.shared.cancel(id: id) }
        PhoneAlarm.backupID = nil
    }

    static func cancelAll(keepFollowUps: Bool) {
        for id in PhoneAlarm.savedIDs() { try? AlarmManager.shared.cancel(id: id) }
        PhoneAlarm.saveIDs([])
        if !keepFollowUps { stopRinging(); cancelFollowUp(); cancelBackup() }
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
    private static let count = 30

    static func schedule(_ plan: [Int: [Int]]) async -> String {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else {
            return tr("Allow notifications for Wateen to use the iPhone alarm.")
        }
        let rings: [(minutes: Int, day: Int?)] = plan.flatMap { m, days in days.isEmpty ? [(m, nil)] : days.map { (m, $0) } }
        for (minutes, day) in rings {
            var comps = DateComponents(hour: minutes / 60, minute: minutes % 60)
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
        // Every minute, for half an hour.
        for i in 1...count {
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(i) * PhoneAlarm.followUpDelay, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + "follow.\(i)", content: content(), trigger: trigger))
        }
    }

    static func cancelFollowUps() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: (1...count).map { prefix + "follow.\($0)" })
    }

    static func cancelAll(keepFollowUps: Bool) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: (0...7).map { prefix + "main.\($0)" })
        if !keepFollowUps { cancelFollowUps() }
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

    /// Home should start recording an activity (the app icon's menu).
    @Published var startActivity = false
    /// A tab to show (the food widget).
    @Published var nutrition = false

    func open(_ route: HealthRoute) { request = (route, UUID()) }

    /// A widget was tapped: its page.
    func open(_ url: URL) {
        guard url.scheme == "wateen" else { return }
        switch url.host() {
        case "sleep": open(.sleep)
        case "recovery": open(.recovery)
        case "strain": open(.strain)
        case "age": open(.age)
        case "nutrition": nutrition = true
        default: break   // the Overview and the three rings open the app where it was
        }
    }
}
