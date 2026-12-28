import Foundation

// MARK: - Baselines, recovery and strain (estimates)
//
// Baseline: mean and SD of the last up to 30 nights (needs 3+). HRV is
// compared on ln(RMSSD), the usual way to normalise it (Plews et al. 2013).
//
// Recovery (1-99): Whoop's four published inputs (HRV, resting HR, sleep
// performance, respiratory rate; Whoop podcast 84 "Recovery update"), each
// against your own baseline, blended as z-scores in the spirit of the
// HRV-guided training literature (Kiviniemi 2007, Plews 2013):
//   z = 0.30 z(lnRMSSD) - 0.30 z(resting HR) - 0.30 z(breathing)
//       + 0.50 (sleep performance - 70) / 15
//   recovery = clamp(100 / (1 + e^-(0.35 + 0.9 z)), 1, 99)
// (an S-curve; was 55 + 20 z, see RecoveryScore.curve).
// SD floors: ln RMSSD 0.15, resting HR 2 bpm, breathing 0.3 /min.
// Without a breathing rate (older nights) that term drops out.
// The four weights are WhoopTuning.current's: these by default, retuned to
// each Whoop export the person imports (see WhoopTuning).
// Max HR and
// zones come from HeartZones (Karvonen; the user's max HR, else Tanaka).

public struct Baseline: Sendable, Equatable {
    public let nights: Int
    /// Good nights with HRV, and with resting heart rate (each needs 3).
    public let hrvNights: Int
    public let rhrNights: Int
    public let lnRMSSD: (mean: Double, sd: Double)?
    public let restingHR: (mean: Double, sd: Double)?
    /// Breaths per minute while asleep (needs 3 nights with it).
    public let respiratoryRate: (mean: Double, sd: Double)?
    /// Usual resting HR for strain, zones, calories, stress and activities (see SleepNight.effortRestHR).
    public let effortRestingHR: Double?
    public let skinTemp: Double?

    /// Every part: by the count alone, a baseline of 30 nights never looked new.
    public static func == (a: Baseline, b: Baseline) -> Bool {
        func same(_ x: (mean: Double, sd: Double)?, _ y: (mean: Double, sd: Double)?) -> Bool { x?.mean == y?.mean && x?.sd == y?.sd }
        return a.nights == b.nights && a.hrvNights == b.hrvNights && a.rhrNights == b.rhrNights
            && same(a.lnRMSSD, b.lnRMSSD) && same(a.restingHR, b.restingHR) && same(a.respiratoryRate, b.respiratoryRate)
            && a.effortRestingHR == b.effortRestingHR && a.skinTemp == b.skinTemp
    }

    public init(history: [SleepNight]) {
        let recent = Array(history.filter { !$0.lowQuality }.suffix(30))
        nights = recent.count
        let ln = recent.compactMap(\.rmssd).filter { $0 > 0 }.map { log($0) }
        let rhr = recent.compactMap(\.restingHR)
        hrvNights = ln.count
        rhrNights = rhr.count
        func pair(_ x: [Double]) -> (Double, Double)? {
            guard x.count >= 3, let m = Stats.mean(x), let s = Stats.sd(x) else { return nil }
            return (m, max(s, 0.01))
        }
        // SD floor 0.10 (was 0.05): with only 4-6 nights the SD can come out
        // tiny, and a normal 10 % HRV dip then read as a crash. Day-to-day SD of ln RMSSD is usually
        // 0.1 or more (Plews et al. 2012).
        lnRMSSD = pair(ln).map { (mean: $0.0, sd: max($0.1, RecoveryScore.floorLnRMSSD)) }
        // SD floor (was 1 bpm): a 4-5 night baseline can have an SD near 1,
        // so a 5 bpm rise cost 12 points.
        restingHR = pair(rhr).map { (mean: $0.0, sd: max($0.1, RecoveryScore.floorRHR)) }
        respiratoryRate = pair(recent.compactMap(\.respiratoryRate)).map { (mean: $0.0, sd: max($0.1, RecoveryScore.floorBreathing)) }
        let effort = recent.compactMap(\.effortRestHR)
        effortRestingHR = effort.count >= 3 ? Stats.mean(effort) : nil
        // Like HRV and resting HR, a temperature baseline needs 3 nights: with
        // one night the change read 0.0°. Live-only nights
        // carry no band temperature, so they don't count.
        let temps = recent.filter { $0.liveOnly != true }.compactMap(\.skinTemp)
        skinTemp = temps.count >= 3 ? Stats.mean(temps) : nil
    }

