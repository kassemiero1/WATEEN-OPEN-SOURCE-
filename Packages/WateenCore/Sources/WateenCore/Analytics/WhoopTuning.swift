import Foundation

// MARK: - Tuning to the person's own Whoop export
//
// Whoop doesn't publish its formulas, so Wateen's strain, recovery, sleep score
// and sleep need are shaped like Whoop's (see Recovery.swift and SleepScore.swift)
// and then tuned to the person's own Whoop export each time one is imported:
//   Strain     the start and rise of the curve (see strain(load:)), fitted to Whoop's day and
//              activity strain against the band's load for the same hours.
//   Recovery   the weights of HRV, resting HR, sleep performance and breathing,
//              fitted to Whoop's recovery from Whoop's own HRV, resting HR, breathing
//              rate and sleep performance (so the band's sensor doesn't bias the fit).
//
// Need       the baseline: Whoop's need minus its debt and strain parts plus
//              the naps it took off, the median over the export's last 5 nights.
// Every fit is pulled toward the standard values and kept only when it reads closer to Whoop than they do, so a
// short or odd export can't make the numbers worse. A part with too little
// data keeps the standard values.

public struct WhoopTuning: Codable, Sendable, Equatable {
    public var strainStart: Double?, strainRise: Double?
    // Kept so saved tunings still load;
    // nothing reads them.
    public var strainK = 3.1, strainC = 3.0
    // Recovery = RecoveryScore.curve(hrv × z(ln RMSSD) − rhr × z(resting HR) + sleep × (performance − 70) / 15 − breathing × z(breathing)).
    public var wHRV = RecoveryScore.wHRV, wRHR = RecoveryScore.wRHR, wSleep = RecoveryScore.wSleep, wBreathing = RecoveryScore.wBreathing
    /// The recovery curve's middle, which sets a normal day's score. nil: the standard one.
    public var recoveryMiddle: Double?
    // Kept so saved tunings still load; the score no
    // longer reads them (see sleepScore).
    public var wHours = 0.78, wRegularity = 0.0, wEfficiency = 0.0
    public var hoursFull: Double? = 0.76
    /// Baseline sleep need fitted from the export, in hours (nil: not fitted).
    public var sleepBaseHours: Double?
    /// Whoop's breathing rate minus the band's on the same nights, the median (nil: not
    /// fitted, the standard is used), and how many nights it came from.
    public var breathingFit: Double?
    public var breathingPairs: Int?

    /// How many Whoop days or activities each part was fitted on (0: standard values).
    public var strainPoints = 0, recoveryPoints = 0, sleepPoints = 0, needPoints = 0
    /// Average distance from Whoop before and after tuning, for the record ([before, after]).
    public var strainErr: [Double] = [], recoveryErr: [Double] = [], sleepErr: [Double] = []
    public var fittedAt: Date?

    public init() {}

    public static let standard = WhoopTuning()

    public static func == (a: WhoopTuning, b: WhoopTuning) -> Bool { a.fingerprint == b.fingerprint }

    /// Short text that changes whenever the numbers do (for caches and "worked out again" checks).
    public var fingerprint: String {
        [curveStart, curveRise, wHRV, wRHR, wSleep, wBreathing, wHours, wRegularity, wEfficiency, sleepBaseHours ?? 0, hoursFull ?? 1, middle]
            .map { String(format: "%.4f", $0) }.joined(separator: ",")
    }

    private static let lock = NSLock()
    private static var active = WhoopTuning.standard
    /// The tuning every score uses (standard until the app sets the person's own).
    public static var current: WhoopTuning {
        get { lock.lock(); defer { lock.unlock() }; return active }
        set { lock.lock(); active = newValue; lock.unlock() }
    }

    /// Whoop's breathing rate minus the band's, added to what Wateen shows.
    /// A fit from the person's own export still overrides it.
    public static let standardBreathingOffset = 0.0
    public var breathingOffset: Double { breathingFit ?? Self.standardBreathingOffset }

    // MARK: The formulas

