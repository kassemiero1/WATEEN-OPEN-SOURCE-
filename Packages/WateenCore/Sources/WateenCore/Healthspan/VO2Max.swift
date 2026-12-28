import Foundation

// MARK: - Healthspan inputs
//
// One row per calendar day, filled from whatever Wateen has: the band first,
// then a Whoop export, then Apple Health. Any field can be missing.

public struct HealthspanDay: Codable, Hashable, Sendable {
    public var day: Date
    /// Hours asleep that night (the night that ended this morning).
    public var sleepHours: Double?
    /// Fell asleep / woke up, for regularity.
    public var sleepOnset: Date?
    public var wake: Date?
    /// Whoop's own consistency % for that night, when imported (0-100).
    public var whoopConsistency: Double?
    /// Wateen's own (SleepConsistency), for the nights WHOOP gave none.
    public var consistency: Double?
    /// Lowest sleeping heart rate (bpm).
    public var restingHR: Double?
    public var steps: Double?
    /// Minutes in heart-rate zones 1-3 and 4-5 (Karvonen).
    public var zoneLowMin: Double?
    public var zoneHighMin: Double?
    /// Minutes of strength training logged that day.
    public var strengthMin: Double?
    /// Highest heart rate seen that day.
    public var maxHR: Double?

    public init(day: Date, sleepHours: Double? = nil, sleepOnset: Date? = nil, wake: Date? = nil,
                whoopConsistency: Double? = nil, consistency: Double? = nil, restingHR: Double? = nil, steps: Double? = nil,
                zoneLowMin: Double? = nil, zoneHighMin: Double? = nil, strengthMin: Double? = nil, maxHR: Double? = nil) {
        self.day = day; self.sleepHours = sleepHours; self.sleepOnset = sleepOnset; self.wake = wake
        self.whoopConsistency = whoopConsistency; self.consistency = consistency; self.restingHR = restingHR; self.steps = steps
        self.zoneLowMin = zoneLowMin; self.zoneHighMin = zoneHighMin; self.strengthMin = strengthMin; self.maxHR = maxHR
    }

    /// Fills the gaps in self with another source's values (self wins).
    public func merged(with o: HealthspanDay) -> HealthspanDay {
        var m = self
        m.sleepHours = sleepHours ?? o.sleepHours
        if sleepOnset == nil || wake == nil { m.sleepOnset = o.sleepOnset; m.wake = o.wake }
        m.whoopConsistency = whoopConsistency ?? o.whoopConsistency
        m.consistency = consistency ?? o.consistency
        m.restingHR = restingHR ?? o.restingHR
        m.steps = steps ?? o.steps
        m.zoneLowMin = zoneLowMin ?? o.zoneLowMin
        m.zoneHighMin = zoneHighMin ?? o.zoneHighMin
        m.strengthMin = strengthMin ?? o.strengthMin
        m.maxHR = [maxHR, o.maxHR].compactMap { $0 }.max()
        return m
    }
}

public struct HealthspanProfile: Hashable, Sendable {
    public var age: Int
    public var sex: BiologicalSex
    public var heightCm: Double
    public var weightKg: Double
    /// Lean body mass as % of weight, if the user entered it or a scale gave it.
    public var leanMassPct: Double?
    public init(age: Int, sex: BiologicalSex, heightCm: Double, weightKg: Double, leanMassPct: Double? = nil) {
        self.age = age; self.sex = sex; self.heightCm = heightCm; self.weightKg = weightKg; self.leanMassPct = leanMassPct
    }
    public var bmi: Double { weightKg / pow(max(1, heightCm) / 100, 2) }
}

/// A VO2 max the user typed in: a lab or treadmill test, or Whoop's number.
public struct VO2Reference: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case lab, whoop }
    public var date: Date
    public var value: Double
    public var kind: Kind
    public init(date: Date, value: Double, kind: Kind) { self.date = date; self.value = value; self.kind = kind }
}