    public var isReady: Bool { lnRMSSD != nil && restingHR != nil }
}

// Saved with the last numbers, so Home opens on them (LastInsights in the app).
extension Baseline: Codable {
    private struct Usual: Codable { let mean, sd: Double }
    private enum Key: String, CodingKey { case nights, hrvNights, rhrNights, lnRMSSD, restingHR, respiratoryRate, effortRestingHR, skinTemp }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        func usual(_ k: Key) throws -> (mean: Double, sd: Double)? {
            try c.decodeIfPresent(Usual.self, forKey: k).map { (mean: $0.mean, sd: $0.sd) }
        }
        nights = try c.decode(Int.self, forKey: .nights)
        hrvNights = try c.decode(Int.self, forKey: .hrvNights)
        rhrNights = try c.decode(Int.self, forKey: .rhrNights)
        lnRMSSD = try usual(.lnRMSSD)
        restingHR = try usual(.restingHR)
        respiratoryRate = try usual(.respiratoryRate)
        effortRestingHR = try c.decodeIfPresent(Double.self, forKey: .effortRestingHR)
        skinTemp = try c.decodeIfPresent(Double.self, forKey: .skinTemp)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(nights, forKey: .nights)
        try c.encode(hrvNights, forKey: .hrvNights)
        try c.encode(rhrNights, forKey: .rhrNights)
        try c.encodeIfPresent(lnRMSSD.map { Usual(mean: $0.mean, sd: $0.sd) }, forKey: .lnRMSSD)
        try c.encodeIfPresent(restingHR.map { Usual(mean: $0.mean, sd: $0.sd) }, forKey: .restingHR)
        try c.encodeIfPresent(respiratoryRate.map { Usual(mean: $0.mean, sd: $0.sd) }, forKey: .respiratoryRate)
        try c.encodeIfPresent(effortRestingHR, forKey: .effortRestingHR)
        try c.encodeIfPresent(skinTemp, forKey: .skinTemp)
    }
}

extension RecoveryScore: Codable {
    private enum Key: String, CodingKey { case score, hrvZ, rhrZ, breathingZ, sleepScore, sleepPerformance, tempDelta, weights, ownScore, blend, middle }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        score = try c.decode(Int.self, forKey: .score)
        hrvZ = try c.decode(Double.self, forKey: .hrvZ)
        rhrZ = try c.decode(Double.self, forKey: .rhrZ)
        breathingZ = try c.decodeIfPresent(Double.self, forKey: .breathingZ)
        sleepScore = try c.decode(Double.self, forKey: .sleepScore)
        sleepPerformance = try c.decode(Double.self, forKey: .sleepPerformance)
        tempDelta = try c.decodeIfPresent(Double.self, forKey: .tempDelta)
        let w = try c.decode([Double].self, forKey: .weights)
        guard w.count == 4 else { throw DecodingError.dataCorruptedError(forKey: .weights, in: c, debugDescription: "4 weights") }
        weights = (hrv: w[0], rhr: w[1], sleep: w[2], breathing: w[3])
        ownScore = try c.decode(Int.self, forKey: .ownScore)
        blend = try c.decode(Double.self, forKey: .blend)
        middle = try c.decodeIfPresent(Double.self, forKey: .middle) ?? Self.curveMiddle
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(score, forKey: .score)
        try c.encode(hrvZ, forKey: .hrvZ)
        try c.encode(rhrZ, forKey: .rhrZ)
        try c.encodeIfPresent(breathingZ, forKey: .breathingZ)
        try c.encode(sleepScore, forKey: .sleepScore)
        try c.encode(sleepPerformance, forKey: .sleepPerformance)
        try c.encodeIfPresent(tempDelta, forKey: .tempDelta)
        try c.encode([weights.hrv, weights.rhr, weights.sleep, weights.breathing], forKey: .weights)
        try c.encode(ownScore, forKey: .ownScore)
        try c.encode(blend, forKey: .blend)
        try c.encode(middle, forKey: .middle)
    }
}

public struct RecoveryScore: Sendable, Equatable {
    public private(set) var score: Int
    public let hrvZ: Double
    public let rhrZ: Double
    /// Breathing rate vs baseline in SDs (nil without a breathing baseline).
    public let breathingZ: Double?
    /// Sleep performance on the recovery scale: (performance - 70) / 15.
    public let sleepScore: Double
    /// The sleep performance (0-100) that went in.
    public let sleepPerformance: Double
    /// Skin temperature vs baseline, °C.
    public let tempDelta: Double?
    /// Points from each part; the weights are WhoopTuning.current's (tuned to the person's Whoop export).
    /// The weights this score used (WhoopTuning.current's when it was made), so the drivers add up.
    let weights: (hrv: Double, rhr: Double, sleep: Double, breathing: Double)
    /// Wateen's own score, before any bake-off method replaced it.
    public let ownScore: Int
    /// The weighted sum of the parts that `curve` turns into the score.
    let blend: Double
    /// The curve's middle this score used (WhoopTuning.current's when it was made).
    let middle: Double

