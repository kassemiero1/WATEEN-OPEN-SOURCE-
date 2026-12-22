import Foundation

// MARK: - Wateen Age and Pace of Aging (estimates)
//
// Same idea as WHOOP Age (WHOOP Healthspan white paper, 2025): each habit
// changes all-cause death risk by a hazard ratio (HR) taken from published
// studies, and risk turns into years with years = 10 x ln(HR), because risk
// rises about 10 % for each year of age. The comparison person meets the
// health guidelines (7+ h sleep, 150 min moderate activity, 8,000 steps...),
// like WHOOP, so both numbers can be compared during the membership.
//
// Hazard ratios used (per input, relative to the comparison person):
//  sleep hours   Cappuccio et al., Sleep 2010: short sleep HR 1.12. Applied
//                linearly below 7 h (1.12 at 5.5 h). No effect at 7-9 h or above.
//  regularity    Windred et al., Sleep 2024: most vs least regular ~1.3.
//                Spread over consistency 40-100 %, 70 % = neutral.
//  zones 1-3     Lee et al., Circulation 2022: moderate activity 150-300 min/wk
//                HR ~0.80, 300-600 ~0.72. Curve -0.40 x (1 - e^(-min/250)).
//  zones 4-5     Lee et al. 2022: vigorous 75-150 min/wk ~0.79, 150-300 ~0.72.
//                Curve -0.36 x (1 - e^(-min/100)), neutral at 20 min/wk.
//  strength      Momma et al., Br J Sports Med 2022: 30-60 min/wk HR ~0.83,
//                no extra benefit above 60. Neutral at 30 min/wk.
//  steps         Banach et al., Eur J Prev Cardiol 2023 / Paluch et al.,
//                Lancet Public Health 2022: ~15 % lower risk per 1,000 steps up
//                to 8,000 (neutral), then ~5 % per 1,000 to 12,000.
//  VO2 max       Kodama et al., JAMA 2009: HR 0.87 per 3.5 mL/kg/min (1 MET),
//                against the median for age and sex (FRIEND registry). Half
//                weight when VO2 is only the formula estimate, because that
//                estimate is itself made from resting HR and activity.
//  resting HR    Zhang et al., CMAJ 2016: HR 1.09 per 10 bpm. Neutral at 60
//                (men) / 64 (women), WHOOP's sleeping-RHR values.
//  lean mass     Srikanthan & Karlamangla, Am J Med 2014: highest vs lowest
//                muscle-mass quartile HR ~0.80; ~0.80 per 10 points of lean %.
//                Neutral at 80 % (men) / 67 % (women). Skipped when unknown.
//
// Overlap: habits travel together (fit people walk more and have lower RHR),
// so adding all HRs would count the same thing twice. Within a group the
// sum is divided by 1 + (n - 1) x rho, the usual correction for n equally
// correlated inputs. rho = 0.15 for the activity/fitness group, 0.2 for the
// sleep group (Wateen's assumption; WHOOP does this with member data).
//
// Pace of Aging: what Wateen Age would be in 6 months if the last 30 days
// were kept up, compared with now. 1.0x = one year per year. -1x to 3x.
// Not a medical test; links in these studies are associations, not proof.

public enum HealthspanInput: String, Codable, CaseIterable, Sendable {
    case sleepHours, sleepRegularity, zoneLow, zoneHigh, strength, steps, vo2max, restingHR, leanMass

    public var group: Int { self == .sleepHours || self == .sleepRegularity ? 0 : 1 }
    public var source: String {
        switch self {
        case .sleepHours: "Cappuccio et al., Sleep 2010"
        case .sleepRegularity: "Windred et al., Sleep 2024"
        case .zoneLow, .zoneHigh: "Lee et al., Circulation 2022"
        case .strength: "Momma et al., Br J Sports Med 2022"
        case .steps: "Paluch et al., Lancet Public Health 2022; Banach et al., Eur J Prev Cardiol 2023"
        case .vo2max: "Kodama et al., JAMA 2009"
        case .restingHR: "Zhang et al., CMAJ 2016"
        case .leanMass: "Srikanthan & Karlamangla, Am J Med 2014"
        }
    }
}

/// Averages over a window; the what-if sliders change these.
public struct HealthspanAverages: Codable, Hashable, Sendable {
    public var values: [HealthspanInput: Double]
    public var vo2FromFormulaOnly: Bool
    public var days: Int
    public init(values: [HealthspanInput: Double], vo2FromFormulaOnly: Bool = true, days: Int = 0) {
        self.values = values; self.vo2FromFormulaOnly = vo2FromFormulaOnly; self.days = days
    }
}