    /// The standard curve. Its shape is
    /// the one the open-source whoop-formulas project fitted to another WHOOP member.
    public static let standardStart = 3.39, standardRise = 5.46, strainGrain = 0.027
    /// The lightest load WHOOP gave a strain for in that data (4.2). Under it the curve is a
    /// power that starts at 0 and joins with the same value and slope: an assumption, since
    /// nothing lighter has been compared with WHOOP yet.
    public static let lightestLoad = 5.42
    var curveStart: Double { strainStart ?? Self.standardStart }
    var curveRise: Double { strainRise ?? Self.standardRise }

    private func curve(_ load: Double) -> Double { curveStart + curveRise * log(1 + Self.strainGrain * load) }
    /// The curve at the lightest load, and the power that leads up to it.
    private var foot: (strain: Double, power: Double) {
        let l = Self.lightestLoad, s = curve(l)
        return (s, l * curveRise * Self.strainGrain / (1 + Self.strainGrain * l) / s)
    }

    public func strain(load: Double) -> Double {
        guard load > 0 else { return 0 }
        if load >= Self.lightestLoad { return curve(load) }
        let f = foot
        return f.strain * pow(load / Self.lightestLoad, f.power)
    }

    /// The load for a strain (inverse of `strain(load:)`).
    public func load(forStrain s: Double) -> Double {
        guard s > 0 else { return 0 }
        let f = foot
        if s >= f.strain { return (exp((s - curveStart) / curveRise) - 1) / Self.strainGrain }
        return Self.lightestLoad * pow(s / f.strain, 1 / f.power)
    }

    var middle: Double { recoveryMiddle ?? RecoveryScore.curveMiddle }

    /// Recovery before the 1-99 limits, from z-scores and sleep performance (0-100).
    public func recovery(hrvZ: Double, rhrZ: Double, sleepPerformance: Double, breathingZ: Double?) -> Double {
        RecoveryScore.curve(wHRV * hrvZ - wRHR * rhrZ + wSleep * (sleepPerformance - 70) / 15 - wBreathing * (breathingZ ?? 0),
                            middle: middle)
    }

    /// Sleep performance (0-100) from hours vs. need, consistency and efficiency (each 0-100):
    /// The S-curve rises steeply through half the need
    /// and flattens near three quarters, as Whoop's does; regular sleep times and little time
    /// awake in bed add a little. Shape and numbers from the open-source whoop-formulas project
    /// (github.com/majcheradam/whoop-formulas, MIT licence; fitted there to one Whoop member's
    /// 2025-26 export). With no earlier night there is no consistency: a middling value stands in.
    public func sleepScore(hours h: Double, regularity r: Double?, efficiency e: Double) -> Double {
        let share = min(1, max(0, h / 100))
        let curve = 71 / (1 + exp(-8.35 * (share - 0.449)))
        return min(100, max(0, curve + 0.19 * (r ?? 45) + 0.37 * min(100, max(0, e)) - 33.8))
    }
}

// MARK: - Fitting

public enum WhoopTuningFit {
    /// A Whoop day or activity next to the band's load for the same hours.
    public struct StrainPoint: Sendable { public let load: Double, whoop: Double
        public init(load: Double, whoop: Double) { self.load = load; self.whoop = whoop } }

    /// Everything that can be fitted: `strain` comes from the band's records (the app
    /// works it out); the rest is in the export.
    public static func fit(days: [WhoopDay], naps: [WhoopNap], strain: [StrainPoint], from start: WhoopTuning = .standard) -> WhoopTuning {
        var c = start
        fitStrain(strain, into: &c)
        fitRecovery(days, into: &c)
        fitSleepScore(days, into: &c)
        fitNeed(days, naps: naps, into: &c)
        return c
    }

    static func mean(_ x: [Double]) -> Double { x.isEmpty ? 0 : x.reduce(0, +) / Double(x.count) }

    /// Whoop's breathing rate minus the band's for the same nights: the median, to 0.05,
    /// within ±1.5. nil under 3 nights (the standard offset stays).
    public static func breathingOffset(band: [Double], whoop: [Double]) -> Double? {
        let gaps = zip(band, whoop).map { $1 - $0 }.filter(\.isFinite).sorted()
        guard gaps.count >= 3 else { return nil }
        let mid = gaps.count / 2
        let median = gaps.count % 2 == 1 ? gaps[mid] : (gaps[mid - 1] + gaps[mid]) / 2
        return min(1.5, max(-1.5, (median * 20).rounded() / 20))
    }