    /// - Parameters:
    ///   - previous: earlier nights, for sleep consistency (the last 4 days count).
    ///   - naps: recent naps (they count as sleep for consistency).
    public init?(night: SleepNight, baseline: Baseline, sleepNeedHours: Double,
                 previous: [SleepNight] = [], naps: [Nap] = []) {
        guard !night.lowQuality, let h = baseline.lnRMSSD, let r = baseline.restingHR,
              let rmssd = night.rmssd, rmssd > 0, let rhr = night.restingHR else { return nil }
        hrvZ = (log(rmssd) - h.mean) / h.sd
        rhrZ = (rhr - r.mean) / r.sd
        breathingZ = night.respiratoryRate.flatMap { v in baseline.respiratoryRate.map { (v - $0.mean) / $0.sd } }
        let perf = SleepScore(night: night, previous: previous.filter { $0.outOfBed <= night.inBed }, needHours: sleepNeedHours, naps: naps)
        sleepPerformance = perf.score.map(Double.init) ?? min(100, night.asleepMinutes / 60 / sleepNeedHours * 100)
        sleepScore = (sleepPerformance - 70) / 15
        let t = WhoopTuning.current
        weights = (t.wHRV, t.wRHR, t.wSleep, t.wBreathing)
        let z = weights.hrv * hrvZ - weights.rhr * rhrZ + weights.sleep * sleepScore - weights.breathing * (breathingZ ?? 0)
        blend = z
        middle = t.middle
        score = Int(min(99, max(1, Self.curve(z, middle: t.middle).rounded())))
        ownScore = score
        tempDelta = night.skinTemp.flatMap { t in baseline.skinTemp.map { t - $0 } }
    }

    /// The same drivers with another method's score (bake-off).
    public func overriding(score s: Int) -> RecoveryScore {
        var c = self; c.score = min(99, max(1, s)); return c
    }

    /// What moved the score, in points around a normal day's `neutral` (Wateen's own method).
    /// The points add up to the score less the curve's middle (before the 1-99 limits).
    public struct Driver: Sendable, Equatable, Identifiable {
        public enum Kind: String, Sendable { case hrv, restingHR, sleep }
        public let kind: Kind
        /// Points added to (or taken from) the score.
        public let points: Double
        /// Standard deviations from the personal baseline (sleep: (performance - 70) / 15).
        public let z: Double
        public var id: String { kind.rawValue }
    }

    /// A normal day's score: the curve's middle, 100 / (1 + e^-0.35) = 58.7 before any tuning.
    public var neutral: Int { Int(Self.curve(0, middle: middle).rounded()) }

    /// The score for a blend of the parts. An S-curve, steeper in the middle than the old
    /// straight line 55 + 20 z and flatter near 1 and 99.
    public static func curve(_ blend: Double, middle: Double = curveMiddle) -> Double {
        100 / (1 + exp(-(middle + curveSlope * blend)))
    }
    public static let curveMiddle = 0.35, curveSlope = 0.9

    /// The blend that gives a score (inverse of `curve`; the score is held within 2-98).
    public static func blend(forScore y: Double) -> Double {
        let p = min(98, max(2, y)) / 100
        return (log(p / (1 - p)) - curveMiddle) / curveSlope
    }
    /// Standard weights of HRV, resting HR, sleep performance and breathing (see the note at the top;
    /// scores use WhoopTuning.current's, which start as these).
    public static let wHRV = 0.30, wRHR = 0.30, wSleep = 0.50, wBreathing = 0.30
    /// Baseline SD floors: ln RMSSD, resting HR (bpm), breathing (/min).
    public static let floorLnRMSSD = 0.15, floorRHR = 2.0, floorBreathing = 0.3

    /// HRV, resting HR and sleep. Breathing is apart (breathingPoints) so the
    /// app's three driver rows stay as they are; drivers + breathingPoints
    /// add up to the score less the curve's middle. Each part's share of the
    /// curve's move is its share of the blend.
    public var drivers: [Driver] {
        [Driver(kind: .hrv, points: pointsPerUnit * weights.hrv * hrvZ, z: hrvZ),
         Driver(kind: .restingHR, points: -pointsPerUnit * weights.rhr * rhrZ, z: rhrZ),
         Driver(kind: .sleep, points: pointsPerUnit * weights.sleep * sleepScore, z: sleepScore)]
    }

