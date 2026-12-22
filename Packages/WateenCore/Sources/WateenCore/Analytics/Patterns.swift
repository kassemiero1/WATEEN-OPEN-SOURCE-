import Foundation

// MARK: - Lab patterns (lagged comparisons)
//
// For each candidate (e.g. "late meal" -> "deep sleep"), nights are split into
// exposed and control. The difference of means is tested with a permutation
// test (shuffle the labels 2,000 times with a fixed seed; p = share of
// shuffles at least as extreme). Shown only with 4+ nights on each side, and
// always as "likely related, not proven".

public struct PatternPoint: Hashable, Sendable {
    public let day: Date
    public let value: Double
    public let exposed: Bool
    public init(day: Date, value: Double, exposed: Bool) { self.day = day; self.value = value; self.exposed = exposed }
}

public struct PatternResult: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let outcome: String
    public let unit: String
    public let points: [PatternPoint]
    public let meanExposed: Double
    public let meanControl: Double
    public let pValue: Double
    /// Share of exposed nights on the expected side of the control median.
    public let hitRate: Double
    /// True when a higher outcome is better (HRV, deep sleep).
    public let higherIsBetter: Bool

    public var delta: Double { meanExposed - meanControl }
    public var exposedCount: Int { points.filter(\.exposed).count }
    public var controlCount: Int { points.filter { !$0.exposed }.count }
    /// 0-5 dots: p < 0.01, 0.05, 0.10, 0.20, 0.35.
    public var strength: Int {
        let cuts: [Double] = [0.01, 0.05, 0.10, 0.20, 0.35]
        return 5 - (cuts.firstIndex { pValue < $0 } ?? 5)
    }
}

public enum PatternEngine {
    public static let minimumEach = 4

    /// Seeded generator so results don't flicker between refreshes.
    struct SplitMix: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// Two-sided permutation test on the difference of means.
    public static func permutationP(_ a: [Double], _ b: [Double], rounds: Int = 2000, seed: UInt64 = 42) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 1 }
        let observed = abs(mean(a) - mean(b))
        var pool = a + b
        var rng = SplitMix(state: seed)
        var extreme = 0
        for _ in 0..<rounds {
            pool.shuffle(using: &rng)
            let d = abs(mean(Array(pool[..<a.count])) - mean(Array(pool[a.count...])))
            if d >= observed - 1e-12 { extreme += 1 }
        }
        return Double(extreme + 1) / Double(rounds + 1)
    }

    static func mean(_ x: [Double]) -> Double { x.reduce(0, +) / Double(max(x.count, 1)) }

    public static func evaluate(id: String, title: String, outcome: String, unit: String, higherIsBetter: Bool,
                                points: [PatternPoint]) -> PatternResult? {
        let e = points.filter(\.exposed).map(\.value), c = points.filter { !$0.exposed }.map(\.value)
        guard e.count >= minimumEach, c.count >= minimumEach, let median = Stats.percentile(c, 50) else { return nil }
        let me = mean(e), mc = mean(c)
        let worse = higherIsBetter ? (me < mc) : (me > mc)
        // Hit: exposed night falls on the same side as the average effect.
        let hits = e.filter { worse == (higherIsBetter ? $0 < median : $0 > median) }.count
        return PatternResult(id: id, title: title, outcome: outcome, unit: unit, points: points.sorted { $0.day < $1.day },
                             meanExposed: me, meanControl: mc, pValue: permutationP(e, c),
                             hitRate: Double(hits) / Double(e.count), higherIsBetter: higherIsBetter)
    }

    // MARK: Built-in candidates

    public struct Event: Sendable {
        public enum Kind: Sendable { case meal, caffeine }
        public let kind: Kind
        public let time: Date
        public init(kind: Kind, time: Date) { self.kind = kind; self.time = time }
    }

    /// All built-in comparisons that have enough data.
    public static func run(nights: [SleepNight], events: [Event], days: [DaySummary], calendar: Calendar = .current) -> [PatternResult] {
        var out: [PatternResult] = []
        let nights = nights.filter { !$0.lowQuality }   // the app doesn't score these nights either
        let measured = nights.filter { !$0.isImported }

        // Late meal (within 3 h of bed) -> deep sleep minutes.
        let latePoints: [PatternPoint] = nights.compactMap { n in
            guard let deep = n.minutes[.deep] else { return nil }
            let late = events.contains { $0.kind == .meal && $0.time <= n.inBed && n.inBed.timeIntervalSince($0.time) <= 3 * 3600 }
            let anyMealThatDay = events.contains { $0.kind == .meal && calendar.isDate($0.time, inSameDayAs: n.inBed.addingTimeInterval(-6 * 3600)) }
            return anyMealThatDay ? PatternPoint(day: n.outOfBed, value: deep, exposed: late) : nil
        }
        if let r = evaluate(id: "late-meal-deep", title: "Late meal", outcome: "deep sleep", unit: "min", higherIsBetter: true, points: latePoints) { out.append(r) }

        // Caffeine after 14:00 -> minutes to fall asleep (measured nights only).
        let cafPoints: [PatternPoint] = measured.compactMap { n in
            let day = calendar.startOfDay(for: n.inBed.addingTimeInterval(-6 * 3600))
            let afternoon = calendar.date(bySettingHour: 14, minute: 0, second: 0, of: day)!
            let any = events.contains { $0.kind == .caffeine && calendar.isDate($0.time, inSameDayAs: day) }
            guard any else { return nil }
            let late = events.contains { $0.kind == .caffeine && $0.time >= afternoon && $0.time < n.inBed }
            return PatternPoint(day: n.outOfBed, value: n.latencyMinutes, exposed: late)
        }
        if let r = evaluate(id: "caffeine-pm-latency", title: "Caffeine after 2 PM", outcome: "time to fall asleep", unit: "min", higherIsBetter: false, points: cafPoints) { out.append(r) }

        // Training day (strain 10+) -> next night's HRV.
        let strainByDay = Dictionary(days.compactMap { d in d.strain.map { (calendar.startOfDay(for: d.day), $0) } }, uniquingKeysWith: { a, _ in a })
        let trainPoints: [PatternPoint] = nights.compactMap { n in
            guard let hrv = n.rmssd else { return nil }
            let day = calendar.startOfDay(for: n.inBed.addingTimeInterval(-6 * 3600))
            guard let s = strainByDay[day] else { return nil }
            return PatternPoint(day: n.outOfBed, value: hrv, exposed: s >= 10)
        }
        if let r = evaluate(id: "training-hrv", title: "Hard training day", outcome: "next night's HRV", unit: "ms", higherIsBetter: true, points: trainPoints) { out.append(r) }

        return out.sorted { $0.pValue < $1.pValue }
    }

    /// Journal habits -> that night's HRV. `answers[day][habit]` is the day's
    /// yes/no; days without an answer for a habit are left out of that habit.
    public static func journal(nights: [SleepNight], habits: [(id: String, title: String)],
                               answers: [Date: [String: Bool]], calendar: Calendar = .current) -> [PatternResult] {
        let usable = nights.filter { !$0.lowQuality }
        var out: [PatternResult] = []
        for h in habits {
            let points: [PatternPoint] = usable.compactMap { n in
                guard let hrv = n.rmssd else { return nil }
                let day = calendar.startOfDay(for: n.inBed.addingTimeInterval(-6 * 3600))
                guard let yes = answers[day]?[h.id] else { return nil }
                return PatternPoint(day: n.outOfBed, value: hrv, exposed: yes)
            }
            if let r = evaluate(id: "journal-" + h.id, title: h.title, outcome: "that night's HRV", unit: "ms",
                                higherIsBetter: true, points: points) { out.append(r) }
        }
        return out.sorted { $0.pValue < $1.pValue }
    }
}