public struct AgeContribution: Codable, Hashable, Sendable, Identifiable {
    public var id: HealthspanInput { input }
    public var input: HealthspanInput
    public var value: Double
    /// The habit's target (the comparison person's value).
    public var target: Double
    /// Years added (+) or taken off (-), after the overlap correction.
    public var years: Double
}

public struct WateenAgeResult: Codable, Hashable, Sendable {
    public var chronological: Int
    public var age: Double
    public var range: Double
    public var contributions: [AgeContribution]
    public var days: Int
    public var pace: Double?
    public var gap: Double { age - Double(chronological) }
}

public enum PaceBand: String, Sendable { case reversing, slowing, steady, accelerated
    public init(_ pace: Double) {
        self = pace < 0 ? .reversing : pace < 0.9 ? .slowing : pace <= 1.1 ? .steady : .accelerated
    }
}

public enum WateenAge {
    public static let minDays = 21
    public static let minInputs = 4
    public static let paceMinDays = 60

    public static func target(_ i: HealthspanInput, sex: BiologicalSex, age: Int) -> Double {
        switch i {
        case .sleepHours: 7
        case .sleepRegularity: 70
        case .zoneLow: 150
        case .zoneHigh: 20
        case .strength: 30
        case .steps: 8000
        case .vo2max: VO2Max.norm(age: age, sex: sex)
        case .restingHR: sex == .male ? 60 : 64
        case .leanMass: sex == .male ? 80 : 67
        }
    }

    /// Raw years for one input, before the overlap correction.
    public static func rawYears(_ i: HealthspanInput, _ v: Double, sex: BiologicalSex, age: Int, vo2Half: Bool = false) -> Double {
        let t = target(i, sex: sex, age: age)
        switch i {
        case .sleepHours:
            return v >= 7 ? 0 : 10 * log(1.12) * (7 - max(4, v)) / 1.5
        case .sleepRegularity:
            return -10 * log(1.3) * (min(100, max(40, v)) - 70) / 30
        case .zoneLow:
            let f = { (m: Double) in -0.40 * (1 - exp(-min(m, 900) / 250)) }
            return 10 * (f(max(0, v)) - f(t))
        case .zoneHigh:
            let g = { (m: Double) in -0.36 * (1 - exp(-min(m, 500) / 100)) }
            return 10 * (g(max(0, v)) - g(t))
        case .strength:
            let h = { (m: Double) in log(0.83) * min(max(0, m), 60) / 60 }
            return 10 * (h(v) - h(t))
        case .steps:
            let below = (8000 - min(8000, max(2000, v))) / 1000 * -log(0.85)
            let above = (min(12000, max(8000, v)) - 8000) / 1000 * log(0.95)
            return 10 * (below + above)
        case .vo2max:
            let mets = min(5, max(-5, (v - t) / 3.5))
            return 10 * log(0.87) * mets * (vo2Half ? 0.5 : 1)
        case .restingHR:
            return 10 * log(1.09) * (min(100, max(40, v)) - t) / 10
        case .leanMass:
            return 10 * log(0.80) * min(15, max(-15, v - t)) / 10
        }
    }

    /// Wateen Age from window averages. nil if fewer than `minInputs` inputs.
    public static func score(_ a: HealthspanAverages, profile p: HealthspanProfile, vo2Error: Double = 5) -> WateenAgeResult? {
        let present = HealthspanInput.allCases.filter { a.values[$0] != nil }
        guard present.count >= minInputs else { return nil }
        let rho: [Double] = [0.2, 0.15]
        var out: [AgeContribution] = []
        var variance = 1.5 * 1.5
        for g in 0...1 {
            let inGroup = present.filter { $0.group == g }
            guard !inGroup.isEmpty else { continue }
            let factor = 1 / (1 + Double(inGroup.count - 1) * rho[g])
            for i in inGroup {
                let v = a.values[i]!
                let y = rawYears(i, v, sex: p.sex, age: p.age, vo2Half: a.vo2FromFormulaOnly) * factor
                out.append(AgeContribution(input: i, value: v, target: target(i, sex: p.sex, age: p.age), years: y))
                variance += pow(0.35 * y, 2)
                if i == .vo2max { variance += pow(10 * log(0.87) / 3.5 * vo2Error * factor * (a.vo2FromFormulaOnly ? 0.5 : 1), 2) }
            }
        }
        let gap = min(20, max(-15, out.reduce(0) { $0 + $1.years }))
        return WateenAgeResult(chronological: p.age, age: Double(p.age) + gap, range: variance.squareRoot(),
                               contributions: out.sorted { abs($0.years) > abs($1.years) }, days: a.days, pace: nil)
    }

