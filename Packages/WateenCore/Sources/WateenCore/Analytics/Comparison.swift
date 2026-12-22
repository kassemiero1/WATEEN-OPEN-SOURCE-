import Foundation

// MARK: - Whoop vs Wateen
//
// During the membership month both apps see the same nights. Rows are matched
// by wake-up day. For each metric: mean difference (Wateen minus Whoop), mean
// absolute difference, and Pearson correlation once there are 5+ pairs. This
// is how the algorithms get checked and tuned against a reference.

public struct CompareValues: Hashable, Sendable {
    public var recovery: Double?
    public var hrv: Double?
    public var restingHR: Double?
    public var sleepHours: Double?
    public var strain: Double?

    public init(recovery: Double? = nil, hrv: Double? = nil, restingHR: Double? = nil, sleepHours: Double? = nil, strain: Double? = nil) {
        self.recovery = recovery; self.hrv = hrv; self.restingHR = restingHR; self.sleepHours = sleepHours; self.strain = strain
    }
}

public struct CompareRow: Hashable, Sendable, Identifiable {
    public var id: Date { day }
    public let day: Date
    public var whoop: CompareValues
    public var wateen: CompareValues
}

public struct MetricAgreement: Hashable, Sendable, Identifiable {
    public var id: String { metric }
    public let metric: String
    public let unit: String
    public let pairs: Int
    /// Wateen minus Whoop, on average.
    public let meanDiff: Double
    public let meanAbsDiff: Double
    /// Pearson r, nil under 5 pairs.
    public let correlation: Double?
}

public enum WhoopComparison {
    public static func rows(whoop: [WhoopDay], nights: [SleepNight], recoveries: [(day: Date, score: Int)],
                            days: [DaySummary], calendar: Calendar = .current) -> [CompareRow] {
        var byDay: [Date: CompareRow] = [:]
        func row(_ d: Date) -> CompareRow { byDay[d] ?? CompareRow(day: d, whoop: .init(), wateen: .init()) }

        for w in whoop {
            let d = calendar.startOfDay(for: w.wakeOnset ?? w.cycleStart.addingTimeInterval(86400))
            var r = row(d)
            r.whoop = CompareValues(recovery: w.recovery, hrv: w.hrv, restingHR: w.restingHR,
                                    sleepHours: w.asleepMin.map { $0 / 60 }, strain: w.strain)
            byDay[d] = r
        }
        guard !byDay.isEmpty else { return [] }
        for n in nights where n.source == nil && !n.lowQuality {
            let d = calendar.startOfDay(for: n.outOfBed)
            guard byDay[d] != nil else { continue }
            var r = row(d)
            r.wateen.hrv = n.rmssd; r.wateen.restingHR = n.restingHR; r.wateen.sleepHours = n.asleepMinutes / 60
            byDay[d] = r
        }
        for s in recoveries {
            let d = calendar.startOfDay(for: s.day)
            guard byDay[d] != nil else { continue }
            byDay[d]!.wateen.recovery = Double(s.score)
        }
        for s in days where s.source == nil {
            let d = calendar.startOfDay(for: s.day)
            guard byDay[d] != nil, let st = s.strain else { continue }
            byDay[d]!.wateen.strain = st
        }
        // Only days where Wateen measured something.
        return byDay.values.filter { $0.wateen != CompareValues() }.sorted { $0.day > $1.day }
    }

    public static func agreement(_ rows: [CompareRow]) -> [MetricAgreement] {
        let metrics: [(String, String, KeyPath<CompareValues, Double?>)] = [
            ("Recovery", "%", \.recovery), ("HRV", "ms", \.hrv), ("Resting HR", "bpm", \.restingHR),
            ("Sleep", "h", \.sleepHours), ("Strain", "", \.strain),
        ]
        return metrics.compactMap { name, unit, kp in
            let pairs: [(Double, Double)] = rows.compactMap { r in
                guard let a = r.whoop[keyPath: kp], let b = r.wateen[keyPath: kp] else { return nil }
                return (a, b)
            }
            guard !pairs.isEmpty else { return nil }
            let diffs: [Double] = pairs.map { $0.1 - $0.0 }
            let mean: Double = diffs.reduce(0, +) / Double(diffs.count)
            let mae: Double = diffs.map(abs).reduce(0, +) / Double(diffs.count)
            return MetricAgreement(metric: name, unit: unit, pairs: pairs.count, meanDiff: mean, meanAbsDiff: mae,
                                   correlation: pairs.count >= 5 ? pearson(pairs) : nil)
        }
    }

    static func pearson(_ p: [(Double, Double)]) -> Double? {
        let n = Double(p.count)
        let mx: Double = p.map(\.0).reduce(0, +) / n
        let my: Double = p.map(\.1).reduce(0, +) / n
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for (x, y) in p {
            let dx: Double = x - mx
            let dy: Double = y - my
            sxy += dx * dy; sxx += dx * dx; syy += dy * dy
        }
        guard sxx > 0, syy > 0 else { return nil }
        return sxy / (sxx * syy).squareRoot()
    }
}