// MARK: - N-of-1 experiments

public struct Experiment: Codable, Hashable, Sendable, Identifiable {
    public enum Metric: String, Codable, CaseIterable, Sendable {
        case hrv, restingHR, sleep, deep
        public var title: String {
            switch self { case .hrv: "HRV"; case .restingHR: "Resting HR"; case .sleep: "Time asleep"; case .deep: "Deep sleep" }
        }
        public var unit: String { self == .hrv ? "ms" : self == .restingHR ? "bpm" : "min" }
        public var higherIsBetter: Bool { self != .restingHR }
        public func value(_ n: SleepNight) -> Double? {
            switch self {
            case .hrv: n.rmssd
            case .restingHR: n.restingHR
            case .sleep: n.asleepMinutes
            case .deep: n.minutes[.deep]
            }
        }
    }

    public var id: UUID
    public var name: String
    public var metric: Metric
    public var start: Date
    public var days: Int

    public init(id: UUID = UUID(), name: String, metric: Metric, start: Date, days: Int = 14) {
        self.id = id; self.name = name; self.metric = metric; self.start = start; self.days = days
    }

    public var end: Date { start.addingTimeInterval(Double(days) * 86400) }

    /// Before = the same number of days before the start; during = since the start.
    public func result(nights: [SleepNight]) -> PatternResult? {
        let cal = Calendar(identifier: .gregorian)
        let start = cal.startOfDay(for: start)
        let end = start.addingTimeInterval(Double(days) * 86400)
        let points: [PatternPoint] = nights.filter { !$0.lowQuality }.compactMap { n in
            guard let v = metric.value(n) else { return nil }
            // Bucket by the evening the night began, so the night before the
            // start day counts as "before", not "during".
            let t = cal.startOfDay(for: n.inBed.addingTimeInterval(-6 * 3600))
            if t >= start && t < end { return PatternPoint(day: n.outOfBed, value: v, exposed: true) }
            if t < start && t >= start.addingTimeInterval(-Double(days) * 86400) { return PatternPoint(day: n.outOfBed, value: v, exposed: false) }
            return nil
        }
        return PatternEngine.evaluate(id: id.uuidString, title: name, outcome: metric.title.lowercased(), unit: metric.unit,
                                      higherIsBetter: metric.higherIsBetter, points: points)
    }
}
