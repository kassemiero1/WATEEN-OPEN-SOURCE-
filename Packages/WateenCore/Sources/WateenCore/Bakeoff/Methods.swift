import Foundation

// MARK: - Swappable methods for the bake-off
//
// Each metric has several versions: Wateen's own (v1) and published variants, written from
// the literature. Methods from other projects aren't included: their licences differ from
// this repository's (see THIRD_PARTY_NOTICES.md).

public enum BakeoffMetric: String, CaseIterable, Codable, Sendable, Identifiable {
    // Recovery
    case recovery, hrv, restingHR, respiratoryRate, skinTemp, spo2
    // Sleep
    case sleepTime, inBed, efficiency, lightMin, deepMin, remMin, awakeMin, stages
    case sleepPerformance, sleepNeed, sleepDebt
    // Day
    case strain, calories, dayAvgHR, dayMaxHR
    // Workouts
    case workoutFound, workoutStrain, workoutAvgHR, workoutMaxHR, workoutZones, workoutCalories

    public var id: Self { self }

    public enum Group: String, CaseIterable, Sendable { case recovery = "Recovery", sleep = "Sleep", day = "Strain", workouts = "Workouts" }

    public var group: Group {
        switch self {
        case .recovery, .hrv, .restingHR, .respiratoryRate, .skinTemp, .spo2: .recovery
        case .sleepTime, .inBed, .efficiency, .lightMin, .deepMin, .remMin, .awakeMin, .stages,
             .sleepPerformance, .sleepNeed, .sleepDebt: .sleep
        case .strain, .calories, .dayAvgHR, .dayMaxHR: .day
        default: .workouts
        }
    }

    public var title: String {
        switch self {
        case .recovery: "Recovery"
        case .hrv: "HRV"
        case .restingHR: "Resting HR"
        case .respiratoryRate: "Respiratory rate"
        case .skinTemp: "Skin temperature"
        case .spo2: "Blood oxygen"
        case .sleepTime: "Time asleep"
        case .inBed: "Time in bed"
        case .efficiency: "Sleep efficiency"
        case .lightMin: "Light sleep"
        case .deepMin: "Deep sleep"
        case .remMin: "REM sleep"
        case .awakeMin: "Awake in bed"
        case .stages: "Stage timeline"
        case .sleepPerformance: "Sleep performance"
        case .sleepNeed: "Sleep need"
        case .sleepDebt: "Sleep debt"
        case .strain: "Day strain"
        case .calories: "Calories"
        case .dayAvgHR: "Day average HR"
        case .dayMaxHR: "Day max HR"
        case .workoutFound: "Workouts found"
        case .workoutStrain: "Workout strain"
        case .workoutAvgHR: "Workout average HR"
        case .workoutMaxHR: "Workout max HR"
        case .workoutZones: "Workout HR zones"
        case .workoutCalories: "Workout calories"
        }
    }

    public var unit: String {
        switch self {
        case .hrv: "ms"
        case .restingHR, .dayAvgHR, .dayMaxHR, .workoutAvgHR, .workoutMaxHR: "bpm"
        case .respiratoryRate: "/min"
        case .skinTemp: "°C"
        case .recovery, .spo2, .efficiency, .sleepPerformance, .workoutFound: "%"
        case .stages: "% agree"
        case .calories, .workoutCalories: "kcal"
        case .strain, .workoutStrain: ""
        default: "min"
        }
    }
}

public struct MethodInfo: Hashable, Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let version: String
    public let note: String
}

// MARK: Shared helpers

enum BK {
    static func median(_ x: [Double]) -> Double? { Stats.percentile(x, 50) }

    /// Robust z helpers: median and MAD scaled to SD (x 1.4826).
    static func mad(_ x: [Double]) -> Double? {
        guard let m = median(x) else { return nil }
        return median(x.map { abs($0 - m) }).map { $0 * 1.4826 }
    }

