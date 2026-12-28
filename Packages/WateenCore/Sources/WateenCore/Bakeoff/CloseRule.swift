import Foundation

/// How near one of Wateen's numbers is to Whoop's.
public enum Closeness: Sendable {
    case very, near, apart, waiting
    public var title: String {
        switch self { case .very: "Very close"; case .near: "Quite close"; case .apart: "Not close"; case .waiting: "Not enough nights yet" }
    }
}

/// One day with both numbers.
public struct CloseDay: Hashable, Sendable {
    public let day: Date, whoop: Double, wateen: Double
    public init(day: Date, whoop: Double, wateen: Double) { self.day = day; self.whoop = whoop; self.wateen = wateen }
}

/// One number, on every day both have it, oldest first.
public struct CloseNumber: Hashable, Sendable, Identifiable {
    public var id: BakeoffMetric { metric }
    public let metric: BakeoffMetric
    public let days: [CloseDay]
    public init(metric: BakeoffMetric, days: [CloseDay]) { self.metric = metric; self.days = days }

    /// How far off Wateen usually is: the average over every one of those days. nil: too few days to say.
    public var miss: Double? {
        guard days.count >= CloseRule.minDays else { return nil }
        let off: Double = days.reduce(0) { $0 + abs($1.wateen - $1.whoop) }
        return off / Double(days.count)
    }
    public var closeness: Closeness { CloseRule.of(metric, miss: miss) }
    public var distance: Double? { miss.map { CloseRule.distance(metric, miss: $0) } }
}

/// What the Lab calls "close". Fixed limits, the same for everyone. It compares the numbers the
/// app showed, not the Lab's test methods. CloseRule.kt is the same.
public enum CloseRule {
    public struct Limit: Sendable {
        public let metric: BakeoffMetric, very: Double, near: Double
        /// On the Lab's target.
        public let target: Bool
        init(_ metric: BakeoffMetric, _ very: Double, _ near: Double, target: Bool = true) {
            self.metric = metric; self.very = very; self.near = near; self.target = target
        }
    }

    /// In the order they are listed.
    public static let limits: [Limit] = [
        Limit(.recovery, 5, 10), Limit(.hrv, 3, 6), Limit(.restingHR, 1, 3), Limit(.respiratoryRate, 0.3, 0.7), Limit(.skinTemp, 0.2, 0.4),
        Limit(.sleepTime, 15, 30), Limit(.deepMin, 10, 20), Limit(.remMin, 10, 20, target: false), Limit(.lightMin, 10, 20, target: false),
        Limit(.strain, 0.7, 1.5), Limit(.calories, 75, 150),
    ]
    public static func limit(_ m: BakeoffMetric) -> Limit? { limits.first { $0.metric == m } }

    /// Fewer days than this with both say nothing yet.
    public static let minDays = 5

    public static func of(_ m: BakeoffMetric, miss: Double?) -> Closeness {
        guard let l = limit(m), let miss else { return .waiting }
        return miss <= l.very ? .very : miss <= l.near ? .near : .apart
    }

    /// Where it sits on the target: 0 the middle, 1 the "very close" ring, 2 the "quite close"
    /// ring, 3 the edge (twice that limit and beyond).
    public static func distance(_ m: BakeoffMetric, miss: Double) -> Double {
        guard let l = limit(m) else { return 3 }
        if miss <= l.very { return miss / l.very }
        if miss <= l.near { return 1 + (miss - l.very) / (l.near - l.very) }
        return min(3, 1 + miss / l.near)
    }

    /// `nights` with their breathing rate as shown. A day still going (`today`) has no strain or
    /// calories to compare.
    public static func compare(whoop: [WhoopDay], nights: [SleepNight], days: [DaySummary], today: Date, calendar: Calendar = .current) -> [CloseNumber] {
        var theirs: [Date: WhoopDay] = [:]
        for w in whoop { theirs[calendar.startOfDay(for: w.wakeOnset ?? w.cycleStart.addingTimeInterval(86400))] = w }
        var found: [BakeoffMetric: [Date: CloseDay]] = [:]
        func put(_ m: BakeoffMetric, _ day: Date, _ a: Double?, _ b: Double?) {
            if let a, let b { found[m, default: [:]][day] = CloseDay(day: day, whoop: a, wateen: b) }
        }
        for n in nights where n.source == nil && !n.lowQuality {
            let d = calendar.startOfDay(for: n.outOfBed)
            guard let w = theirs[d] else { continue }
            put(.hrv, d, w.hrv, n.rmssd); put(.restingHR, d, w.restingHR, n.restingHR)
            put(.respiratoryRate, d, w.respiratoryRate, n.respiratoryRate); put(.skinTemp, d, w.skinTemp, n.skinTemp)
            put(.sleepTime, d, w.asleepMin, n.asleepMinutes); put(.deepMin, d, w.deepMin, n.minutes[.deep] ?? 0)
            put(.remMin, d, w.remMin, n.minutes[.rem] ?? 0); put(.lightMin, d, w.lightMin, n.minutes[.light] ?? 0)
        }
        let now = calendar.startOfDay(for: today)
        for s in days where s.source == nil {
            let d = calendar.startOfDay(for: s.day)
            guard let w = theirs[d] else { continue }
            put(.recovery, d, w.recovery, s.recovery.map(Double.init))
            if d < now { put(.strain, d, w.strain, s.strain); put(.calories, d, w.kcal, s.kcal) }
        }
        return limits.map { l in CloseNumber(metric: l.metric, days: (found[l.metric] ?? [:]).values.sorted { $0.day < $1.day }) }
    }
}
