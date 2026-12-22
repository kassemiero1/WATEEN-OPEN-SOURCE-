import Foundation
import UserNotifications
import WidgetKit
import WateenCore

/// The latest scores in one small record, for Siri and Shortcuts, and the
/// optional morning "recovery ready" notification (once per night).
enum MorningSummary {
    struct Record: Codable {
        var date: Date
        var recovery: Int?
        var level: String?
        var asleepMinutes: Double?
        var hrv: Double?
        var restingHR: Double?
        var strain: Double?
        var notScored: Bool
    }

    static let key = "insights.summary"
    static let notifyKey = "notify.recoveryReady"
    private static let lastNotifiedKey = "notify.recoveryReady.last"

    static var latest: Record? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    static func update(night: SleepNight?, recovery: RecoveryScore?, strain: StrainScore?) {
        // Demo numbers never reach Siri, widgets or notifications.
        guard !DemoMode.isOn else { return }
        let r = Record(date: .now, recovery: recovery?.score, level: recovery?.level.rawValue,
                       asleepMinutes: night?.asleepMinutes, hrv: night?.rmssd, restingHR: night?.restingHR,
                       strain: strain?.strain, notScored: night?.lowQuality ?? false)
        if let night, let recovery { notifyIfNew(night: night, recovery: recovery) }
        // Insights refresh every few seconds while the band streams. Write the record and
        // reload the widget only when a number changed, not on every refresh.
        if let old = latest, old.recovery == r.recovery, old.level == r.level, old.asleepMinutes == r.asleepMinutes,
           old.hrv == r.hrv, old.restingHR == r.restingHR, old.strain == r.strain, old.notScored == r.notScored,
           Fmt.calendar.isDate(old.date, inSameDayAs: r.date) { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(r), forKey: key)
        BodySnapshot(date: r.date, recovery: r.recovery, asleepMinutes: r.asleepMinutes, strain: r.strain,
                     hrv: r.hrv, restingHR: r.restingHR, notScored: r.notScored).save()
        WidgetCenter.shared.reloadTimelines(ofKind: "WateenBody")
    }

    /// One notification per day, only for a night Wateen measured this morning.
    /// The night's end moves by a few seconds with every refresh while the band streams,
    /// so the guard is the day the night ended, never its exact end time.
    static func notifyIfNew(night: SleepNight, recovery: RecoveryScore, now: Date = .now) {
        guard UserDefaults.standard.bool(forKey: notifyKey), !night.isImported,
              Fmt.calendar.isDate(night.outOfBed, inSameDayAs: now), now.timeIntervalSince(night.outOfBed) < 6 * 3600 else { return }
        let stamp = Fmt.calendar.startOfDay(for: night.outOfBed).timeIntervalSince1970
        guard NotifyOnce.daily(day: stamp, last: UserDefaults.standard.double(forKey: lastNotifiedKey)) else { return }
        UserDefaults.standard.set(stamp, forKey: lastNotifiedKey)
        let c = UNMutableNotificationContent()
        c.title = tr("Recovery ready")
        c.body = HiddenMetrics.recoverySleep ? tr("Open Wateen to see how you slept and recovered.")
            : sentence(score: recovery.score, level: recovery.level, asleep: night.asleepMinutes)
        c.sound = nil
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "recovery.ready", content: c, trigger: nil))
    }

    static func sentence(score: Int, level: RecoveryScore.Level, asleep: Double) -> String {
        let advice: String
        switch level {
        case .high: advice = tr("ready to push")
        case .medium: advice = tr("train with care")
        case .low: advice = tr("take it easy")
        }
        return tr("Recovery %lld%%, %@. You slept %@.", score, advice, Fmt.spokenDuration(minutes: asleep))
    }
}