    /// Points from breathing rate vs baseline (faster than usual takes points off); nil without a baseline.
    public var breathingPoints: Double? { breathingZ.map { -pointsPerUnit * weights.breathing * $0 } }

    /// Points for one unit of the blend: the curve's move from its middle over the blend
    /// (its slope there, about 21.8, when the blend is about 0).
    private var pointsPerUnit: Double {
        let mid = Self.curve(0, middle: middle) / 100
        return abs(blend) < 1e-6 ? 100 * Self.curveSlope * mid * (1 - mid) : Self.curve(blend, middle: middle) / blend - 100 * mid / blend
    }

    /// True when the shown score is Wateen's own method (so the drivers explain it exactly).
    public var isOwnMethod: Bool { score == ownScore }

    public enum Level: String, Sendable { case low, medium, high }
    public var level: Level { score >= 67 ? .high : score >= 34 ? .medium : .low }

    public static func == (a: RecoveryScore, b: RecoveryScore) -> Bool {
        a.score == b.score && a.ownScore == b.ownScore && a.hrvZ == b.hrvZ && a.rhrZ == b.rhrZ
            && a.breathingZ == b.breathingZ && a.sleepPerformance == b.sleepPerformance && a.tempDelta == b.tempDelta
    }
}

public struct StrainScore: Sendable, Equatable, Codable {
    public private(set) var strain: Double
    /// Banister TRIMP over 25 % of reserve: what an activity needs to count (WorkoutDetector).
    public let trimp: Double
    public let load: Double?
    /// Minutes in zones 1-5 (50-60 ... 90-100 % of heart-rate reserve, or the user's manual zones).
    public let zoneMinutes: [Double]
    public let maxHR: Double
    public let zones: HeartZones
    /// Strain for a load: WhoopTuning.current's curve (see WhoopTuning.strain(load:)), capped at
    /// 21, to 0.1.
    public static func fromLoad(_ l: Double) -> Double {
        (min(21, WhoopTuning.current.strain(load: l)) * 10).rounded() / 10
    }

    /// The load of one minute at a share of heart-rate reserve: e^(4 × (share − 0.5)), nothing
    /// under 31 %.
    public static let loadFloor = 0.31
    public static func loadPerMinute(share: Double) -> Double {
        share >= loadFloor ? exp(4 * (share - 0.5)) : 0
    }

    /// The load needed for a strain (inverse of fromLoad).
    public static func load(forStrain s: Double) -> Double {
        WhoopTuning.current.load(forStrain: min(21, max(0, s)))
    }

    /// Heart-rate reserve under which a minute adds no TRIMP (sitting, standing, pottering about).
    /// The same 25 % starts the calorie model's work (BurnModel.effort).
    public static let restFloor = 0.25

    /// Banister TRIMP for one minute at a share of heart-rate reserve (0 under restFloor).
    public static func trimpPerMinute(share: Double, female: Bool) -> Double {
        guard share >= restFloor else { return 0 }
        let a = female ? 0.86 : 0.64, b = female ? 1.67 : 1.92
        return share * a * exp(b * share)
    }

    /// - Parameter zones: the user's zones; nil uses resting HR and the age formula.
    public init(epochs: [Epoch], restingHR: Double, age: Int, female: Bool, zones: HeartZones? = nil) {
        let z = zones ?? HeartZones(restingHR: restingHR, maxHR: HeartZones.ageMax(age: age))
        let hrMax = z.maxHR
        maxHR = hrMax
        self.zones = z
        var t = 0.0, l = 0.0
        var mins = [Double](repeating: 0, count: 5)
        for e in epochs {
            guard let hr = e.bpm else { continue }
            let minutes = Epoch.length / 60
            let hrr = max(0, min(1, (hr - restingHR) / max(1, hrMax - restingHR)))
            t += minutes * Self.trimpPerMinute(share: hrr, female: female)
            l += minutes * Self.loadPerMinute(share: hrr)
            if let i = z.zone(for: hr) { mins[i] += minutes }
        }
        trimp = t; load = l
        strain = StrainScore.fromLoad(l)
        zoneMinutes = mins
    }

    /// The same zones with another method's strain (bake-off).
    public func overriding(strain s: Double) -> StrainScore {
        var c = self; c.strain = (min(21, max(0, s)) * 10).rounded() / 10; return c
    }
}