// MARK: - VO2 max estimate
//
// Two published formulas, blended by how sure each one is:
//
// 1. Nes et al. 2011 (HUNT Fitness Study, Med Sci Sports Exerc 43:2024-30),
//    the formula behind NTNU's fitness calculator. Non-exercise:
//      men:   92.05 - 0.327 age - 0.933 BMI - 0.167 RHR + 0.257 PA
//      women: 70.77 - 0.244 age - 0.749 BMI - 0.107 RHR + 0.213 PA
//    error (SEE) 5.8 / 5.1 mL/kg/min. PA is a 1-14.5 activity index
//    (frequency 0-3 + intensity 0/5/10 + duration 1/1.5). Wateen fills the
//    index from the band's zone minutes instead of a questionnaire.
//    The study measured RHR sitting; the band gives the lowest sleeping HR,
//    which runs a few beats lower, so Wateen adds `seatedOffset`.
// 2. Uth et al. 2004 (Eur J Appl Physiol 91:111-5): 15.3 x HRmax / HRrest.
//    Used only once the band has seen a near-maximal heart rate, never with
//    an age formula for HRmax. Validated in trained men; treated as ~12 %.
//
// A lab test or Whoop's number, when entered, shifts the estimate by the
// average gap (shrunk toward zero when there are few), and narrows the range.

public struct VO2Estimate: Codable, Hashable, Sendable {
    public var value: Double
    /// One standard error (mL/kg/min); show as "value ± error".
    public var error: Double
    public var nes: Double
    public var uth: Double?
    public var activityIndex: Double
    public var restingHR: Double
    public var maxHR: Double?
    /// Gap added from the user's own reference numbers.
    public var calibration: Double
    public var calibrated: Bool
}

public enum VO2Max {
    public static let seatedOffset = 5.0   // sleeping lowest HR -> sitting RHR (Wateen assumption)
    public static let supineOffset = 2.0   // sleeping lowest HR -> lying RHR (Uth measured lying)

    public static func nes(age: Int, sex: BiologicalSex, bmi: Double, restingHR: Double, activityIndex pa: Double) -> Double {
        let a = Double(age)
        switch sex {
        case .male: return 92.05 - 0.327 * a - 0.933 * bmi - 0.167 * restingHR + 0.257 * pa
        case .female: return 70.77 - 0.244 * a - 0.749 * bmi - 0.107 * restingHR + 0.213 * pa
        }
    }

    public static func uth(maxHR: Double, restingHR: Double) -> Double { 15.3 * maxHR / max(30, restingHR) }

    /// Nes activity index (1-14.5) from the last 28 days of zone minutes.
    /// Frequency: active days a week (15+ min in zones) <1 -> 0, 1 -> 1, 2-3 -> 2, 4+ -> 3.
    /// Intensity: 20+ min a week in zones 4-5 -> 10 (hard), zone time at all -> 5, none -> 0.
    /// Duration: average active-day zone time 30+ min -> 1.5, else 1.
    public static func activityIndex(_ days: [HealthspanDay]) -> Double? {
        let rows = days.filter { $0.zoneLowMin != nil || $0.zoneHighMin != nil }
        guard rows.count >= 7 else { return nil }
        let weeks = Double(rows.count) / 7
        let active = rows.filter { ($0.zoneLowMin ?? 0) + ($0.zoneHighMin ?? 0) >= 15 }
        let perWeek = Double(active.count) / weeks
        let freq: Double = perWeek < 1 ? 0 : perWeek < 2 ? 1 : perWeek < 4 ? 2 : 3
        let hardPerWeek = rows.reduce(0) { $0 + ($1.zoneHighMin ?? 0) } / weeks
        let anyZone = rows.reduce(0) { $0 + ($1.zoneLowMin ?? 0) + ($1.zoneHighMin ?? 0) } > 0
        let intensity: Double = hardPerWeek >= 20 ? 10 : (anyZone && freq > 0) ? 5 : 0
        let avgActive = active.isEmpty ? 0 : active.reduce(0) { $0 + ($1.zoneLowMin ?? 0) + ($1.zoneHighMin ?? 0) } / Double(active.count)
        let duration: Double = avgActive >= 30 ? 1.5 : 1
        return freq + intensity + duration
    }

