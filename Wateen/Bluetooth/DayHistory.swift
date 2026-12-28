import Foundation
import WateenCore

/// One earlier day, rebuilt from what was stored on the phone: the band's own
/// per-second records for that day, the night it measured, the day's saved
/// summary, and WHOOP's numbers for imported days. Nothing is filled in: a number
/// with no stored data stays empty.
struct PastDay: Sendable {
    let span: TrackingDay.Span
    /// The sleep that started the day.
    let night: SleepNight?
    let sleepScore: SleepScore?
    /// The need of the night that started the day, with its parts.
    let need: NightNeed?
    var sleepNeed: Double? { need?.total }
    let recovery: RecoveryScore?
    /// Recovery shown that day (the saved summary), or WHOOP's for imported days.
    let recoveryValue: Int?
    /// Strain worked out again from the day's records (sleep to sleep).
    let strain: StrainScore?
    /// Strain to show: from the records, else the saved summary, else WHOOP's.
    let strainValue: Double?
    let workouts: [DetectedWorkout]
    let whoopWorkouts: [WhoopWorkout]
    let nap: Nap?
    let steps: Int?
    let kcal: Double?
    let respiratoryRate: Double?
    let zones: HeartZones
    /// True when some numbers come from a WHOOP export rather than the band.
    let fromWhoop: Bool
    /// True when the band recorded heart rate that day.
    let measured: Bool

    var label: Date { span.label }
    var sleepPercent: Int? { sleepScore?.score.map { min(100, max(0, $0)) } }

    /// The day in plain lines, for the AI (Daily Outlook, Coach on an earlier day).
    var facts: String {
        let p = self
        var lines = ["Day: \(p.label.formatted(date: .complete, time: .omitted))"]
        if let r = p.recoveryValue { lines.append("Recovery: \(r)%") }
        if let s = p.sleepPercent { lines.append("Sleep performance: \(s)%") }
        if let n = p.night { lines.append("Slept \(Int(n.asleepMinutes)) minutes, \(n.inBed.formatted(date: .omitted, time: .shortened)) to \(n.outOfBed.formatted(date: .omitted, time: .shortened))") }
        if let s = p.strainValue { lines.append("Day strain: \(String(format: "%.1f", s)) of 21") }
        for w in p.workouts {
            lines.append("Activity \(w.start.formatted(date: .omitted, time: .shortened))-\(w.end.formatted(date: .omitted, time: .shortened)): strain \(String(format: "%.1f", w.strain)), avg HR \(Int(w.avgHR))")
        }
        if let k = p.kcal { lines.append("Calories burned: \(Int(k))") }
        if let st = p.steps { lines.append("Steps: \(st)") }
        return lines.joined(separator: "\n")
    }
}

enum DayHistory {
    private static var cache: [Date: (stamp: String, day: PastDay)] = [:]
    private static let lock = NSLock()