    // Strain: the curve's start and rise by least squares, pulled toward the standard ones, at least 6 points.
    static func fitStrain(_ pts: [StrainPoint], into c: inout WhoopTuning) {
        let pts = pts.filter { $0.load >= WhoopTuning.lightestLoad && $0.whoop > 0 }
        guard pts.count >= 6 else { return }
        func err(_ m: WhoopTuning) -> Double { mean(pts.map { abs(min(21, m.strain(load: $0.load)) - $0.whoop) }) }
        let before = err(c)
        let lambda = 1.0
        var ata = [[lambda, 0], [0, lambda]], atb = [lambda * WhoopTuning.standardStart, lambda * WhoopTuning.standardRise]
        for p in pts {
            let v = [1, log(1 + WhoopTuning.strainGrain * p.load)]
            for i in 0..<2 { atb[i] += v[i] * p.whoop; for j in 0..<2 { ata[i][j] += v[i] * v[j] } }
        }
        guard let th = solve(ata, atb) else { return }
        var m = c
        m.strainStart = min(7, max(1, th[0])); m.strainRise = min(9, max(3, th[1]))
        let after = err(m)
        guard after < before - 0.05 else { c.strainErr = [before, before]; return }
        m.strainPoints = pts.count; m.strainErr = [before, after]
        c = m
    }

    /// Rows for recovery: Whoop's own HRV, resting HR and breathing as z-scores against the
    /// 30 days before (3+, with the app's SD floors), and its sleep performance.
    static func recoveryRows(_ days: [WhoopDay]) -> [(hrvZ: Double, rhrZ: Double, perf: Double, breathingZ: Double?, y: Double)] {
        let d = days.sorted { $0.cycleStart < $1.cycleStart }
        func z(_ v: Double, _ prior: [Double], floor: Double) -> Double? {
            guard prior.count >= 3 else { return nil }
            let m = mean(prior)
            let sd = sqrt(prior.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(prior.count - 1))
            return (v - m) / max(sd, floor)
        }
        var rows: [(Double, Double, Double, Double?, Double)] = []
        for i in d.indices {
            guard let y = d[i].recovery, let hrv = d[i].hrv, hrv > 0, let rhr = d[i].restingHR, let perf = d[i].sleepPerformance else { continue }
            let prior = d[max(0, i - 30)..<i]
            guard let hz = z(log(hrv), prior.compactMap(\.hrv).filter { $0 > 0 }.map { log($0) }, floor: RecoveryScore.floorLnRMSSD),
                  let rz = z(rhr, prior.compactMap(\.restingHR), floor: RecoveryScore.floorRHR) else { continue }
            let bz = d[i].respiratoryRate.flatMap { z($0, prior.compactMap(\.respiratoryRate), floor: RecoveryScore.floorBreathing) }
            rows.append((hz, rz, perf, bz, y))
        }
        return rows.map { (hrvZ: $0.0, rhrZ: $0.1, perf: $0.2, breathingZ: $0.3, y: $0.4) }
    }

    // Recovery: least squares pulled toward the standard numbers (ridge), at least 8 mornings.
    //
    static func fitRecovery(_ days: [WhoopDay], into c: inout WhoopTuning) {
        let rows = recoveryRows(days)
        guard rows.count >= 8 else { return }
        func err(_ m: WhoopTuning) -> Double {
            mean(rows.map { abs(min(99, max(1, m.recovery(hrvZ: $0.hrvZ, rhrZ: $0.rhrZ, sleepPerformance: $0.perf, breathingZ: $0.breathingZ))) - $0.y) })
        }
        let before = err(c)
        // log(y / (100 - y)) = middle + slope × blend, blend = h·hrvZ - r·rhrZ + s·(perf - 70)/15 - b·breathingZ
        let s0 = WhoopTuning.standard
        let slope = RecoveryScore.curveSlope
        let prior = [RecoveryScore.curveMiddle, slope * s0.wHRV, slope * s0.wRHR, slope * s0.wSleep, slope * s0.wBreathing]
        let hold = [2.0, 10, 10, 10, 10]
        var ata = [[Double]](repeating: [Double](repeating: 0, count: 5), count: 5)
        var atb = [Double](repeating: 0, count: 5)
        for r in rows {
            let v = [1, r.hrvZ, -r.rhrZ, (r.perf - 70) / 15, -(r.breathingZ ?? 0)]
            let t = RecoveryScore.curveMiddle + slope * RecoveryScore.blend(forScore: r.y)
            for i in 0..<5 { atb[i] += v[i] * t; for j in 0..<5 { ata[i][j] += v[i] * v[j] } }
        }
        for i in 0..<5 { ata[i][i] += hold[i]; atb[i] += hold[i] * prior[i] }
        guard let th = solve(ata, atb) else { return }
        var m = c
        m.recoveryMiddle = min(1.5, max(-0.8, th[0]))
        m.wHRV = min(1, max(0.05, th[1] / slope))
        m.wRHR = min(1, max(0, th[2] / slope))
        m.wSleep = min(1.2, max(0.1, th[3] / slope))
        m.wBreathing = min(1, max(0, th[4] / slope))
        let after = err(m)
        guard after < before - 0.1 else { c.recoveryErr = [before, before]; return }
        m.recoveryPoints = rows.count; m.recoveryErr = [before, after]
        c = m
    }