    /// Malik local-median filter: keep 300-2000 ms, drop beats > 20 % from the
    /// median of their neighbours (radius beats each side).
    static func malik(_ rr: [Double], radius: Int = 2) -> [Double] {
        let r = rr.filter { (300...2000).contains($0) }
        guard r.count > 2 else { return r }
        var out: [Double] = []
        for i in r.indices {
            let lo = max(0, i - radius), hi = min(r.count - 1, i + radius)
            let nb = (lo...hi).filter { $0 != i }.map { r[$0] }
            guard let m = median(nb), m > 0 else { continue }
            if abs(r[i] - m) / m <= 0.2 { out.append(r[i]) }
        }
        return out
    }

    static func rmssd(clean c: [Double], minDiffs: Int) -> Double? {
        guard c.count - 1 >= minDiffs else { return nil }
        var s = 0.0
        for i in 1..<c.count { let d = c[i] - c[i - 1]; s += d * d }
        return (s / Double(c.count - 1)).squareRoot()
    }

    /// Splits epochs into consecutive windows of `seconds`.
    static func windows(_ e: [Epoch], seconds: Double) -> [[Epoch]] {
        guard let first = e.first?.start else { return [] }
        let g = Dictionary(grouping: e) { Int($0.start.timeIntervalSince(first) / seconds) }
        return g.keys.sorted().map { g[$0]! }
    }

    static func sleepEpochs(_ night: SleepNight, _ epochs: [Epoch]) -> [(Epoch, SleepStage)] {
        let byStart = Dictionary(epochs.map { ($0.start, $0) }, uniquingKeysWith: { a, _ in a })
        return night.stages.enumerated().compactMap { i, s in
            byStart[night.inBed.addingTimeInterval(Double(i) * Epoch.length)].map { ($0, s) }
        }
    }

}

// MARK: HRV

public enum HRVMethods {
    public typealias Fn = @Sendable (_ night: SleepNight, _ epochs: [Epoch]) -> Double?

    public static let core: [(MethodInfo, Fn)] = [
        (MethodInfo(id: "hrv.wateen.1", name: "Wateen", version: "1",
                    note: "RMSSD over all light and deep sleep beats pooled, 20 % step filter."),
         { n, _ in n.rmssd }),
        (MethodInfo(id: "hrv.median5.1", name: "5-min median", version: "1",
                    note: "Median of 5-min RMSSDs over sleep (Task Force 1996 short-term windows), 5+ differences each."),
         { n, e in windowed(n, e, minDiffs: 5, combine: BK.median, onlySleep: true) }),
        (MethodInfo(id: "hrv.lastsws.1", name: "Last deep sleep", version: "1",
                    note: "RMSSD of the last 5 minutes of deep sleep of the night, the window Whoop has said it weights."),
         { n, e in lastDeep(n, e) }),
    ]

    static func windowed(_ n: SleepNight, _ e: [Epoch], minDiffs: Int,
                         combine: ([Double]) -> Double?, onlySleep: Bool) -> Double? {
        let pairs = BK.sleepEpochs(n, e)
        let kept = pairs.filter { !onlySleep || $0.1 != .awake }.map(\.0)
        let values = BK.windows(kept, seconds: 300).compactMap { w in
            BK.rmssd(clean: BK.malik(w.flatMap(\.rr)), minDiffs: minDiffs)
        }
        return combine(values)
    }

    static func lastDeep(_ n: SleepNight, _ e: [Epoch]) -> Double? {
        let pairs = BK.sleepEpochs(n, e)
        guard let lastIdx = pairs.lastIndex(where: { $0.1 == .deep }) else { return nil }
        var i = lastIdx
        while i > 0 && pairs[i - 1].1 == .deep && lastIdx - i < 9 { i -= 1 }
        return BK.rmssd(clean: BK.malik(pairs[i...lastIdx].flatMap { $0.0.rr }), minDiffs: 19)
    }
}