    /// The day labelled `label` (any day up to today). Call off the main thread:
    /// it reads and decodes up to two days of band records.
    static func load(label: Date, now: Date = .now) -> PastDay? {
        let store = BandStore.shared
        let cal = Fmt.calendar
        let nights = store.nights().sorted { $0.outOfBed < $1.outOfBed }
        guard let span = TrackingDay.span(label: label, nights: nights, calendar: cal, now: now) else { return nil }
        let end = span.until(now)
        let stamp = store.recordsStamp(from: span.start, to: end) + "|\(nights.count)|\(nights.last?.outOfBed.timeIntervalSince1970 ?? 0)|\(span.end == nil ? now.timeIntervalSince1970 : 0)|" + WhoopTuning.current.fingerprint
        lock.lock()
        if let hit = cache[span.label], hit.stamp == stamp { lock.unlock(); return hit.day }
        lock.unlock()

        let d = UserDefaults.standard
        let age = SettingsKey.age
        let female = (d.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue
        let baseNeed = d.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8
        let choice = BakeoffStore.choice

        let night = TrackingDay.night(on: span.label, nights: nights, calendar: cal)
        let before = nights.filter { n in n.outOfBed < (night?.outOfBed ?? span.start) }
        let baseline = Baseline(history: before)
        let saved = store.days().first { cal.isDate($0.day, inSameDayAs: span.label) }
        let whoopDay = store.savedImport()?.days.first { w in
            cal.isDate(w.wakeOnset ?? w.cycleStart.addingTimeInterval(86400), inSameDayAs: span.label)
        }
        let whoopWorkouts = (store.savedImport()?.workouts ?? []).filter { $0.start >= span.start && $0.start < end }

        // Sleep: scored as Today scores an earlier night, against the four days before it.
        var need: NightNeed?
        var sleepScore: SleepScore?
        var naps: [Nap] = []
        if let n = night {
            let nn = NightNeed.of(n, nights: nights, base: baseNeed, store: store, calendar: cal)
            need = nn
            naps = NightNeed.recentNaps(before: n, nights: nights, store: store)
            sleepScore = SleepScore(night: n, previous: Array(before.suffix(8)), needHours: nn.total, naps: naps)
        }
        let recovery = night.flatMap { n -> RecoveryScore? in
            // Sleep performance against that night's own need, as Whoop scores recovery.
            let nightNeed = need?.total ?? baseNeed
            return choice.recovery(base: RecoveryScore(night: n, baseline: baseline, sleepNeedHours: nightNeed,
                                                       previous: Array(before.suffix(8)), naps: naps),
                                   night: n, history: before, needHours: nightNeed)
        }

        // The band's records for the whole day, sleep to sleep.
        let epochs = Epoch.build(from: store.records(from: span.start, to: end))
        let beats = epochs.compactMap(\.bpm).count
        let resting = night?.effortRestHR ?? baseline.effortRestingHR ?? 60
        // Strain counts from the usual resting HR, as WHOOP's (see StrainScore.loadPerMinute).
        let usual = baseline.effortRestingHR ?? resting
        let zones = ZoneSettings.zones(restingHR: (baseline.effortRestingHR ?? resting).rounded(), age: age)
        let strain: StrainScore? = beats >= 20
            ? choice.strain(base: StrainScore(epochs: epochs, restingHR: usual, age: age, female: female, zones: zones),
                            epochs: epochs, restingHR: resting, age: age, female: female) : nil
        let awake = epochs.filter { $0.start >= (night?.outOfBed ?? span.start) }
        let workouts = beats >= 20 ? WorkoutDetector.detect(awake, restingHR: resting, age: age, female: female, zones: zones, usualHR: usual) : []
        let burnModel = BurnProfile.model(restingHR: usual, maxHR: zones.maxHR)
        if beats >= 20, let first = awake.first?.start, let last = awake.last?.start {
            ActivityLog.note(ActivityLog.entries(workouts, epochs: awake, zones: zones, model: burnModel), covering: first...last)
        }
        let nap = night.flatMap { n -> Nap? in
            let since = epochs.filter { $0.start >= n.outOfBed.addingTimeInterval(1800) }
            return (span.end == nil ? NapDetector.finished(since) : NapDetector.all(since)).max { $0.minutes < $1.minutes }
        }
        let hasSteps = epochs.contains { $0.steps > 0 }
        let burn: EnergyBurn? = beats >= 20
            ? EnergyBurn(epochs: epochs, elapsed: end.timeIntervalSince(span.start), model: burnModel) : nil
        let resp = RespStore.all().first { cal.isDate($0.key, inSameDayAs: span.label) }?.value ?? whoopDay?.respiratoryRate

        let measuredRecovery = saved?.source == nil ? saved?.recovery : nil
        let day = PastDay(
            span: span, night: night, sleepScore: sleepScore, need: need, recovery: recovery,
            recoveryValue: measuredRecovery ?? recovery?.score ?? saved?.recovery ?? whoopDay?.recovery.map { Int($0.rounded()) },
            strain: strain,
            strainValue: strain?.strain ?? saved?.strain ?? whoopDay?.strain,
            workouts: workouts, whoopWorkouts: whoopWorkouts, nap: nap,
            steps: hasSteps ? epochs.reduce(0) { $0 + $1.steps } : saved?.steps,
            kcal: burn?.totalKcal ?? saved?.kcal ?? whoopDay?.kcal,
            respiratoryRate: resp, zones: zones,
            fromWhoop: beats < 20 && whoopDay != nil,
            measured: beats >= 20)
        lock.lock(); cache[span.label] = (stamp, day); lock.unlock()
        return day
    }

    /// The first day with anything stored: band records, a night, a day summary or a WHOOP import.
    static func firstDay() -> Date? {
        let store = BandStore.shared
        let cal = Fmt.calendar
        var firsts: [Date] = []
        if let r = store.firstRecordDay() { firsts.append(r) }
        if let n = store.nights().map(\.outOfBed).min() { firsts.append(n) }
        if let d = store.days().map(\.day).min() { firsts.append(d) }
        if let w = store.savedImport()?.days.map({ $0.wakeOnset ?? $0.cycleStart.addingTimeInterval(86400) }).min() { firsts.append(w) }
        return firsts.min().map { cal.startOfDay(for: $0) }
    }

    /// Heart rate in 1-minute steps over a stretch (for activity and day charts).
    static func heartRate(from: Date, to: Date) -> [HRPoint] {
        let epochs = Epoch.build(from: BandStore.shared.records(from: from, to: to)).filter { $0.bpm != nil }
        let groups = Dictionary(grouping: epochs) { Date(timeIntervalSince1970: ($0.start.timeIntervalSince1970 / 60).rounded(.down) * 60) }
        return groups.keys.sorted().compactMap { t in Stats.mean(groups[t]!.compactMap(\.bpm)).map { HRPoint(time: t, bpm: $0) } }
    }
}
