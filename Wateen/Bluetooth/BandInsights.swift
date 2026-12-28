import Foundation
import SwiftUI
import UIKit
import WateenCore

/// Turns stored band records into last night's sleep, recovery and today's
/// strain. All of it is an estimate from open methods (see WateenCore/Analytics).
@MainActor
final class BandInsights: ObservableObject {
    static let shared = BandInsights()

    @Published private(set) var night: SleepNight?
    @Published private(set) var recovery: RecoveryScore?
    @Published private(set) var strain: StrainScore?
    @Published private(set) var baseline = Baseline(history: [])
    @Published private(set) var recentNights: [SleepNight] = []
    @Published private(set) var steps: Int?
    /// Calories burned today from the band's heart rate (estimate).
    @Published private(set) var burn: EnergyBurn?
    /// Tonight's sleep need (today's strain, last night, today's nap).
    @Published private(set) var sleepNeedHours: Double?
    /// Last night's need, which last night's sleep % is scored against (as Whoop does).
    @Published private(set) var lastNightNeed: NightNeed?
    /// The naps of the days up to last night, for its sleep consistency.
    @Published private(set) var nightNaps: [Nap] = []
    @Published private(set) var updated: Date?
    /// Worked out since the app was opened; until then the numbers are the last saved ones.
    @Published private(set) var settled = false
    /// Last 30 nights (measured and imported), oldest first.
    @Published private(set) var monthNights: [SleepNight] = []
    /// Recovery per night where a baseline existed, oldest first.
    @Published private(set) var recoveryHistory: [(day: Date, score: Int)] = []
    /// Last 7 days of strain and recovery (Whoop's numbers for imported days).
    @Published private(set) var week: [DaySummary] = []
    /// Recovery is compared with nights from the same half of the cycle.
    @Published private(set) var cycleMatched = false
    /// Workouts found in today's heart rate.
    @Published private(set) var workouts: [DetectedWorkout] = []
    /// Breaths per minute last night (from heart rate's breathing rhythm).
    @Published private(set) var respiratoryRate: Double?
    /// Heart-rate zones in use (Karvonen with the user's max, or manual).
    @Published private(set) var zones: HeartZones?
    /// Today's stress (0-3) every minute; nil until the baseline is ready.
    @Published private(set) var stress: StressDay?
    /// Today's longest nap, once it is over (see NapDetector.finished).
    @Published private(set) var nap: Nap?
    /// The day in progress, WHOOP's way: from falling asleep to falling asleep again,
    /// labelled with the day you woke.
    @Published private(set) var day: TrackingDay.Span?

    /// The current day's label (falls back to the calendar before the first refresh).
    var dayLabel: Date { day?.label ?? Fmt.calendar.startOfDay(for: .now) }

    /// Nights still needed before recovery has a baseline.
    /// 0 only once the baseline is ready (3 nights with HRV and 3 with resting HR).
    var calibrationNightsLeft: Int {
        baseline.isReady ? 0 : max(1, 3 - min(baseline.hrvNights, baseline.rhrNights))
    }
    var hasData: Bool { night != nil || strain != nil }

    /// Tonight's sleep so far, while it's still going (for the smart alarm modes).
    func tonightSoFar(now: Date = .now) -> SleepNight? {
        let cal = Fmt.calendar
        let midnight = cal.startOfDay(for: now)
        let start = cal.component(.hour, from: now) < 12 ? midnight.addingTimeInterval(-6 * 3600) : midnight.addingTimeInterval(18 * 3600)
        guard now > start else { return nil }
        let epochs = Epoch.build(from: BandStore.shared.records(from: start, to: now))
        guard let n = BakeoffStore.choice.night(from: epochs), n.inBed >= start,
              now.timeIntervalSince(n.outOfBed) < 20 * 60 else { return nil }
        return n
    }