    // Sleep score: not fitted; how far the shape reads
    // from Whoop on the export's own parts is kept for the record.
    static func fitSleepScore(_ days: [WhoopDay], into c: inout WhoopTuning) {
        let rows: [(h: Double, r: Double, e: Double, y: Double)] = days.compactMap { d in
            guard let y = d.sleepPerformance, let asleep = d.asleepMin, let need = d.sleepNeedMin, need > 0,
                  let eff = d.efficiency, let r = d.sleepConsistency else { return nil }
            return (min(100, asleep / need * 100), r, eff <= 1 ? eff * 100 : eff, y)
        }
        guard !rows.isEmpty else { return }
        let e = mean(rows.map { abs(c.sleepScore(hours: $0.h, regularity: $0.r, efficiency: $0.e) - $0.y) })
        c.sleepPoints = rows.count; c.sleepErr = [e, e]
    }

    // Need: baseline = need − debt − strain part + naps since the night before, median of 3+ nights.
    static func fitNeed(_ days: [WhoopDay], naps: [WhoopNap], into c: inout WhoopTuning) {
        let d = days.sorted { $0.cycleStart < $1.cycleStart }
        var bases: [Double] = []
        for i in d.indices.dropFirst() {
            guard let need = d[i].sleepNeedMin, let debt = d[i].sleepDebtMin, let onset = d[i].sleepOnset,
                  d[i].cycleStart.timeIntervalSince(d[i - 1].cycleStart) < 36 * 3600 else { continue }
            let strainPart = d[i - 1].strain.map { SleepNeed.strainHours($0) * 60 } ?? 0
            let since = d[i - 1].wakeOnset ?? onset.addingTimeInterval(-16 * 3600)
            let napped = naps.filter { $0.onset > since && $0.onset < onset }.compactMap(\.asleepMin).reduce(0, +)
            bases.append(need - debt - strainPart + napped)
        }
        guard bases.count >= 3 else { return }
        // The last 5: WHOOP moves a member's baseline, and a median over every night kept the old one.
        let sorted = bases.suffix(5).sorted()
        let median = sorted.count % 2 == 1 ? sorted[sorted.count / 2] : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        c.sleepBaseHours = (min(10, max(6, median / 60)) * 60).rounded() / 60
        c.needPoints = bases.count
    }

    /// Gaussian elimination with partial pivoting.
    static func solve(_ a: [[Double]], _ b: [Double]) -> [Double]? {
        var m = a, v = b
        let n = v.count
        for col in 0..<n {
            guard let p = (col..<n).max(by: { abs(m[$0][col]) < abs(m[$1][col]) }), abs(m[p][col]) > 1e-12 else { return nil }
            m.swapAt(col, p); v.swapAt(col, p)
            for r in (col + 1)..<n {
                let f = m[r][col] / m[col][col]
                for k in col..<n { m[r][k] -= f * m[col][k] }
                v[r] -= f * v[col]
            }
        }
        var x = [Double](repeating: 0, count: n)
        for r in stride(from: n - 1, through: 0, by: -1) {
            x[r] = (v[r] - ((r + 1)..<n).reduce(0) { $0 + m[r][$1] * x[$1] }) / m[r][r]
        }
        return x
    }
}
