import Foundation
import UserNotifications
import WateenCore

/// WHOOP-style phone notifications built from what the band measured, checked each
/// time the insights refresh. Each one is on by default, has its own switch on the
/// Notifications page, and fires at most once for the thing it's about (one nap, one
/// workout, one day, one discharge). Nothing here changes any score.
@MainActor
enum SmartNotices {
    enum Kind: String, CaseIterable {
        case nap, strainReached, strainOver, activity, highStress, lowBattery

        var key: String { "notify.smart." + rawValue }
        var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

        var title: String {
            switch self {
            case .nap: "Nap for the win"
            case .strainReached: "Strain target reached"
            case .strainOver: "Past your Strain target"
            case .activity: "Activity detected"
            case .highStress: "High stress"
            case .lowBattery: "Band battery low"
            }
        }

        /// The line under each switch on the Notifications page.
        var note: String {
            switch self {
            case .nap: "When the band finds a nap today and tonight's sleep need drops."
            case .strainReached: "Once a day, when today's Strain reaches your target."
            case .strainOver: "Once a day, when today's Strain goes past the top of your target."
            case .activity: "When the band finds a workout in your heart rate, soon after it ends."
            case .highStress: "Once a day, when your stress has just been 2.5 or higher while you were still (8 AM to 10 PM)."
            case .lowBattery: "When the band drops to 20% and isn't charging. Again only after it's charged."
            }
        }
    }

    private static let d = UserDefaults.standard

    static func check(_ i: BandInsights, now: Date = .now) {
        guard !DemoMode.isOn else { return }
        let cal = Fmt.calendar

        // Nap: one notification per nap, while it's still fresh.
        if Kind.nap.isOn, let nap = i.nap, now.timeIntervalSince(nap.end) < 3 * 3600,
           onceFor("nap", start: nap.start, end: nap.end) {
            send(.nap, tr("Your %@ nap today lowered tonight's sleep need. Open Sleep to see tonight's plan.",
                          Fmt.spokenDuration(minutes: nap.minutes)))
        }

        // Strain against today's target (off when the Strain target is switched off).
        if let s = i.strain?.strain, let t = StrainTarget.range(recovery: i.recovery?.score) {
            let day = cal.startOfDay(for: now).timeIntervalSince1970
            let range = Fmt.decimal(t.lowerBound, 0) + "–" + Fmt.decimal(t.upperBound, 0)
            if s > t.upperBound {
                if Kind.strainOver.isOn, once("strainOver", stamp: day) {
                    send(.strainOver, tr("Strain is %@, past today's target of %@. More now adds to what your body has to recover from tonight.",
                                         Fmt.decimal(s), range))
                }
            } else if s >= t.lowerBound, Kind.strainReached.isOn, once("strainReached", stamp: day) {
                send(.strainReached, tr("Strain is %@, inside today's target of %@.", Fmt.decimal(s), range))
            }
        }

        // A workout the band found, once each, soon after it ends.
        if Kind.activity.isOn, let w = i.workouts.last(where: { now.timeIntervalSince($0.end) < 90 * 60 }),
           onceFor("activity", start: w.start, end: w.end) {
            send(.activity, tr("%@ for %@, average heart rate %@ bpm, Strain %@. Open Wateen to see it.",
                               tr(w.guess), Fmt.spokenDuration(minutes: w.minutes), Fmt.decimal(w.avgHR, 0), Fmt.decimal(w.strain)))
        }

        // High stress right now, while still, in the daytime, once a day.
        let hour = cal.component(.hour, from: now)
        if Kind.highStress.isOn, (8..<22).contains(hour), let p = i.stress?.latest, let v = p.value, v >= 2.5, !p.active,
           now.timeIntervalSince(p.time) < 20 * 60,
           once("highStress", stamp: cal.startOfDay(for: now).timeIntervalSince1970) {
            send(.highStress, tr("Your stress is %@ of 3. A few minutes of slow breathing in Stress Monitor can bring it down.", Fmt.decimal(v)))
        }

        checkBattery()
    }

    /// Low band battery: once per discharge, re-armed when it charges or goes above 40%.
    static func checkBattery() {
        guard Kind.lowBattery.isOn, !DemoMode.isOn, let b = BandHub.ble.battery else { return }
        let armedKey = "notify.smart.lowBattery.sent"
        if BandHub.ble.charging || b > 40 { d.set(false, forKey: armedKey); return }
        guard b <= 20, !d.bool(forKey: armedKey) else { return }
        d.set(true, forKey: armedKey)
        send(.lowBattery, tr("%lld%% left. Charge it before bed so tonight is recorded.", Int(b.rounded())), sound: true)
    }

    /// True once per stretch of time: a nap or workout whose edges move as more data
    /// arrives is still the same one, so it counts as new only when it starts after the
    /// last one notified ended.
    static func onceFor(_ name: String, start: Date, end: Date, defaults: UserDefaults = .standard) -> Bool {
        let k = "notify.smart.lastEnd." + name
        // Older installs kept only the start time of the last one; count it as its end.
        let last = max(defaults.double(forKey: k), defaults.double(forKey: "notify.smart.last." + name))
        let r = NotifyOnce.stretch(start: start.timeIntervalSince1970, end: end.timeIntervalSince1970, lastEnd: last)
        defaults.set(r.lastEnd, forKey: k)
        return r.send
    }

    /// True the first time `stamp` is seen for `name`.
    private static func once(_ name: String, stamp: Double) -> Bool {
        let k = "notify.smart.last." + name
        guard d.double(forKey: k) != stamp else { return false }
        d.set(stamp, forKey: k)
        return true
    }

    private static func send(_ kind: Kind, _ body: String, sound: Bool = false) {
        let c = UNMutableNotificationContent()
        c.title = tr(kind.title)
        c.body = body
        c.sound = sound ? .default : nil
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "smart." + kind.rawValue, content: c, trigger: nil))
    }
}