    /// Stress for the last few minutes, folded into `stress` so the dial and the Home tile
    /// read live, as Whoop's do. Cheap (15 minutes of records): Home and the Stress page
    /// call it every minute. Uses the last full refresh's baseline.
    func updateLiveStress(now: Date = .now) {
        // Only for the screen: in the background it is left to the next full refresh.
        guard UIApplication.shared.applicationState == .active,
              !liveStressRunning, !running, let ln = baseline.lnRMSSD?.mean else { return }
        let rest = baseline.effortRestingHR ?? night?.effortRestHR ?? 60
        // Rescore the last 10 minutes; each minute looks 5 minutes back.
        let step = StressMonitor.step
        let aligned = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / step).rounded(.down) * step - 10 * step)
        let lookBack = aligned.addingTimeInterval(-StressMonitor.window + step)
        // Like a full refresh, the waking day's stress starts when you woke.
        let since = max(lookBack, night?.outOfBed ?? lookBack)
        liveStressRunning = true
        Task.detached(priority: .utility) {
            let epochs = Epoch.build(from: BandStore.shared.records(from: since, to: now)).filter { $0.start >= since }
            let fresh = StressMonitor.day(epochs, restingHR: rest, baselineLnRMSSD: ln).points
                .filter { $0.value != nil && $0.time >= aligned }
            await MainActor.run {
                self.liveStressRunning = false
                guard !fresh.isEmpty, !self.running else { return }
                let kept = (self.stress?.points ?? []).filter { p in !fresh.contains { $0.time == p.time } }
                let next = StressDay(points: (kept + fresh).sorted { $0.time < $1.time })
                // Every page that shows a number redraws when this is set: only for a new reading.
                if next != self.stress { self.stress = next }
            }
        }
    }
    private var liveStressRunning = false

    private var running = false
    /// A refresh asked for while one was running (e.g. a sync finishing); run it after.
    private var again = false

    private init() {
        // The numbers tuned to the person's Whoop export, before anything is scored.
        WhoopTuningStore.activate()
        if let last = LastInsights.load() { show(last) }
        // New band data arrives in bursts (a history sync, or the Whoop app's frames in
        // benchmark mode can be hundreds a minute): fold them into one refresh at most
        // every few seconds instead of one per frame.
        BandHub.ble.onNewData = { [weak self] in Task { @MainActor in self?.refreshSoon() } }
    }

    /// Opens on the last numbers, until the first refresh is done.
    private func show(_ l: LastInsights) {
        night = l.night; recovery = l.recovery; strain = l.strain; baseline = l.baseline
        let nights = BandStore.shared.nights()
        recentNights = Array(nights.suffix(7)); monthNights = nights.filter { $0.outOfBed > l.saved.addingTimeInterval(-30 * 86400) }; steps = l.steps; burn = l.burn; zones = l.zones
        stress = l.stress; nap = l.nap; sleepNeedHours = l.need; lastNightNeed = l.lastNightNeed; nightNaps = l.nightNaps ?? []
        cycleMatched = l.cycleMatched; workouts = l.workouts; respiratoryRate = l.resp
        recoveryHistory = l.recoveries.map { (day: $0.day, score: $0.score) }
        week = l.week; day = l.span; updated = l.saved
    }

    /// When the last refresh started, and a refresh waiting to run.
    private var lastStart = Date.distantPast
    private var queued: Task<Void, Never>?
    /// The shortest gap between two refreshes asked for by new band data.
    static let minGap: TimeInterval = 5
    /// The same in benchmark mode, where the Whoop app's frames never stop: a full refresh every
    /// 5 seconds kept the phone busy and redrew every page each time, so the whole app lagged. Pull to refresh still updates at once.
    static let streamingGap: TimeInterval = 30
    /// The same while Wateen is in the background.
    /// Nobody sees the numbers then; coming back to the app refreshes at once.
    static let backgroundGap: TimeInterval = 10 * 60

    /// Refresh after new band data: at most one every `minGap` seconds (`backgroundGap`
    /// in the background).
    func refreshSoon() {
        let active = UIApplication.shared.applicationState == .active
        if queued != nil {
            // Back in the app: a refresh waiting out the background gap comes sooner.
            guard queuedInBackground, active else { return }
            queued?.cancel()
            queued = nil
        }
        let gap = !active ? Self.backgroundGap : BandHub.ble.benchmark ? Self.streamingGap : Self.minGap
        let wait = max(0, gap - Date.now.timeIntervalSince(lastStart))
        queuedInBackground = !active
        queued = Task { @MainActor [weak self] in
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
            guard !Task.isCancelled else { return }
            self?.queued = nil
            self?.refresh()
        }
    }
    private var queuedInBackground = false

    /// Refresh and wait for it (Home's pull to refresh). Gives up after 15 seconds.
    func refreshNow() async {
        let before = updated
        refresh()
        for _ in 0..<150 where updated == before {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    func refresh(now: Date = .now) {
        guard !running else { again = true; return }
        running = true
        lastStart = .now
        let age = SettingsKey.age
        let female = (UserDefaults.standard.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue
        let baseNeed = UserDefaults.standard.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8
        let cycleOn = female && UserDefaults.standard.bool(forKey: SettingsKey.featureCycle)
        let starts = CycleStore.decode(UserDefaults.standard.string(forKey: SettingsKey.cycleStarts) ?? "")
        let cycle: CycleModel? = cycleOn && !starts.isEmpty ? CycleModel(periodStarts: starts, typicalLength: CycleStore.typicalLength) : nil
        let body = (weight: UserDefaults.standard.object(forKey: SettingsKey.weightKg) as? Double ?? 75,
                    height: UserDefaults.standard.object(forKey: SettingsKey.heightCm) as? Double ?? 175)
        // You are waiting for the first one.
        let first = !settled && UIApplication.shared.applicationState != .background
        Task.detached(priority: first ? .userInitiated : .utility) {
            let result = Self.compute(now: now, age: age, female: female, baseNeed: baseNeed, cycle: cycle,
                                      weightKg: body.weight, heightCm: body.height)
            await MainActor.run {
                // Set only what changed: each set redraws every screen that watches the insights.
                func put<T: Equatable>(_ kp: ReferenceWritableKeyPath<BandInsights, T>, _ v: T) {
                    if self[keyPath: kp] != v { self[keyPath: kp] = v }
                }
                put(\.night, result.night)
                put(\.recovery, result.recovery)
                put(\.strain, result.strain)
                put(\.baseline, result.baseline)
                put(\.recentNights, result.nights)
                put(\.steps, result.steps)
                put(\.burn, result.burn)
                put(\.zones, result.zones)
                put(\.stress, result.stress)
                put(\.nap, result.nap)
                StressSummary.scheduleIfNeeded(result.stress)
                put(\.sleepNeedHours, result.need)
                put(\.lastNightNeed, result.lastNightNeed)
                put(\.nightNaps, result.nightNaps)
                if SleepPlanner.note(result.tonight, now: now, slept: result.month.map(\.outOfBed).max()) { SleepPlanner.syncReminder() }
                self.updated = now
                put(\.monthNights, result.month)
                put(\.cycleMatched, result.cycleMatched)
                put(\.workouts, result.workouts)
                // Shown on Whoop's scale; saved as the band read it (RespStore.all shifts it).
                put(\.respiratoryRate, result.resp.map(RespStore.shown))
                if let r = result.resp, let n = result.night { RespStore.save(r, on: n.outOfBed) }
                if !self.recoveryHistory.elementsEqual(result.recoveries, by: { $0.day == $1.day && $0.score == $1.score }) {
                    self.recoveryHistory = result.recoveries
                }
                put(\.week, result.week)
                put(\.day, result.span)
                self.running = false
                if !self.settled { self.settled = true }
                MorningSummary.update(night: result.night, recovery: result.recovery, strain: result.strain)
                WidgetSync.body()
                SmartNotices.check(self)
                if self.again { self.again = false; self.refresh() }
            }
            result.last(now).save()
            NightNeed.keepNaps()
        }
    }

    private struct Result: Sendable {
        var night: SleepNight?
        var recovery: RecoveryScore?
        var strain: StrainScore?
        var baseline: Baseline
        var nights: [SleepNight]
        var steps: Int?
        var burn: EnergyBurn?
        var zones: HeartZones
        var stress: StressDay?
        var nap: Nap?
        var need: Double?
        var tonight: TonightNeed.Parts?
        var lastNightNeed: NightNeed?
        var nightNaps: [Nap]
        var cycleMatched: Bool
        var workouts: [DetectedWorkout]
        var month: [SleepNight]
        var recoveries: [(day: Date, score: Int)]
        var week: [DaySummary]
        var resp: Double?
        var span: TrackingDay.Span

        func last(_ now: Date) -> LastInsights {
            LastInsights(saved: now, span: span, night: night, recovery: recovery, strain: strain, baseline: baseline,
                         steps: steps, burn: burn, zones: zones, stress: stress, nap: nap,
                         need: need, lastNightNeed: lastNightNeed, nightNaps: nightNaps, cycleMatched: cycleMatched, workouts: workouts,
                         resp: resp.map(RespStore.shown), recoveries: recoveries.map { .init(day: $0.day, score: $0.score) }, week: week)
        }
    }

    nonisolated private static func compute(now: Date, age: Int, female: Bool, baseNeed baseNeedSetting: Double, cycle: CycleModel?,
                                            weightKg: Double, heightCm: Double) -> Result {
        let store = BandStore.shared
        // Saved nights get the median resting HR once (see BandStore.migrateRestingHR).
        store.migrateRestingHR()
        // ... and breathing rate once, so recovery has a breathing baseline (see BandStore.migrateBreathing).
        store.migrateBreathing()
        // ... and once more the steadier way, on Whoop's scale (see BandStore.migrateBreathingSteady).
        store.migrateBreathingSteady()
        // Tuned to the person's Whoop export after each import; saved days worked out again (see WhoopTuningStore).
        WhoopTuningStore.update(age: age, female: female)
        // Tuning can set the baseline sleep need: read it again.
        let baseNeed = UserDefaults.standard.object(forKey: SettingsKey.sleepNeed) as? Double ?? baseNeedSetting
        let cal = Fmt.calendar
        let midnight = cal.startOfDay(for: now)
        // Last night: from 18:00 yesterday until now.
        let windowStart = midnight.addingTimeInterval(-6 * 3600)
        // The day runs from falling asleep to falling asleep (WHOOP), so it can start
        // before the window when you stay up past midnight: read from whichever is earlier.
        let guess = TrackingDay.current(now: now, nights: store.nights(), calendar: cal)
        let records = store.records(from: min(windowStart, guess.start), to: now)
        let allEpochs = Epoch.build(from: records)
        let epochs = allEpochs.filter { $0.start >= windowStart }

        var history = store.nights()
        var resp: Double?
        var detected: SleepNight?
        let choice = BakeoffStore.choice
        // The longest sleep in the window, then any long sleep after it: the morning after
        // an evening sleep, the window holds both, and the
        // night's own sleep was missed when the evening one was longer.
        var rest = epochs
        for _ in 0..<3 {
            guard var n = choice.night(from: rest) else { break }
            rest = rest.filter { $0.start >= n.outOfBed.addingTimeInterval(30 * 60) }
            guard n.outOfBed > midnight.addingTimeInterval(-3 * 3600) else { continue }
            // Began before 6 PM: after midnight the window cut it there. Read up to 6 more hours back for the whole sleep.
            var nightEpochs = epochs
            var whole = false
            if n.inBed <= windowStart.addingTimeInterval(60) {
                let early = Epoch.build(from: store.records(from: windowStart.addingTimeInterval(-6 * 3600),
                                                            to: n.outOfBed.addingTimeInterval(30 * 60)))
                if let full = choice.night(from: early), full.inBed < n.inBed, full.outOfBed > n.inBed,
                   full.outOfBed >= n.outOfBed.addingTimeInterval(-30 * 60) {
                    n = full; nightEpochs = early; whole = true
                }
            }
            // Still cut off by the window's start: keep the whole one saved.
            let clipped = !whole && n.inBed <= windowStart.addingTimeInterval(60)
                && history.contains { $0.inBed < windowStart && $0.outOfBed > n.inBed }
            if !clipped { store.upsert(n) }
            if detected.map({ n.outOfBed > $0.outOfBed }) ?? true {
                detected = clipped ? nil : n
                resp = clipped ? nil : choice.respiratoryRate(night: n, epochs: nightEpochs)
            }
        }
        history = store.nights()
        let span = TrackingDay.current(now: now, nights: history, calendar: cal)
        // Last night is the sleep that started this day (none when the day fell back to the calendar).
        let night: SleepNight? = TrackingDay.night(on: span.label, nights: history, calendar: cal)
            .flatMap { $0.outOfBed <= now && $0.fellAsleep <= span.start.addingTimeInterval(60) ? $0 : nil }
        // Breathing rate is only known for the night just measured.
        if detected?.outOfBed != night?.outOfBed { resp = nil }
        let past = history.filter { n in night.map { !cal.isDate(n.outOfBed, inSameDayAs: $0.outOfBed) } ?? true }
        var baseline = Baseline(history: past)
        var cycleMatched = false
        if let cycle, let n = night {
            let aware = Baseline.cycleAware(history: past, cycle: cycle, tonight: n.inBed)
            baseline = aware.baseline; cycleMatched = aware.matched
        }
        // Past days' strain feeds the chained sleep debt (each night's full need).
        let strainOfDay = store.strainOfDay(calendar: cal)
        // Last night's own need (Whoop's way): last night's sleep % and recovery are scored against it.
        let lastNightNeed = night.map { NightNeed.of($0, nights: history, base: baseNeed, store: store, calendar: cal) }
        let nightNaps = night.map { NightNeed.recentNaps(before: $0, nights: history, store: store) } ?? []
        let recovery = night.flatMap { n -> RecoveryScore? in
            let nightNeed = lastNightNeed?.total ?? baseNeed
            return choice.recovery(base: RecoveryScore(night: n, baseline: baseline, sleepNeedHours: nightNeed,
                                                       previous: Array(past.suffix(8)), naps: nightNaps),
                                   night: n, history: past, needHours: nightNeed)
        }

        // Strain, steps, calories and workouts count from falling asleep (WHOOP's day).
        let dayEpochs = allEpochs.filter { $0.start >= span.start }
        let awakeEpochs = dayEpochs.filter { $0.start >= (night?.outOfBed ?? span.start) }
        let resting = night?.effortRestHR ?? baseline.effortRestingHR ?? 60
        // Strain counts from the usual resting HR, as WHOOP's (see StrainScore.loadPerMinute).
        let usual = baseline.effortRestingHR ?? resting
        // Highest heart rate held for 2 minutes (4 epochs), so one bad beat can't raise max HR.
        let bpms = epochs.map(\.bpm)
        if bpms.count >= 4, let top = (0...(bpms.count - 4)).compactMap({ i -> Double? in
            let w = bpms[i..<(i + 4)].compactMap { $0 }
            return w.count == 4 ? w.min() : nil
        }).max() { ZoneSettings.noteHighest(top) }
        // Zones use the usual resting HR (steadier than one night's).
        let zones = ZoneSettings.zones(restingHR: (baseline.effortRestingHR ?? resting).rounded(), age: age)
        let strain: StrainScore? = dayEpochs.compactMap(\.bpm).count >= 20
            ? choice.strain(base: StrainScore(epochs: dayEpochs, restingHR: usual, age: age, female: female, zones: zones),
                            epochs: dayEpochs, restingHR: resting, age: age, female: female) : nil
        let hasSteps = dayEpochs.contains { $0.steps > 0 } || records.contains { $0.steps != nil && $0.time >= span.start }
        let stepCount = dayEpochs.reduce(0) { $0 + $1.steps }
        // Calories over the day so far: resting share plus heart-rate active burn.
        let burnModel = BurnProfile.model(restingHR: usual, maxHR: zones.maxHR)
        let burn: EnergyBurn? = dayEpochs.compactMap(\.bpm).count >= 20
            ? EnergyBurn(epochs: dayEpochs, elapsed: now.timeIntervalSince(span.start), model: burnModel) : nil
        let napsToday = night.map { n in NapDetector.finished(allEpochs.filter { $0.start >= n.outOfBed.addingTimeInterval(1800) }) } ?? []
        // Shown: the longest of today's naps.
        let napFound = napsToday.max { $0.minutes < $1.minutes }
        // Stress is for waking hours.
        let stress: StressDay? = baseline.lnRMSSD.map { b in
            StressMonitor.day(awakeEpochs, restingHR: baseline.effortRestingHR ?? resting, baselineLnRMSSD: b.mean)
        }
        // Long sleeps close to a longer one count as naps (see MainSleep); one since the last
        // night comes off tonight's need with today's naps.
        let split = MainSleep.split(history)
        let lastMain = split.mains.last
        let nappedSince = split.naps.filter { s in lastMain.map { s.inBed >= $0.outOfBed } ?? false }
        let napsForNeed: [Nap] = nappedSince.isEmpty ? napsToday : lastMain.map {
            NightNeed.naps(from: $0.outOfBed.addingTimeInterval(1800), to: nappedSince.last!.outOfBed, sleeps: nappedSince, store: store)
        }.map { $0 + napsToday } ?? napsToday
        let rawNeed = history.isEmpty ? nil : SleepNeed.hours(base: baseNeed, strain: strain?.strain, recentNights: split.mains,
                                                              strainOfDay: strainOfDay,
                                                              naps: NightNeed.chainNaps(split.mains, sleeps: split.naps, store: store))
        // Naps today lower tonight's need by their length (see NightNeed.lessNap).
        let need = rawNeed.map { NightNeed.lessNap($0, base: baseNeed, napMinutes: napsForNeed.map(\.asleepMinutes).reduce(0, +)) }
        // The same in its parts, for the planner: only while the band's last sleep is recent.
        var tonight: TonightNeed.Parts?
        if let rawNeed, let need, lastMain != nil, let slept = history.map(\.outOfBed).max(), now.timeIntervalSince(slept) <= TonightNeed.fresh {
            let p = SleepNeed.parts(base: baseNeed, strain: strain?.strain, recentNights: split.mains, strainOfDay: strainOfDay,
                                    naps: NightNeed.chainNaps(split.mains, sleeps: split.naps, store: store))
            tonight = TonightNeed.Parts(base: baseNeed, strain: p.strain, debt: p.debt, nap: max(0, rawNeed - need), total: need)
        }

        let workouts = WorkoutDetector.detect(awakeEpochs, restingHR: resting, age: age, female: female, zones: zones, usualHR: usual)
        // Kept for each activity's "vs. 30 day average".
        if let first = awakeEpochs.first?.start, let last = awakeEpochs.last?.start {
            ActivityLog.note(ActivityLog.entries(workouts, epochs: awakeEpochs, zones: zones, model: burnModel), covering: first...last)
        }
        if strain != nil || recovery != nil {
            store.upsert(day: DaySummary(day: span.label, strain: strain?.strain, recovery: recovery?.score,
                                         steps: hasSteps ? stepCount : nil, kcal: burn?.totalKcal))
        }
        let month = history.filter { $0.outOfBed > now.addingTimeInterval(-30 * 86400) }
        // Each night against its own need, as Today's recovery is. Only the last 30 days are drawn.
        let shown = now.addingTimeInterval(-31 * 86400)
        let recoveries = RecoveryHistory.scores(nights: history, naps: { $0.outOfBed > shown ? NightNeed.recentNaps(before: $0, nights: history, store: store) : [] }) { n in
            n.outOfBed > shown && !n.isImported
                ? NightNeed.of(n, nights: history, base: baseNeed, store: store, calendar: cal).total : baseNeed
        }
            .filter { $0.night.outOfBed > now.addingTimeInterval(-30 * 86400) }
            .map { (day: cal.startOfDay(for: $0.night.outOfBed), score: $0.score.score) }

        // Week: measured days first, then Whoop's numbers for imported days.
        var byDay: [Date: DaySummary] = [:]
        if let imported = store.savedImport() {
            for d in imported.days {
                let day = cal.startOfDay(for: d.wakeOnset ?? d.cycleStart.addingTimeInterval(86400))
                byDay[day] = DaySummary(day: day, strain: d.strain, recovery: d.recovery.map { Int($0.rounded()) }, source: "whoop")
            }
        }
        for d in store.days() { byDay[cal.startOfDay(for: d.day)] = d }
        let week: [DaySummary] = (0..<7).reversed().map { i in
            let day = cal.date(byAdding: .day, value: -i, to: span.label)!
            return byDay[day] ?? DaySummary(day: day, strain: nil, recovery: nil)
        }

        return Result(night: night, recovery: recovery, strain: strain, baseline: baseline,
                      nights: Array(history.suffix(7)), steps: hasSteps ? stepCount : nil, burn: burn, zones: zones, stress: stress, nap: napFound, need: need, tonight: tonight, lastNightNeed: lastNightNeed,
                      nightNaps: nightNaps,
                      cycleMatched: cycleMatched,
                      workouts: workouts,
                      month: month, recoveries: recoveries, week: week, resp: resp, span: span)
    }
}

extension Double {
    /// Hours as "7h 12m" / "7 س 12 د".
    var hoursMinutes: String { Fmt.duration(hours: self) }
}


/// Breathing rate per night (Wateen only computes it for the night it scores).
enum RespStore {
    private static var key: String { DemoMode.isOn ? "vitals.resp.demo" : "vitals.resp" }

    /// Each night's breathing rate as shown, on Whoop's scale (see `shown`).
    static func all() -> [Date: Double] {
        let raw = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        let offset = self.offset
        var out: [Date: Double] = [:]
        for (k, v) in raw { if let t = Double(k) { out[Date(timeIntervalSince1970: t)] = v + offset } }
        return out
    }

    /// The band's breathing rate on Whoop's scale (see WhoopTuning.breathingOffset). Nothing
    /// is added when the version in use is already calibrated to Whoop in the Lab.
    static func shown(_ band: Double) -> Double { band + offset }

    static var offset: Double {
        BakeoffStore.choice.ids[.respiratoryRate]?.hasSuffix(Calibration.suffix) == true ? 0 : WhoopTuning.current.breathingOffset
    }

    /// Every saved number replaced by `f(day, number as saved)` (BandStore.migrateBreathingSteady).
    static func rework(_ f: (Date, Double) -> Double) {
        let raw = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        var out: [String: Double] = [:]
        for (k, v) in raw {
            guard let t = Double(k) else { continue }
            out[k] = (f(Date(timeIntervalSince1970: t), v) * 10).rounded() / 10
        }
        UserDefaults.standard.set(out, forKey: key)
    }

    static func save(_ value: Double, on day: Date) {
        var raw = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        raw[String(Int(Fmt.calendar.startOfDay(for: day).timeIntervalSince1970))] = (value * 10).rounded() / 10
        if raw.count > 200 { for k in raw.keys.sorted().prefix(raw.count - 200) { raw[k] = nil } }
        UserDefaults.standard.set(raw, forKey: key)
    }
}