    static func median(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted(); let m = s.count / 2
        return s.count % 2 == 0 ? (s[m - 1] + s[m]) / 2 : s[m]
    }

    /// Estimate on `asOf` from the 30 days before it (activity from the last 28).
    /// Needs 7+ nights with resting HR. `refs` are the user's own numbers.
    public static func estimate(profile p: HealthspanProfile, days: [HealthspanDay], asOf: Date,
                                refs: [VO2Reference] = [], calendar: Calendar = .current) -> VO2Estimate? {
        let from30 = calendar.date(byAdding: .day, value: -30, to: asOf)!
        let from28 = calendar.date(byAdding: .day, value: -28, to: asOf)!
        let recent = days.filter { $0.day > from30 && $0.day <= asOf }
        let rhrs = recent.compactMap(\.restingHR).filter { $0 >= 30 && $0 <= 120 }
        guard rhrs.count >= 7, let rhr = median(rhrs) else { return nil }
        let pa = activityIndex(days.filter { $0.day > from28 && $0.day <= asOf }) ?? 1
        let nesV = nes(age: p.age, sex: p.sex, bmi: p.bmi, restingHR: rhr + seatedOffset, activityIndex: pa)
        let nesSE = p.sex == .male ? 5.8 : 5.1

        // Highest HR in the last 6 months, only if it looks like a real max effort.
        let from180 = calendar.date(byAdding: .day, value: -180, to: asOf)!
        let seen = days.filter { $0.day > from180 && $0.day <= asOf }.compactMap(\.maxHR).filter { $0 <= 230 }.max()
        let ageMax = HeartZones.ageMax(age: p.age)
        var uthV: Double?
        if let m = seen, m >= ageMax - 8 { uthV = uth(maxHR: m, restingHR: rhr + supineOffset) }

        var value = nesV, se = nesSE
        if let u = uthV {
            let uSE = 0.12 * u
            let wn = 1 / (nesSE * nesSE), wu = 1 / (uSE * uSE)
            value = (nesV * wn + u * wu) / (wn + wu)
            se = (1 / (wn + wu)).squareRoot()
        }
        // Calibration: mean gap to the user's references, shrunk by n/(n+1).
        let usable = refs.filter { $0.date <= asOf }
        var cal = 0.0
        if !usable.isEmpty {
            let gaps: [Double] = usable.compactMap { r in
                guard let m = estimate(profile: p, days: days, asOf: r.date, refs: [], calendar: calendar) else { return nil }
                return r.value - m.value
            }
            if !gaps.isEmpty {
                let n = Double(gaps.count)
                cal = gaps.reduce(0, +) / n * n / (n + 1)
                let hasLab = usable.contains { $0.kind == .lab }
                se = min(se, hasLab ? 2.5 : 3.5)
            }
        }
        value = max(10, min(90, value + cal))
        return VO2Estimate(value: value, error: se, nes: nesV, uth: uthV, activityIndex: pa, restingHR: rhr,
                           maxHR: seen, calibration: cal, calibrated: cal != 0)
    }

    /// Median VO2 max for age and sex (FRIEND registry treadmill norms,
    /// Kaminsky et al., Mayo Clin Proc 2015), interpolated between decades.
    public static func norm(age: Int, sex: BiologicalSex) -> Double {
        let ages: [Double] = [25, 35, 45, 55, 65, 75]
        let men: [Double] = [48.0, 42.4, 37.8, 32.6, 28.2, 24.4]
        let women: [Double] = [37.6, 30.9, 27.9, 24.2, 20.9, 18.3]
        let t = sex == .male ? men : women
        let a = min(75, max(25, Double(age)))
        for i in 0..<(ages.count - 1) where a <= ages[i + 1] {
            let f = (a - ages[i]) / (ages[i + 1] - ages[i])
            return t[i] + f * (t[i + 1] - t[i])
        }
        return t.last!
    }
}