// MARK: Resting HR

public enum RHRMethods {
    public typealias Fn = @Sendable (_ night: SleepNight, _ epochs: [Epoch]) -> Double?

    public static let core: [(MethodInfo, Fn)] = [
        (MethodInfo(id: "rhr.wateen.1", name: "Wateen", version: "2",
                    note: "Median heart rate over the whole sleep, as Whoop."),
         { n, _ in n.restingHR }),
    ]

    static func lowestRolling(_ hr: [Double?], epochs w: Int, minValid: Int) -> Double? {
        guard hr.count >= w else { return nil }
        var best: Double?
        for i in 0...(hr.count - w) {
            let v = hr[i..<(i + w)].compactMap { $0 }
            if v.count >= minValid, let m = Stats.mean(v) { best = min(best ?? m, m) }
        }
        return best
    }
}

// MARK: Sleep detection and staging

public enum SleepMethods {
    public typealias Fn = @Sendable (_ epochs: [Epoch]) -> SleepNight?

    public static let core: [(MethodInfo, Fn)] = [
        (MethodInfo(id: "sleep.wateen.1", name: "Wateen", version: "1",
                    note: "Longest still, low-HR run (gaps up to 20 min bridged); stages from HR, HRV and stillness."),
         { SleepAnalyzer.analyze($0) }),
    ]

}

// MARK: Recovery

public struct RecoveryInput: Sendable {
    public let hrv: Double
    public let restingHR: Double
    public let asleepHours: Double
    public let efficiency: Double
    public let skinTemp: Double?
    public let respiratoryRate: Double?
    /// Wateen's sleep performance (0-100), when known.
    public let sleepPerformance: Double?
    public init(hrv: Double, restingHR: Double, asleepHours: Double, efficiency: Double, skinTemp: Double?,
                respiratoryRate: Double? = nil, sleepPerformance: Double? = nil) {
        self.hrv = hrv; self.restingHR = restingHR; self.asleepHours = asleepHours
        self.efficiency = efficiency; self.skinTemp = skinTemp
        self.respiratoryRate = respiratoryRate; self.sleepPerformance = sleepPerformance
    }
}

public enum RecoveryMethods {
    public typealias Fn = @Sendable (_ tonight: RecoveryInput, _ history: [RecoveryInput], _ needHours: Double) -> Double?

    public static let core: [(MethodInfo, Fn)] = [
        (MethodInfo(id: "rec.wateen.1", name: "Wateen", version: "1",
                    note: "Whoop's four inputs as z-scores: ln RMSSD 0.30, resting HR 0.30, breathing 0.30, sleep performance 0.50 ((perf - 70) / 15); S-curve 100 / (1 + e^-(0.35 + 0.9 z))."),
         { t, h, need in wateen(t, h, need) }),
    ]

    static func wateen(_ t: RecoveryInput, _ h: [RecoveryInput], _ need: Double) -> Double? {
        let hist = Array(h.suffix(30))
        guard hist.count >= 3 else { return nil }
        let ln = hist.map { log($0.hrv) }, rhr = hist.map(\.restingHR)
        guard let lm = Stats.mean(ln), let ls = Stats.sd(ln), let rm = Stats.mean(rhr), let rs = Stats.sd(rhr) else { return nil }
        let hz = (log(t.hrv) - lm) / max(ls, RecoveryScore.floorLnRMSSD)
        let rz = (t.restingHR - rm) / max(rs, RecoveryScore.floorRHR)
        let perf = t.sleepPerformance ?? min(100, t.asleepHours / need * 100)
        let sleep = (perf - 70) / 15
        let rrs = hist.compactMap(\.respiratoryRate)
        var bz = 0.0
        if let v = t.respiratoryRate, rrs.count >= 3, let m = Stats.mean(rrs), let sd = Stats.sd(rrs) {
            bz = (v - m) / max(sd, RecoveryScore.floorBreathing)
        }
        let z = RecoveryScore.wHRV * hz - RecoveryScore.wRHR * rz + RecoveryScore.wSleep * sleep - RecoveryScore.wBreathing * bz
        return min(99, max(1, RecoveryScore.curve(z)))
    }

}