    /// Averages over the `window` days before `asOf`.
    public static func averages(_ days: [HealthspanDay], asOf: Date, window: Int, profile p: HealthspanProfile,
                                vo2: VO2Estimate?, calendar: Calendar = .current) -> HealthspanAverages {
        let from = calendar.date(byAdding: .day, value: -window, to: asOf)!
        let rows = days.filter { $0.day > from && $0.day <= asOf }
        func mean(_ v: [Double], min n: Int = 5) -> Double? { v.count >= n ? v.reduce(0, +) / Double(v.count) : nil }
        var v: [HealthspanInput: Double] = [:]
        v[.sleepHours] = mean(rows.compactMap(\.sleepHours))
        v[.sleepRegularity] = mean(rows.compactMap(\.whoopConsistency)) ?? regularity(rows, calendar: calendar)
        let zoneRows = rows.filter { $0.zoneLowMin != nil || $0.zoneHighMin != nil }
        if zoneRows.count >= 7 {
            v[.zoneLow] = zoneRows.reduce(0) { $0 + ($1.zoneLowMin ?? 0) } / Double(zoneRows.count) * 7
            v[.zoneHigh] = zoneRows.reduce(0) { $0 + ($1.zoneHighMin ?? 0) } / Double(zoneRows.count) * 7
        }
        let strengthRows = rows.compactMap(\.strengthMin)
        if strengthRows.count >= 7 { v[.strength] = strengthRows.reduce(0, +) / Double(strengthRows.count) * 7 }
        v[.steps] = mean(rows.compactMap(\.steps))
        v[.restingHR] = mean(rows.compactMap(\.restingHR))
        if let e = vo2 { v[.vo2max] = e.value }
        if let l = p.leanMassPct { v[.leanMass] = l }
        let withData = Set(rows.filter { $0.sleepHours != nil || $0.restingHR != nil || $0.steps != nil || $0.zoneLowMin != nil }.map { calendar.startOfDay(for: $0.day) })
        return HealthspanAverages(values: v, vo2FromFormulaOnly: vo2.map { $0.uth == nil && !$0.calibrated } ?? true, days: withData.count)
    }

    /// Sleep regularity 0-100 from bed and wake times: 100 minus 0.8 x the
    /// average minutes each night's times sit away from the usual (median).
    public static func regularity(_ rows: [HealthspanDay], calendar: Calendar = .current) -> Double? {
        func minutes(_ d: Date, onset: Bool) -> Double {
            let c = calendar.dateComponents([.hour, .minute], from: d)
            var m = Double(c.hour! * 60 + c.minute!)
            if onset && m > 12 * 60 { m -= 24 * 60 }   // 23:30 -> -30, so midnight doesn't split nights
            return m
        }
        let pairs = rows.compactMap { r -> (Double, Double)? in
            guard let o = r.sleepOnset, let w = r.wake else { return nil }
            return (minutes(o, onset: true), minutes(w, onset: false))
        }
        guard pairs.count >= 5 else { return nil }
        let mo = VO2Max.median(pairs.map(\.0))!, mw = VO2Max.median(pairs.map(\.1))!
        let dev = pairs.reduce(0) { $0 + abs($1.0 - mo) + abs($1.1 - mw) } / Double(pairs.count * 2)
        return min(100, max(0, 100 - 0.8 * dev))
    }

    /// Full result: 6-month Wateen Age plus Pace of Aging when there's enough history.
    public static func compute(days: [HealthspanDay], profile p: HealthspanProfile, asOf: Date,
                               refs: [VO2Reference] = [], calendar: Calendar = .current) -> (age: WateenAgeResult?, vo2: VO2Estimate?) {
        let vo2 = VO2Max.estimate(profile: p, days: days, asOf: asOf, refs: refs, calendar: calendar)
        let long = averages(days, asOf: asOf, window: 180, profile: p, vo2: vo2, calendar: calendar)
        guard long.days >= minDays, var res = score(long, profile: p, vo2Error: vo2?.error ?? 5) else { return (nil, vo2) }
        let short = averages(days, asOf: asOf, window: 30, profile: p, vo2: vo2, calendar: calendar)
        if long.days >= paceMinDays, short.days >= minDays, let s = score(short, profile: p, vo2Error: vo2?.error ?? 5) {
            res.pace = min(3, max(-1, 1 + (s.gap - res.gap) / 0.5))
        }
        return (res, vo2)
    }
}