/// A night's sleep need (estimate), shaped like Whoop's:
///   need = baseline + strain part + debt - naps
/// (strain part: strainHours; debt: SleepDebt; naps are taken off in full by the caller). The baseline is the person's
/// setting, which a Whoop import sets to Whoop's own (see WhoopTuning).
public enum SleepNeed {
    /// Tonight's need, Whoop-style: baseline + recent strain + sleep debt
    /// (naps are taken off by the caller).
    /// To the minute,
    /// no quarter-hour rounding (Whoop shows minutes).
    public static func hours(base: Double, strain: Double?, recentNights: [SleepNight],
                             strainOfDay: ((Date) -> Double?)? = nil, naps: [Nap] = []) -> Double {
        let p = parts(base: base, strain: strain, recentNights: recentNights, strainOfDay: strainOfDay, naps: naps)
        return ((base + p.strain + p.debt) * 60).rounded() / 60
    }

    /// What the need adds to your baseline (shown on the Sleep page's Hours vs. Needed breakdown).
    /// `naps`: naps between the recent nights; each comes off its night's need in the debt
    /// chain, as Whoop does.
    public static func parts(base: Double, strain: Double?, recentNights: [SleepNight],
                             strainOfDay: ((Date) -> Double?)? = nil, naps: [Nap] = []) -> (strain: Double, debt: Double) {
        let s = strain.map(strainHours) ?? 0
        // Was 1/3 of the last 3 nights' shortfall, capped at 1.5 h. Whoop adds
        // the full debt (a share of last night's shortfall, see SleepDebt).
        return (s, SleepDebt.hours(nights: recentNights, needHours: base, naps: naps, strainOfDay: strainOfDay))
    }
}

extension SleepNeed {
    /// Extra sleep for the day's strain, hours.
    public static func strainHours(_ strain: Double) -> Double {
        12.4 * pow(min(21, max(0, strain)) / 10, 2.68) / 60
    }
}

/// Recovery for each night against the nights before it (needs 3 earlier nights).
public enum RecoveryHistory {
    public static func scores(nights: [SleepNight], sleepNeedHours: Double) -> [(night: SleepNight, score: RecoveryScore)] {
        scores(nights: nights) { _ in sleepNeedHours }
    }

    /// With each night's own sleep need (see SleepNeed), as Whoop scores it.
    /// `naps`: the naps in the days up to a night, for its sleep consistency.
    public static func scores(nights: [SleepNight], naps: (SleepNight) -> [Nap] = { _ in [] }, need: (SleepNight) -> Double) -> [(night: SleepNight, score: RecoveryScore)] {
        let sorted = nights.sorted { $0.outOfBed < $1.outOfBed }
        var out: [(SleepNight, RecoveryScore)] = []
        for i in sorted.indices {
            let base = Baseline(history: Array(sorted[..<i]))
            if let s = RecoveryScore(night: sorted[i], baseline: base, sleepNeedHours: need(sorted[i]),
                                     previous: Array(sorted[..<i].suffix(8)), naps: naps(sorted[i])) { out.append((sorted[i], s)) }
        }
        return out.map { (night: $0.0, score: $0.1) }
    }
}

/// One day's summary, kept for 7-day charts.
public struct DaySummary: Codable, Hashable, Sendable {
    public var day: Date
    public var strain: Double?
    public var recovery: Int?
    public var source: String?
    /// Steps and calories burned that day (band, estimate). Older files don't have them.
    public var steps: Int?
    public var kcal: Double?
    public init(day: Date, strain: Double?, recovery: Int?, source: String? = nil, steps: Int? = nil, kcal: Double? = nil) {
        self.day = day; self.strain = strain; self.recovery = recovery; self.source = source
        self.steps = steps; self.kcal = kcal
    }
}

// MARK: - Cycle-aware baseline
//
// HRV tends to dip and resting HR to rise in the luteal phase. When cycle data
// exists, tonight is compared with nights from the same half of the cycle
// (luteal vs the rest), so a normal luteal dip isn't read as poor recovery.
// Falls back to the full baseline until the matching half has 3+ nights.
extension Baseline {
    public static func cycleAware(history: [SleepNight], cycle: CycleModel, tonight: Date) -> (baseline: Baseline, matched: Bool) {
        guard let phase = cycle.phase(on: tonight) else { return (Baseline(history: history), false) }
        let luteal = phase == .luteal
        let same = history.filter { n in cycle.phase(on: n.inBed).map { ($0 == .luteal) == luteal } ?? false }
        let b = Baseline(history: same)
        return b.isReady ? (b, true) : (Baseline(history: history), false)
    }
}