// MARK: Strain

public enum StrainMethods {
    public typealias Fn = @Sendable (_ epochs: [Epoch], _ restingHR: Double, _ age: Int, _ female: Bool) -> Double?

    public static let core: [(MethodInfo, Fn)] = [
        (MethodInfo(id: "strain.wateen.1", name: "Wateen", version: "2",
                    note: "Load per minute above 31 % of heart-rate reserve, e^(4 x (share - 0.5)), from the usual resting heart rate; 3.39 + 5.46 x ln(1 + 0.027 x load), capped at 21."),
         { e, r, a, f in e.compactMap(\.bpm).count >= 20 ? StrainScore(epochs: e, restingHR: r, age: a, female: f).strain : nil }),
    ]

    static func minutes(_ e: [Epoch], _ rest: Double, _ age: Int) -> [Double] {
        let hrMax = 208 - 0.7 * Double(age)
        let byMin = Dictionary(grouping: e.filter { $0.bpm != nil }) { Int($0.start.timeIntervalSince1970 / 60) }
        return byMin.keys.sorted().compactMap { k in
            Stats.mean(byMin[k]!.compactMap(\.bpm)).map { min(1, max(0, ($0 - rest) / max(1, hrMax - rest))) }
        }
    }

}

// MARK: Respiratory rate (from breathing's effect on heart rate)

public enum RespMethods {
    public typealias Fn = @Sendable (_ night: SleepNight, _ epochs: [Epoch]) -> Double?

    public static let core: [(MethodInfo, Fn)] = [
        (MethodInfo(id: "resp.wateen.peaks", name: "Wateen peaks", version: "2",
                    note: "Breathing speeds and slows the heart (RSA). R-R detrended by a 5-beat mean; bumps over 3 ms counted per 5-min sleep window; median of windows, put on Whoop's scale."),
         { n, e in SleepAnalyzer.respiratoryRate(of: n, epochs: e) }),
        (MethodInfo(id: "resp.wateen.zc", name: "Wateen crossings", version: "1",
                    note: "Same RSA signal, counting zero crossings (two per breath) instead of peaks."),
         { n, e in crossings(n, e) }),
    ]

    /// Zero crossings of the 7-beat-detrended R-R, two per breath, per 5-min sleep window.
    static func crossings(_ n: SleepNight, _ e: [Epoch]) -> Double? {
        let sleep = BK.sleepEpochs(n, e).filter { $0.1 != .awake }.map(\.0)
        let rates: [Double] = BK.windows(sleep, seconds: 300).compactMap { w in
            let rr = BK.malik(w.flatMap(\.rr))
            guard rr.count >= 120 else { return nil }
            var d: [Double] = []
            for i in 3..<(rr.count - 3) { d.append(rr[i] - rr[(i - 3)...(i + 3)].reduce(0, +) / 7) }
            var count = 0
            for i in 1..<d.count where (d[i - 1] < 0) != (d[i] < 0) { count += 1 }
            count /= 2
            let minutes = rr.reduce(0, +) / 60000
            let r = Double(count) / max(0.1, minutes)
            return (6...30).contains(r) ? r : nil
        }
        return BK.median(rates)
    }
}

// MARK: Skin temperature

public enum TempMethods {
    public typealias Fn = @Sendable (_ night: SleepNight, _ epochs: [Epoch]) -> Double?

