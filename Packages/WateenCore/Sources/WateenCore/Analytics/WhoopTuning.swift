import Foundation

// MARK: - Tuning to the person's own Whoop export
//
// Whoop doesn't publish its formulas, so Wateen's strain, recovery, sleep score
// and sleep need are shaped like Whoop's (see Recovery.swift and SleepScore.swift)
// and then tuned to the person's own Whoop export each time one is imported:
//   Strain     k and c in strain = k × ln(1 + TRIMP / c), fitted to Whoop's day and
//              activity strain against the band's TRIMP for the same hours.
//   Recovery   the weights of HRV, resting HR, sleep performance and breathing,
//              fitted to Whoop's recovery from Whoop's own HRV, resting HR, breathing
//              rate and sleep performance (so the band's sensor doesn't bias the fit).
//
// Need       the baseline: Whoop's need minus its debt and strain parts plus
//              the naps it took off, the median over the export's nights.
// Every fit is pulled toward the standard values and kept only when it reads closer to Whoop than they do, so a
// short or odd export can't make the numbers worse. A part with too little
// data keeps the standard values.

public struct WhoopTuning: Codable, Sendable, Equatable {
    // Strain = k × ln(1 + TRIMP / c), capped at 21.
    public var strainK = 3.1, strainC = 3.0
    // Recovery = RecoveryScore.curve(hrv × z(ln RMSSD) − rhr × z(resting HR) + sleep × (performance − 70) / 15 − breathing × z(breathing)).
    public var wHRV = RecoveryScore.wHRV, wRHR = RecoveryScore.wRHR, wSleep = RecoveryScore.wSleep, wBreathing = RecoveryScore.wBreathing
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
        [strainK, strainC, wHRV, wRHR, wSleep, wBreathing, wHours, wRegularity, wEfficiency, sleepBaseHours ?? 0, hoursFull ?? 1]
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

    public func strain(trimp t: Double) -> Double {
        strainK * log(1 + max(0, t) / strainC)
    }

    /// TRIMP for a strain (inverse of `strain`).
    public func trimp(forStrain s: Double) -> Double {
        strainC * (exp(max(0, s) / strainK) - 1)
    }

    /// Recovery before the 1-99 limits, from z-scores and sleep performance (0-100).
    public func recovery(hrvZ: Double, rhrZ: Double, sleepPerformance: Double, breathingZ: Double?) -> Double {
        RecoveryScore.curve(wHRV * hrvZ - wRHR * rhrZ + wSleep * (sleepPerformance - 70) / 15 - wBreathing * (breathingZ ?? 0))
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
    /// A Whoop day or activity next to the band's TRIMP for the same hours.
    public struct StrainPoint: Sendable { public let trimp: Double, whoop: Double
        public init(trimp: Double, whoop: Double) { self.trimp = trimp; self.whoop = whoop } }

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

    // Strain: a grid over k and c, at least 6 points.
    static func fitStrain(_ pts: [StrainPoint], into c: inout WhoopTuning) {
        let pts = pts.filter { $0.trimp > 0 && $0.whoop > 0 }
        guard pts.count >= 6 else { return }
        let start = c, s0 = WhoopTuning.standard
        func err(_ k: Double, _ cc: Double) -> Double {
            var m = start; m.strainK = k; m.strainC = cc
            return mean(pts.map { abs(min(21, m.strain(trimp: $0.trimp)) - $0.whoop) })
        }
        let before = err(c.strainK, c.strainC)
        var best = (e: Double.infinity, k: c.strainK, c: c.strainC)
        for k in stride(from: 1.5, through: 4.5, by: 0.05) {
            for cc in stride(from: 0.5, through: 12, by: 0.25) {
                // A gentle pull toward the standard curve.
                let e = err(k, cc) + 0.05 * (abs(k - s0.strainK) / s0.strainK + abs(cc - s0.strainC) / s0.strainC)
                if e < best.e { best = (e, k, cc) }
            }
        }
        let after = err(best.k, best.c)
        guard after < before - 0.05 else { c.strainErr = [before, before]; return }
        c.strainK = best.k; c.strainC = best.c
        c.strainPoints = pts.count; c.strainErr = [before, after]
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

    // Recovery: least squares pulled toward the standard weights (ridge), at least 8 mornings.
    static func fitRecovery(_ days: [WhoopDay], into c: inout WhoopTuning) {
        let rows = recoveryRows(days)
        guard rows.count >= 8 else { return }
        func err(_ m: WhoopTuning) -> Double {
            mean(rows.map { abs(min(99, max(1, m.recovery(hrvZ: $0.hrvZ, rhrZ: $0.rhrZ, sleepPerformance: $0.perf, breathingZ: $0.breathingZ))) - $0.y) })
        }
        let before = err(c)
        // blend(y) = h·hrvZ - r·rhrZ + s·(perf - 70)/15 - b·breathingZ (blend: the inverse of RecoveryScore.curve)
        let s0 = WhoopTuning.standard
        let prior = [s0.wHRV, s0.wRHR, s0.wSleep, s0.wBreathing]
        let lambda = 2.0
        var ata = [[Double]](repeating: [Double](repeating: 0, count: 4), count: 4)
        var atb = [Double](repeating: 0, count: 4)
        for r in rows {
            let v = [r.hrvZ, -r.rhrZ, (r.perf - 70) / 15, -(r.breathingZ ?? 0)]
            let t = RecoveryScore.blend(forScore: r.y)
            for i in 0..<4 { atb[i] += v[i] * t; for j in 0..<4 { ata[i][j] += v[i] * v[j] } }
        }
        for i in 0..<4 { ata[i][i] += lambda; atb[i] += lambda * prior[i] }
        guard let th = solve(ata, atb) else { return }
        var m = c
        m.wHRV = min(1, max(0.05, th[0]))
        m.wRHR = min(1, max(0, th[1]))
        m.wSleep = min(1.2, max(0.1, th[2]))
        m.wBreathing = min(1, max(0, th[3]))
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
        let sorted = bases.sorted()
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
