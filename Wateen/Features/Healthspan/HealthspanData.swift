import Foundation
import SwiftUI
import WateenCore

// MARK: - Wateen Age data
//
// Builds one HealthspanDay per calendar day from everything Wateen has, best
// source first: the band (nights, daily steps, heart-rate zones worked out
// from stored heart rate), then a Whoop export, then an Apple Health export.
// Zone minutes for finished days are cached in the band folder, so the
// heavy pass over stored heart rate runs once per day.

enum HealthspanKey {
    static let leanMassPct = "profile.leanMassPct"
    static let vo2Refs = "vo2.references"
}

enum HealthspanSettings {
    static var refs: [VO2Reference] {
        get { SafeDefaults.list(of: VO2Reference.self, forKey: HealthspanKey.vo2Refs) }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: HealthspanKey.vo2Refs) }
    }

    static var profile: HealthspanProfile {
        let d = UserDefaults.standard
        let female = (d.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue
        let w = d.double(forKey: SettingsKey.weightKg), h = d.double(forKey: SettingsKey.heightCm), lean = d.double(forKey: HealthspanKey.leanMassPct)
        return HealthspanProfile(age: SettingsKey.age, sex: female ? .female : .male,
                                 heightCm: h > 0 ? h : (female ? 162 : 175), weightKg: w > 0 ? w : (female ? 62 : 75),
                                 leanMassPct: lean > 0 ? lean : nil)
    }
}

/// VO₂ max estimates, one per day (the latest of the day wins), for the Trend view.
enum VO2History {
    private static let key = "vo2.history"
    private static let keepDays = 400