    public static let core: [(MethodInfo, Fn)] = [
        (MethodInfo(id: "temp.wateen.1", name: "Whole night", version: "2", note: "Middle skin temperature over the sleep window, as WHOOP."),
         { n, _ in n.skinTemp }),
        (MethodInfo(id: "temp.settled.1", name: "Settled sleep", version: "1",
                    note: "Mean over sleep only, skipping the first hour while the band warms up."),
         { n, e in
             let s = BK.sleepEpochs(n, e).filter { $0.1 != .awake && $0.0.start > n.inBed.addingTimeInterval(3600) }
             return Stats.mean(s.compactMap { $0.0.skinTemp }.filter { $0 >= Wear.offWristTemp })
         }),
    ]
}

// MARK: Calories and day heart rate

public struct BakeoffProfile: Sendable {
    public let age: Int
    public let female: Bool
    public let weightKg: Double?
    public let heightCm: Double?
    public init(age: Int, female: Bool, weightKg: Double?, heightCm: Double?) {
        self.age = age; self.female = female; self.weightKg = weightKg; self.heightCm = heightCm
    }

    /// Mifflin-St Jeor (1990), kcal per day.
    public var bmr: Double? {
        guard let w = weightKg, let h = heightCm else { return nil }
        return 10 * w + 6.25 * h - 5 * Double(age) + (female ? -161 : 5)
    }

    /// Keytel et al. (2005) energy from heart rate, kcal per minute.
    public func keytel(_ hr: Double) -> Double? {
        guard let w = weightKg else { return nil }
        let a = Double(age)
        let kj = female ? (-20.4022 + 0.4472 * hr - 0.1263 * w + 0.074 * a) : (-55.0969 + 0.6309 * hr + 0.1988 * w + 0.2017 * a)
        return max(0, kj / 4.184)
    }
}

public enum CalorieMethods {
    public typealias Fn = @Sendable (_ epochs: [Epoch], _ minutes: Double, _ rest: Double, _ p: BakeoffProfile) -> Double?

    public static let core: [(MethodInfo, Fn)] = [
        (MethodInfo(id: "kcal.keytel.1", name: "Keytel + BMR", version: "1",
                    note: "Resting burn from Mifflin-St Jeor; minutes at 30 %+ of heart-rate reserve use Keytel 2005's heart-rate formula instead."),
         { e, mins, rest, p in total(e, mins, rest, p, activeFrom: 0.30) }),
        (MethodInfo(id: "kcal.keytel.40", name: "Keytel from 40 %", version: "1",
                    note: "Same, but only minutes at 40 %+ of heart-rate reserve count as active."),
         { e, mins, rest, p in total(e, mins, rest, p, activeFrom: 0.40) }),
        (MethodInfo(id: "kcal.hrr.1", name: "Heart-rate reserve", version: "1",
                    note: "Wateen's model: resting calories by Harris-Benedict, and above 30-40 % of heart-rate reserve 1.72 × reserve^2.5 of the most the body can burn (ACSM norm for age and sex)."),
         { e, mins, rest, p in
             guard let w = p.weightKg, let h = p.heightCm, e.compactMap(\.bpm).count >= 120 else { return nil }
             let m = BurnModel(restingHR: rest, maxHR: nil, age: p.age, female: p.female, weightKg: w, heightCm: h)
             return EnergyBurn(epochs: e, elapsed: mins * 60, model: m).totalKcal }),
    ]

    static func total(_ e: [Epoch], _ minutes: Double, _ rest: Double, _ p: BakeoffProfile, activeFrom: Double) -> Double? {
        guard let bmr = p.bmr, e.compactMap(\.bpm).count >= 120 else { return nil }
        let perMin = bmr / 1440
        let hrr = StrainMethods.minutes(e, rest, p.age)
        let hrMax = 208 - 0.7 * Double(p.age)
        var kcal = minutes * perMin
        for x in hrr where x >= activeFrom {
            let hr = rest + x * (hrMax - rest)
            if let k = p.keytel(hr), k > perMin { kcal += k - perMin }
        }
        return kcal
    }
}