    private static var dayFormat: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"
        return f
    }

    static func record(_ value: Double, on day: Date = .now) {
        guard value.isFinite, value > 0 else { return }
        var all = (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
        let f = dayFormat
        all[f.string(from: day)] = (value * 10).rounded() / 10
        if all.count > keepDays {
            for k in all.keys.sorted().prefix(all.count - keepDays) { all[k] = nil }
        }
        UserDefaults.standard.set(all, forKey: key)
    }

    /// Every kept day, oldest first, at the start of that day in the app's calendar.
    static func all() -> [(day: Date, value: Double)] {
        let all = (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
        let f = dayFormat
        return all.compactMap { k, v in f.date(from: k).map { (day: Fmt.calendar.startOfDay(for: $0), value: v) } }
        .sorted { $0.day < $1.day }
    }
}

/// Words that mark a workout as strength training (Whoop activity names and Wateen's own).
private let strengthWords = ["weightlifting", "powerlifting", "strength", "functional fitness", "crossfit", "calisthenics",
                             "resistance", "gym", "rowing machine", "olympic", "kettlebell", "bodybuilding",
                             "رفع", "قوة", "حديد", "مقاومة", "جيم"]

func isStrength(_ name: String) -> Bool {
    let n = name.lowercased()
    return strengthWords.contains { n.contains($0) }
}

/// Wateen Age as it stood at the end of one week.
struct AgeWeek: Identifiable, Sendable {
    let end: Date
    let age: WateenAgeResult
    /// The last 30 days' averages at that point.
    let recent: HealthspanAverages
    var id: Date { end }
}

@MainActor
final class HealthspanModel: ObservableObject {
    static let shared = HealthspanModel()

    @Published private(set) var age: WateenAgeResult?
    @Published private(set) var vo2: VO2Estimate?
    @Published private(set) var averages: HealthspanAverages?
    @Published private(set) var days: [HealthspanDay] = []
    /// This week and the ones before it, newest first: the same sum as `age`, worked out as
    /// it stood on the last day of each week. Nothing extra is stored.
    @Published private(set) var weeks: [AgeWeek] = []
    @Published private(set) var loading = false
    private var lastRun: Date?

    var profile: HealthspanProfile { HealthspanSettings.profile }

    /// Days of data so far (for "unlocks in N days").
    var dataDays: Int { averages?.days ?? 0 }

    /// This week and up to eight before it, stopping where there wasn't enough data yet.
    nonisolated private static func weeks(_ d: [HealthspanDay], now r: (age: WateenAgeResult?, vo2: VO2Estimate?), profile p: HealthspanProfile, refs: [VO2Reference]) -> [AgeWeek] {
        var weeks: [AgeWeek] = []
        for back in 0..<9 {
            let end = Fmt.calendar.date(byAdding: .day, value: -7 * back, to: .now) ?? .now
            let then = back == 0 ? r : WateenAge.compute(days: d, profile: p, asOf: end, refs: refs.filter { $0.date <= end }, calendar: Fmt.calendar)
            guard let age = then.age else { break }
            weeks.append(AgeWeek(end: end, age: age, recent: WateenAge.averages(d, asOf: end, window: 30, profile: p, vo2: then.vo2, calendar: Fmt.calendar)))
        }
        return weeks
    }

    #if DEBUG
    /// Six months of made-up days, slowly getting worse, for the screenshot check.
    func showSample() {
        let today = Fmt.calendar.startOfDay(for: .now)
        let d = (0..<180).map { back -> HealthspanDay in
            let worse = 1 - Double(back) / 180, turn = sin(Double(back) * 1.7)
            return HealthspanDay(day: Fmt.calendar.date(byAdding: .day, value: -back, to: today)!, sleepHours: 7.4 - 1.5 * worse + 0.5 * turn, whoopConsistency: 78 - 18 * worse,
                                 restingHR: 56 + 6 * worse, steps: 9000 - 4500 * worse + 900 * turn, zoneLowMin: 22 - 14 * worse, zoneHighMin: 3 - 2 * worse, strengthMin: 2)
        }
        let p = profile, r = WateenAge.compute(days: d, profile: p, asOf: .now, refs: [], calendar: Fmt.calendar)
        days = d; age = r.age; vo2 = r.vo2
        averages = WateenAge.averages(d, asOf: .now, window: 180, profile: p, vo2: r.vo2, calendar: Fmt.calendar)
        weeks = Self.weeks(d, now: r, profile: p, refs: [])
        lastRun = .now
    }
    #endif

    func refresh(force: Bool = false) async {
        if !force, let l = lastRun, Date.now.timeIntervalSince(l) < 600 { return }
        loading = true
        let p = profile, refs = HealthspanSettings.refs
        let out = await Task.detached(priority: .utility) { () -> ([HealthspanDay], WateenAgeResult?, VO2Estimate?, HealthspanAverages, [AgeWeek]) in
            let d = HealthspanBuilder.build(profile: p)
            let r = WateenAge.compute(days: d, profile: p, asOf: .now, refs: refs, calendar: Fmt.calendar)
            let a = WateenAge.averages(d, asOf: .now, window: 180, profile: p, vo2: r.vo2, calendar: Fmt.calendar)
            return (d, r.age, r.vo2, a, Self.weeks(d, now: r, profile: p, refs: refs))
        }.value
        days = out.0; age = out.1; vo2 = out.2; averages = out.3; weeks = out.4
        // Keep today's estimate so VO₂ max has a trend (demo numbers aren't kept).
        if let v = out.2?.value, !DemoMode.isOn { VO2History.record(v) }
        loading = false; lastRun = .now
    }
}

enum HealthspanBuilder {
    private struct ZoneDay: Codable { var low: Double; var high: Double; var maxHR: Double? }

    private static var cacheURL: URL { BandStore.shared.folder.appendingPathComponent("healthspan-zones.json") }

    static func build(profile p: HealthspanProfile, now: Date = .now) -> [HealthspanDay] {
        let cal = Fmt.calendar
        let store = BandStore.shared
        let start = cal.date(byAdding: .day, value: -181, to: cal.startOfDay(for: now))!
        var map: [Date: HealthspanDay] = [:]
        func add(_ d: HealthspanDay) {
            let k = cal.startOfDay(for: d.day)
            var row = d; row.day = k
            map[k] = map[k].map { $0.merged(with: row) } ?? row
        }

        // 1. Band: nights, daily steps, zones from stored heart rate.
        let saved = store.nights().sorted { $0.outOfBed < $1.outOfBed }
        let nights = saved.filter { $0.outOfBed >= start }
        for n in nights {
            let earlier = Array(saved.filter { $0.outOfBed <= n.inBed }.suffix(8))
            add(HealthspanDay(day: n.outOfBed, sleepHours: n.asleepMinutes / 60, sleepOnset: n.fellAsleep, wake: n.outOfBed,
                              consistency: SleepConsistency.percent(of: n, previous: earlier, naps: NightNeed.recentNaps(before: n, nights: saved, store: store)),
                              restingHR: n.restingHR))
        }
        for d in store.days() where d.day >= start {
            add(HealthspanDay(day: d.day, steps: d.steps.map(Double.init)))
        }
        // Zone minutes keep the deep-sleep floor the zones were built on (SleepNight.effortHR).
        let rhrByDay = Dictionary(nights.compactMap { n in n.effortRestHR.map { (cal.startOfDay(for: n.outOfBed), $0) } }, uniquingKeysWith: { a, _ in a })
        for (day, z) in zoneDays(from: start, now: now, rhr: rhrByDay, age: p.age) {
            add(HealthspanDay(day: day, zoneLowMin: z.low, zoneHighMin: z.high, maxHR: z.maxHR))
        }

        // Strength: Wateen's own logged activities.
        let manual = ActivityStore.manual
        var strengthByDay: [Date: Double] = [:]
        for m in manual where isStrength(m.name) { strengthByDay[cal.startOfDay(for: m.start), default: 0] += m.minutes }

        // 2. Whoop export.
        if let w = store.savedImport() {
            var zones: [Date: (Double, Double, Double?)] = [:]
            for wo in w.workouts {
                let k = cal.startOfDay(for: wo.start)
                let z = wo.zoneMinutes ?? []
                let low = z.prefix(3).reduce(0, +), high = z.dropFirst(3).reduce(0, +)
                let prev = zones[k] ?? (0, 0, nil)
                zones[k] = (prev.0 + low, prev.1 + high, [prev.2, wo.maxHR].compactMap { $0 }.max())
                if isStrength(wo.name) { strengthByDay[k, default: 0] += wo.durationMin ?? 0 }
            }
            for d in w.days where d.cycleStart >= start {
                let k = cal.startOfDay(for: d.wakeOnset ?? d.cycleStart)
                let z = zones[cal.startOfDay(for: d.cycleStart)] ?? (0, 0, nil)
                add(HealthspanDay(day: k, sleepHours: d.asleepMin.map { $0 / 60 }, sleepOnset: d.sleepOnset, wake: d.wakeOnset,
                                  whoopConsistency: d.sleepConsistency, restingHR: d.restingHR,
                                  zoneLowMin: z.0, zoneHighMin: z.1, maxHR: [d.maxHR, z.2].compactMap { $0 }.max()))
            }
        }

        // 3. Apple Health export.
        if let a = store.savedAppleImport() {
            for d in a.days where d.day >= start { add(HealthspanDay(day: d.day, restingHR: d.restingHR, steps: d.steps)) }
        }

        // Strength minutes count as 0 on recorded days once the user has logged any workout at all.
        let logsWorkouts = !manual.isEmpty || !(store.savedImport()?.workouts.isEmpty ?? true)
        if logsWorkouts {
            for k in map.keys { map[k]?.strengthMin = strengthByDay[k] ?? 0 }
        }
        return map.values.sorted { $0.day < $1.day }
    }

    /// Minutes in zones 1-3 and 4-5 per finished day, from stored band heart rate (cached).
    private static func zoneDays(from start: Date, now: Date, rhr: [Date: Double], age: Int) -> [Date: ZoneDay] {
        let cal = Fmt.calendar
        var cache = (try? Data(contentsOf: cacheURL)).flatMap { try? JSONDecoder().decode([String: ZoneDay].self, from: $0) } ?? [:]
        let key = { (d: Date) in String(Int(d.timeIntervalSince1970)) }
        let today = cal.startOfDay(for: now)
        var out: [Date: ZoneDay] = [:]
        var day = start, changed = false
        let fallbackRHR = rhr.values.sorted().dropFirst(rhr.count / 2).first ?? 60
        while day <= today {
            let next = cal.date(byAdding: .day, value: 1, to: day)!
            if let c = cache[key(day)], day < today {
                out[day] = c
            } else {
                let recs = BandStore.shared.records(from: day, to: next).filter { $0.bpm != nil }.sorted { $0.time < $1.time }
                if recs.count >= 600 {
                    let zones = ZoneSettings.zones(restingHR: rhr[day] ?? fallbackRHR, age: age)
                    var low = 0.0, high = 0.0
                    for (a, b) in zip(recs, recs.dropFirst()) {
                        let dt = min(10, b.time.timeIntervalSince(a.time))
                        guard dt > 0, let z = zones.zone(for: Double(a.bpm!)) else { continue }
                        if z <= 2 { low += dt } else { high += dt }
                    }
                    // Highest heart rate held for 5 samples (one-off spikes ignored).
                    let bpms = recs.map { Double($0.bpm!) }
                    let top = bpms.count >= 5 ? (0...(bpms.count - 5)).map { bpms[$0..<$0 + 5].min()! }.max() : nil
                    let z = ZoneDay(low: low / 60, high: high / 60, maxHR: top)
                    out[day] = z
                    if day < today { cache[key(day)] = z; changed = true }
                }
            }
            day = next
        }
        if changed, let data = try? JSONEncoder().encode(cache) { try? data.write(to: cacheURL, options: .atomic) }
        return out
    }
}
