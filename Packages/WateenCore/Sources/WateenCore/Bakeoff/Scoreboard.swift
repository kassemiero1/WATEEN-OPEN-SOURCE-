import Foundation

// MARK: - Scoreboard
//
// Every recorded night is run through every version of every metric, and each
// version is scored against Whoop's number for that night: mean absolute miss
// and mean bias for numbers, epoch agreement and Cohen's kappa for stages.
// Workouts are matched to Whoop's by time and scored over Whoop's own window,
// so the algorithm is compared, not the detection (that has its own row).
// After 10+ paired nights the version with the smallest miss is picked
// automatically, unless the person chose one by hand.

/// Whoop's numbers for one wake-up day, from any source.
public struct ReferenceDay: Codable, Hashable, Sendable, Identifiable {
    public var id: Date { wakeDay }
    public var wakeDay: Date
    public var values: [BakeoffMetric: Double]
    public var stages: ReferenceStages?
    public var workouts: [WhoopWorkout]
    /// Where the numbers came from, e.g. "whoop-export", "apple-health", "screenshot".
    public var sources: [String]

    public init(wakeDay: Date, values: [BakeoffMetric: Double] = [:], stages: ReferenceStages? = nil,
                workouts: [WhoopWorkout] = [], sources: [String] = []) {
        self.wakeDay = wakeDay; self.values = values; self.stages = stages; self.workouts = workouts; self.sources = sources
    }

    public subscript(_ m: BakeoffMetric) -> Double? {
        get { values[m] }
        set { values[m] = newValue }
    }

    /// Fills missing values from another reference for the same day.
    public mutating func fill(from o: ReferenceDay) {
        for (k, v) in o.values where values[k] == nil { values[k] = v }
        if stages == nil || (stages?.checked == false && o.stages?.checked == true) { stages = o.stages ?? stages }
        if workouts.isEmpty { workouts = o.workouts }
        for s in o.sources where !sources.contains(s) { sources.append(s) }
    }

    public static func merge(_ lists: [[ReferenceDay]], calendar: Calendar = .current) -> [Date: ReferenceDay] {
        var out: [Date: ReferenceDay] = [:]
        for list in lists {
            for r in list {
                let d = calendar.startOfDay(for: r.wakeDay)
                if out[d] == nil { var x = r; x.wakeDay = d; out[d] = x } else { out[d]!.fill(from: r) }
            }
        }
        return out
    }

    public static func from(whoop imp: WhoopImport, calendar: Calendar = .current) -> [ReferenceDay] {
        var out: [Date: ReferenceDay] = [:]
        for w in imp.days {
            let day = calendar.startOfDay(for: w.wakeOnset ?? w.cycleStart.addingTimeInterval(86400))
            var r = ReferenceDay(wakeDay: day, sources: ["whoop-export"])
            r[.recovery] = w.recovery; r[.hrv] = w.hrv; r[.restingHR] = w.restingHR
            r[.respiratoryRate] = w.respiratoryRate; r[.skinTemp] = w.skinTemp; r[.spo2] = w.spo2
            r[.sleepTime] = w.asleepMin; r[.inBed] = w.inBedMin
            r[.efficiency] = w.efficiency.map { $0 <= 1 ? $0 * 100 : $0 }
            r[.lightMin] = w.lightMin; r[.deepMin] = w.deepMin; r[.remMin] = w.remMin; r[.awakeMin] = w.awakeMin
            r[.sleepPerformance] = w.sleepPerformance.map { $0 <= 1 ? $0 * 100 : $0 }
            r[.sleepNeed] = w.sleepNeedMin; r[.sleepDebt] = w.sleepDebtMin
            // A cycle runs wake to wake: its strain, calories and HR belong to the wake day.
            r[.strain] = w.strain; r[.calories] = w.kcal; r[.dayAvgHR] = w.avgHR; r[.dayMaxHR] = w.maxHR
            out[day] = r
        }
        for wo in imp.workouts {
            let day = calendar.startOfDay(for: wo.start)
            out[day, default: ReferenceDay(wakeDay: day, sources: ["whoop-export"])].workouts.append(wo)
        }
        return out.values.sorted { $0.wakeDay < $1.wakeDay }
    }
}

/// One night of recorded band data, for replay.
public struct BakeoffNight: Sendable {
    public let wakeDay: Date
    /// 18:00 the evening before to 14:00 on the wake day.
    public let sleepWindow: [Epoch]
    /// The wake day itself (wake to midnight), for strain, calories and workouts.
    public let dayEpochs: [Epoch]

    public init(wakeDay: Date, sleepWindow: [Epoch], dayEpochs: [Epoch]) {
        self.wakeDay = wakeDay; self.sleepWindow = sleepWindow; self.dayEpochs = dayEpochs
    }
}

public struct VersionScore: Hashable, Sendable, Identifiable {
    public var id: String { info.id }
    public let info: MethodInfo
    /// Nights used to choose (the training nights).
    public let pairs: Int
    /// Mean absolute miss (numbers) or mean disagreement in % (stages), on the training nights.
    public let miss: Double?
    /// Mean of (version - Whoop).
    public let bias: Double?
    public let kappa: Double?
    /// Standard error of `miss`, the "noise" used to prefer simpler versions.
    public var missSE: Double? = nil
    /// Held-out nights: never used to choose or calibrate, only to check.
    public var testPairs: Int = 0
    public var testMiss: Double? = nil

    public var allPairs: Int { pairs + testPairs }

    /// 0 = a hand-written version (Wateen and published ones); sweeps and calibration add more knobs.
    public var complexity: Int {
        (info.id.contains(".sweep.") ? 1 : 0) + (info.id.contains(Blend.marker) ? 2 : 0)
            + (info.id.hasSuffix(Calibration.suffix) ? 2 : 0)
    }
}

/// With hundreds of versions and a few dozen nights, the best training score is
/// partly luck. Every 4th paired night is held out: choosing and calibrating
/// never see it, so its miss is an honest check of the winner.
public enum Holdout {
    public static let every = 4
    public static let minNights = 8

    /// The held-out days among rows that have Whoop and at least one value.
    public static func testDays(_ rows: [NightValues]) -> Set<Date> {
        let paired = rows.filter { $0.reference != nil && !$0.values.isEmpty }.map { $0.day }.sorted()
        guard paired.count >= minNights else { return [] }
        return Set(paired.indices.filter { $0 % every == every - 1 }.map { paired[$0] })
    }

    static func errors(_ id: String, _ rows: [NightValues]) -> [Double] {
        rows.compactMap { row in
            guard let r = row.reference, let v = row.values[id] else { return nil }
            return v - r
        }
    }

    static func se(_ misses: [Double]) -> Double? {
        guard misses.count >= 2, let m = Stats.mean(misses) else { return nil }
        let v = misses.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(misses.count - 1)
        return v.squareRoot() / Double(misses.count).squareRoot()
    }
}

/// One night (or one workout) with Whoop's value and each version's.
public struct NightValues: Hashable, Sendable, Identifiable {
    public var id: Date { day }
    public let day: Date
    public let label: String?
    public let reference: Double?
    public let values: [String: Double]

    public init(day: Date, label: String? = nil, reference: Double?, values: [String: Double]) {
        self.day = day; self.label = label; self.reference = reference; self.values = values
    }
}

public struct MetricBoard: Hashable, Sendable, Identifiable {
    public var id: BakeoffMetric { metric }
    public let metric: BakeoffMetric
    public let versions: [VersionScore]
    public let nights: [NightValues]
    /// Linear corrections (a, b: Whoop ≈ a + b × value) for "… calibrated" versions, by id.
    public var calibration: [String: [Double]] = [:]
    /// The versions a blend averages, by the blend's id.
    public var blends: [String: [String]] = [:]

    public static let autoPickNights = 10

    /// Versions sorted closest to Whoop first; ones without a score keep their order at the end.
    public var ranked: [VersionScore] {
        let scored = versions.filter { $0.miss != nil }.sorted { ($0.miss!, $0.info.id) < ($1.miss!, $1.info.id) }
        return scored + versions.filter { $0.miss == nil }
    }

    /// The closest few, always including the version in use.
    public func top(_ n: Int, manual: String?) -> [VersionScore] {
        var list = Array(ranked.prefix(n))
        if let id = inUse(manual: manual)?.id, !list.contains(where: { $0.info.id == id }),
           let v = versions.first(where: { $0.info.id == id }) { list.append(v) }
        return list
    }

    public var pairedNights: Int { nights.filter { $0.reference != nil && !$0.values.isEmpty }.count }
    public var whoopNights: Int { nights.filter { $0.reference != nil }.count }

    /// The smallest training miss once there are enough nights, but when versions
    /// are within noise of it (one standard error), the simplest of them wins.
    public var winner: VersionScore? {
        let ok = versions.filter { $0.allPairs >= Self.autoPickNights && $0.miss != nil }
        guard let best = ok.min(by: { $0.miss! < $1.miss! }) else { return nil }
        let limit = best.miss! + (best.missSE ?? 0)
        return ok.filter { $0.miss! <= limit + 1e-9 }
            .min { ($0.complexity, $0.miss!, $0.info.id) < ($1.complexity, $1.miss!, $1.info.id) }
    }

    /// Metrics the scoreboard never switches by itself: only a manual choice changes them.
    /// Day strain stays Wateen's own: the auto-picked
    /// Edwards version read 1.9 high on full days against Whoop, Wateen's own 0.9.
    public static let manualOnly: Set<BakeoffMetric> = [.strain]

    /// The version in use: a manual choice, else the winner, else Wateen's own.
    public func inUse(manual: String?) -> MethodInfo? {
        if let m = manual, let v = versions.first(where: { $0.info.id == m }) { return v.info }
        if Self.manualOnly.contains(metric) { return versions.first?.info }
        return winner?.info ?? versions.first?.info
    }
}

public enum Bakeoff {
    /// Wateen's own day-level measures that have a single version.
    static let ownNeed = MethodInfo(id: "need.wateen.1", name: "Wateen", version: "1",
                                    note: "Base need + 0.05 h per strain point over 10 + a third of the last 3 nights' shortfall (max 1.5 h).")
    static let ownDebt = MethodInfo(id: "debt.wateen.1", name: "Wateen", version: "1",
                                    note: "The part of need that comes from the last 3 nights' shortfall (a third of it, max 1.5 h).")
    static let ownDayHR = MethodInfo(id: "dayhr.wateen.1", name: "Wateen", version: "2", note: "Over every worn epoch of the wake day: beats / time for the average, highest single reading for max.")
    static let ownWorkoutHR = MethodInfo(id: "wohr.wateen.1", name: "Wateen", version: "2", note: "Over Whoop's workout window: beats / time for the average, highest single reading for max.")
    static let ownZones = MethodInfo(id: "zones.wateen.1", name: "Wateen", version: "1",
                                     note: "Minutes at 50-60 ... 90-100 % of HR max, compared zone by zone; the number is the total minutes apart, so lower is better.")
    static let ownDetect = MethodInfo(id: "detect.wateen.1", name: "Wateen", version: "1",
                                      note: "10+ min at 50 %+ of heart-rate reserve; a Whoop workout counts as found when they overlap by half.")

    public static func infos(_ m: BakeoffMetric) -> [MethodInfo] {
        switch m {
        case .hrv: HRVMethods.all.map(\.0)
        case .restingHR: RHRMethods.all.map(\.0)
        case .respiratoryRate: RespMethods.all.map(\.0)
        case .skinTemp: TempMethods.all.map(\.0)
        case .spo2: []
        case .recovery: RecoveryMethods.all.map(\.0)
        case .sleepTime, .inBed, .efficiency, .lightMin, .deepMin, .remMin, .awakeMin, .stages, .sleepPerformance:
            SleepMethods.all.map(\.0)
        case .sleepNeed: [ownNeed]
        case .sleepDebt: [ownDebt]
        case .strain, .workoutStrain: StrainMethods.all.map(\.0)
        case .calories, .workoutCalories: CalorieMethods.all.map(\.0)
        case .dayAvgHR, .dayMaxHR: [ownDayHR]
        case .workoutAvgHR, .workoutMaxHR: [ownWorkoutHR]
        case .workoutZones: [ownZones]
        case .workoutFound: [ownDetect]
        }
    }

    public static func run(nights: [BakeoffNight], references: [Date: ReferenceDay], profile: BakeoffProfile,
                           needHours: Double, calendar: Calendar = .current) -> [MetricBoard] {
        var rows: [BakeoffMetric: [NightValues]] = [:]
        var stageScores: [String: [StageAgreement]] = [:]
        var recInputs: [RecoveryInput] = []
        var pastNights: [SleepNight] = []
        var lastStrain: Double?
        func add(_ m: BakeoffMetric, _ day: Date, _ ref: Double?, _ v: [String: Double], label: String? = nil) {
            if !v.isEmpty || ref != nil { rows[m, default: []].append(NightValues(day: day, label: label, reference: ref, values: v)) }
        }

        for n in nights.sorted(by: { $0.wakeDay < $1.wakeDay }) {
            let day = calendar.startOfDay(for: n.wakeDay)
            let ref = references[day]
            func r(_ m: BakeoffMetric) -> Double? { ref?.values[m] }

            // Sleep need and debt (Wateen's), from the nights and strain before tonight.
            let debtHours = SleepDebt.hours(nights: pastNights, needHours: needHours)
            let need = SleepNeed.hours(base: needHours, strain: lastStrain, recentNights: pastNights)
            add(.sleepNeed, day, r(.sleepNeed), [ownNeed.id: need * 60])
            add(.sleepDebt, day, r(.sleepDebt), [ownDebt.id: debtHours * 60])

            // Sleep detection and staging: every version.
            var v: [BakeoffMetric: [String: Double]] = [:]
            var base: SleepNight?
            for (info, fn) in SleepMethods.all {
                guard let night = fn(n.sleepWindow) else { continue }
                if info.id == SleepMethods.all[0].0.id { base = night }
                let inBedMin = night.outOfBed.timeIntervalSince(night.inBed) / 60
                v[.sleepTime, default: [:]][info.id] = night.asleepMinutes
                v[.inBed, default: [:]][info.id] = inBedMin
                v[.efficiency, default: [:]][info.id] = night.efficiency * 100
                v[.lightMin, default: [:]][info.id] = night.minutes[.light] ?? 0
                v[.deepMin, default: [:]][info.id] = night.minutes[.deep] ?? 0
                v[.remMin, default: [:]][info.id] = night.minutes[.rem] ?? 0
                v[.awakeMin, default: [:]][info.id] = night.minutes[.awake] ?? 0
                v[.sleepPerformance, default: [:]][info.id] = min(100, night.asleepMinutes / (need * 60) * 100)
                if let st = ref?.stages, let a = StageAgreement.score(night: night, reference: st) {
                    v[.stages, default: [:]][info.id] = a.agreement * 100
                    stageScores[info.id, default: []].append(a)
                }
            }
            for m in [BakeoffMetric.sleepTime, .inBed, .efficiency, .lightMin, .deepMin, .remMin, .awakeMin, .sleepPerformance] {
                let refValue = r(m) ?? (m == .sleepTime ? ref?.stages?.asleepMinutes : nil)
                add(m, day, refValue, v[m] ?? [:])
            }
            if ref?.stages != nil { add(.stages, day, 100, v[.stages] ?? [:]) }

            // HRV, resting HR, breathing and temperature on Wateen's sleep window, so every version sees the same night.
            if let b = base, !b.lowQuality {
                func each(_ list: [(MethodInfo, @Sendable (SleepNight, [Epoch]) -> Double?)]) -> [String: Double] {
                    var out: [String: Double] = [:]
                    for (info, fn) in list { if let x = fn(b, n.sleepWindow) { out[info.id] = x } }
                    return out
                }
                add(.hrv, day, r(.hrv), each(HRVMethods.all))
                add(.restingHR, day, r(.restingHR), each(RHRMethods.all))
                add(.respiratoryRate, day, r(.respiratoryRate), each(RespMethods.all))
                add(.skinTemp, day, r(.skinTemp), each(TempMethods.all))

                if let hrv = b.rmssd, let rhr = b.restingHR {
                    let perf = SleepScore(night: b, previous: Array(pastNights.suffix(8)), needHours: need).score.map(Double.init)
                    let input = RecoveryInput(hrv: hrv, restingHR: rhr, asleepHours: b.asleepMinutes / 60,
                                              efficiency: b.efficiency, skinTemp: b.skinTemp,
                                              respiratoryRate: b.respiratoryRate, sleepPerformance: perf)
                    var rec: [String: Double] = [:]
                    for (info, fn) in RecoveryMethods.all { if let x = fn(input, recInputs, needHours) { rec[info.id] = x } }
                    add(.recovery, day, r(.recovery), rec)
                    recInputs.append(input)
                }
                pastNights.append(b)
            }
            add(.spo2, day, r(.spo2), [:])

            // The wake day: strain, calories, heart rate.
            let rest = base?.restingHR ?? recInputs.last?.restingHR ?? 60
            // Wateen's own strain counts from the usual resting HR (see StrainScore.loadPerMinute).
            let usual = Baseline(history: pastNights).effortRestingHR ?? rest
            func strainRest(_ info: MethodInfo) -> Double { info.id == StrainMethods.all[0].0.id ? usual : rest }
            let worn = n.dayEpochs.filter { $0.bpm != nil }
            let wornMinutes = Double(worn.count) / 2
            var st: [String: Double] = [:], kc: [String: Double] = [:]
            for (info, fn) in StrainMethods.all { if let x = fn(n.dayEpochs, strainRest(info), profile.age, profile.female) { st[info.id] = x } }
            let dayMinutes = 1440.0   // a Whoop cycle is a full day, resting burn included
            for (info, fn) in CalorieMethods.all { if let x = fn(n.dayEpochs, dayMinutes, rest, profile) { kc[info.id] = x } }
            add(.strain, day, r(.strain), st)
            add(.calories, day, r(.calories), kc)
            add(.dayAvgHR, day, r(.dayAvgHR), Epoch.averageHR(worn).map { [ownDayHR.id: $0] } ?? [:])
            add(.dayMaxHR, day, r(.dayMaxHR), worn.compactMap(\.topBPM).max().map { [ownDayHR.id: $0] } ?? [:])
            lastStrain = st[StrainMethods.all[0].0.id]

            // Workouts: Whoop's list for the day, each scored over its own window.
            let found = WorkoutDetector.detect(n.dayEpochs, restingHR: rest, age: profile.age, female: profile.female)
            for wo in ref?.workouts ?? [] {
                let end = wo.end ?? wo.start.addingTimeInterval((wo.durationMin ?? 30) * 60)
                let ep = n.dayEpochs.filter { $0.start >= wo.start && $0.start < end }
                let label = wo.name
                let overlap = found.map { f in max(0, min(f.end, end).timeIntervalSince(max(f.start, wo.start))) }.max() ?? 0
                add(.workoutFound, wo.start, 100, [ownDetect.id: overlap >= end.timeIntervalSince(wo.start) / 2 ? 100 : 0], label: label)
                guard ep.compactMap(\.bpm).count >= 10 else { continue }
                var s: [String: Double] = [:], k: [String: Double] = [:]
                for (info, fn) in StrainMethods.all { if let x = fn(ep, strainRest(info), profile.age, profile.female) { s[info.id] = x } }
                let mins = end.timeIntervalSince(wo.start) / 60
                for (info, fn) in CalorieMethods.all {
                    // Workout calories: the activity part only plus its share of resting burn, as Whoop shows.
                    if let x = fn(ep, mins, rest, profile) { k[info.id] = x }
                }
                add(.workoutStrain, wo.start, wo.strain, s, label: label)
                add(.workoutCalories, wo.start, wo.kcal, k, label: label)
                add(.workoutAvgHR, wo.start, wo.avgHR, Epoch.averageHR(ep).map { [ownWorkoutHR.id: $0] } ?? [:], label: label)
                add(.workoutMaxHR, wo.start, wo.maxHR, ep.compactMap(\.topBPM).max().map { [ownWorkoutHR.id: $0] } ?? [:], label: label)
                if let z = wo.zoneMinutes {
                    let ours = StrainScore(epochs: ep, restingHR: rest, age: profile.age, female: profile.female).zoneMinutes
                    let apart = zip(ours, z).map { abs($0 - $1) }.reduce(0, +)
                    add(.workoutZones, wo.start, 0, [ownZones.id: apart], label: label)
                }
            }
        }

        return BakeoffMetric.allCases.map { m in
            let list = (rows[m] ?? []).sorted { $0.day > $1.day }
            let test = Holdout.testDays(list)
            let train = list.filter { !test.contains($0.day) }
            let held = list.filter { test.contains($0.day) }
            let versions: [VersionScore] = infos(m).map { info in
                let diffs = Holdout.errors(info.id, train)
                let testDiffs = Holdout.errors(info.id, held)
                let kappa = m == .stages ? Stats.mean((stageScores[info.id] ?? []).compactMap(\.kappa)) : nil
                var v = VersionScore(info: info, pairs: diffs.count, miss: Stats.mean(diffs.map(abs)),
                                     bias: m == .stages ? nil : Stats.mean(diffs), kappa: kappa)
                v.missSE = Holdout.se(diffs.map(abs))
                v.testPairs = testDiffs.count
                v.testMiss = Stats.mean(testDiffs.map(abs))
                return v
            }
            var all = versions
            var rows = list
            var blendParts: [String: [String]] = [:]
            if Calibration.metrics.contains(m), let b = Blend.make(m, versions: versions, rows: list) {
                rows = b.rows
                let trainB = rows.filter { !test.contains($0.day) }, heldB = rows.filter { test.contains($0.day) }
                let diffs = Holdout.errors(b.info.id, trainB), testDiffs = Holdout.errors(b.info.id, heldB)
                var v = VersionScore(info: b.info, pairs: diffs.count, miss: Stats.mean(diffs.map(abs)), bias: Stats.mean(diffs), kappa: nil)
                v.missSE = Holdout.se(diffs.map(abs))
                v.testPairs = testDiffs.count
                v.testMiss = Stats.mean(testDiffs.map(abs))
                all.append(v)
                blendParts[b.info.id] = b.parts
            }
            var board = MetricBoard(metric: m, versions: all, nights: rows)
            board.blends = blendParts
            if Calibration.metrics.contains(m) {
                let extra = Calibration.versions(for: all, train: rows.filter { !test.contains($0.day) },
                                                 test: rows.filter { test.contains($0.day) })
                board = MetricBoard(metric: m, versions: all + extra.map { $0.score }, nights: rows)
                board.blends = blendParts
                for x in extra { board.calibration[x.score.info.id] = x.coefficients }
            }
            return board
        }
    }
}

/// The average of the three versions closest to Whoop on the training nights.
/// Different methods often err in different directions, so their mean can beat
/// each one. The parts are chosen on training nights only, so the held-out check
/// stays honest.
public enum Blend {
    public static let marker = ".blend."

    public static func id(_ m: BakeoffMetric) -> String { m.rawValue + marker + "top3" }

    static func make(_ m: BakeoffMetric, versions: [VersionScore], rows: [NightValues]) -> (info: MethodInfo, parts: [String], rows: [NightValues])? {
        let top = versions.filter { $0.pairs >= 5 && $0.miss != nil }.sorted { $0.miss! < $1.miss! }.prefix(3)
        guard top.count == 3 else { return nil }
        let parts = top.map { $0.info.id }
        let blendID = id(m)
        let out: [NightValues] = rows.map { r in
            let xs = parts.compactMap { r.values[$0] }
            guard xs.count == parts.count, let mean = Stats.mean(xs) else { return r }
            var v = r.values
            v[blendID] = mean
            return NightValues(day: r.day, label: r.label, reference: r.reference, values: v)
        }
        let info = MethodInfo(id: blendID, name: "Blend of top 3", version: "1",
                              note: "The average of the three closest versions: " + top.map { $0.info.name }.joined(separator: "; ") + ".")
        return (info, parts, out)
    }
}

/// A version's numbers can be close in shape but off by a steady amount or
/// scale (say, HRV always reading 12 % low). Calibration fits Whoop ≈ a + b × value
/// and scores it leave-one-out (each night predicted from the others), so a
/// correction only wins if it holds on nights it wasn't fitted to.
public enum Calibration {
    public static let suffix = ".cal"
    static let metrics: Set<BakeoffMetric> = [.hrv, .restingHR, .recovery, .strain, .respiratoryRate, .skinTemp, .calories]

    public static func fit(_ x: [Double], _ y: [Double]) -> (a: Double, b: Double)? {
        guard x.count >= 3, let mx = Stats.mean(x), let my = Stats.mean(y) else { return nil }
        var sxy = 0.0, sxx = 0.0
        for (xi, yi) in zip(x, y) { sxy += (xi - mx) * (yi - my); sxx += (xi - mx) * (xi - mx) }
        guard sxx > 1e-9 else { return (my - mx, 1) }
        let b = min(3, max(0.33, sxy / sxx))
        return (my - b * mx, b)
    }

    /// Fitted and scored (leave-one-out) on training nights only; the held-out
    /// nights get the training fit, so their miss stays honest.
    static func versions(for raw: [VersionScore], train: [NightValues], test: [NightValues]) -> [(score: VersionScore, coefficients: [Double])] {
        let top = raw.filter { $0.pairs >= 5 && $0.miss != nil }.sorted { $0.miss! < $1.miss! }.prefix(8)
        func xy(_ id: String, _ rows: [NightValues]) -> [(Double, Double)] {
            rows.compactMap { r in
                guard let ref = r.reference, let x = r.values[id] else { return nil }
                return (x, ref)
            }
        }
        return top.compactMap { v in
            let pairs = xy(v.info.id, train)
            var misses: [Double] = [], diffs: [Double] = []
            for i in pairs.indices {
                var xs: [Double] = [], ys: [Double] = []
                for j in pairs.indices where j != i { xs.append(pairs[j].0); ys.append(pairs[j].1) }
                guard let f = fit(xs, ys) else { continue }
                let d = f.a + f.b * pairs[i].0 - pairs[i].1
                misses.append(abs(d)); diffs.append(d)
            }
            guard let all = fit(pairs.map { $0.0 }, pairs.map { $0.1 }), !misses.isEmpty else { return nil }
            let info = MethodInfo(id: v.info.id + suffix, name: v.info.name + ", calibrated", version: v.info.version,
                                  note: v.info.note + String(format: " Then corrected to Whoop's scale: %.2f + %.3f × value, fitted on your training nights.", all.a, all.b))
            var score = VersionScore(info: info, pairs: misses.count, miss: Stats.mean(misses), bias: Stats.mean(diffs), kappa: nil)
            score.missSE = Holdout.se(misses)
            let held = xy(v.info.id, test).map { abs(all.a + all.b * $0.0 - $0.1) }
            score.testPairs = held.count
            score.testMiss = Stats.mean(held)
            return (score, [all.a, all.b])
        }
    }
}

// MARK: - Using the chosen versions live

/// The version id in use per metric. Missing ids mean Wateen's own.
public struct BakeoffChoice: Codable, Hashable, Sendable {
    public var ids: [BakeoffMetric: String]
    /// (a, b) for metrics whose chosen version is a calibrated one.
    public var cal: [BakeoffMetric: [Double]]
    /// The parts, for metrics whose chosen version is a blend.
    public var blend: [BakeoffMetric: [String]]
    public init(ids: [BakeoffMetric: String] = [:], cal: [BakeoffMetric: [Double]] = [:], blend: [BakeoffMetric: [String]] = [:]) {
        self.ids = ids; self.cal = cal; self.blend = blend
    }

    enum CodingKeys: String, CodingKey { case ids, cal, blend }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ids = try c.decodeIfPresent([BakeoffMetric: String].self, forKey: .ids) ?? [:]
        cal = try c.decodeIfPresent([BakeoffMetric: [Double]].self, forKey: .cal) ?? [:]
        blend = try c.decodeIfPresent([BakeoffMetric: [String]].self, forKey: .blend) ?? [:]
    }

    /// The method(s) to run for a metric: one, or a blend's parts. nil = keep the default.
    func methods<F>(_ m: BakeoffMetric, _ list: [(MethodInfo, F)]) -> [F]? {
        guard let id = baseID(m) else { return nil }
        if id.contains(Blend.marker) {
            guard let parts = blend[m], !parts.isEmpty else { return nil }
            let fns = parts.compactMap { p in list.first { $0.0.id == p }?.1 }
            return fns.count == parts.count ? fns : nil
        }
        return list.first { $0.0.id == id }.map { [$0.1] }
    }

    /// The mean when every part gave a value.
    static func mean(_ xs: [Double?]) -> Double? {
        let v = xs.compactMap { $0 }
        return v.count == xs.count ? Stats.mean(v) : nil
    }

    public static func isOwn(_ id: String?) -> Bool {
        guard let id else { return true }
        return id.contains(".wateen.") && !id.hasSuffix(Calibration.suffix)
    }

    /// The method id without the calibration suffix.
    func baseID(_ m: BakeoffMetric) -> String? {
        ids[m].map { $0.hasSuffix(Calibration.suffix) ? String($0.dropLast(Calibration.suffix.count)) : $0 }
    }

    /// Applies the calibration for a metric, if its chosen version has one.
    public func adjust(_ m: BakeoffMetric, _ x: Double?) -> Double? {
        guard let x, let c = cal[m], c.count == 2, ids[m]?.hasSuffix(Calibration.suffix) == true else { return x }
        return c[0] + c[1] * x
    }

    /// Tonight's night with the chosen sleep, HRV and resting HR methods.
    public func night(from epochs: [Epoch]) -> SleepNight? {
        let sleepFn = SleepMethods.all.first { $0.0.id == ids[.sleepTime] }?.1 ?? SleepMethods.all[0].1
        guard var n = sleepFn(epochs) else { return nil }
        let h = methods(.hrv, HRVMethods.all)
        let r = methods(.restingHR, RHRMethods.all)
        if h != nil || r != nil || cal[.hrv] != nil || cal[.restingHR] != nil {
            let base = n
            n = n.with(rmssd: adjust(.hrv, h.map { fs in Self.mean(fs.map { $0(base, epochs) }) } ?? base.rmssd),
                       restingHR: adjust(.restingHR, r.map { fs in Self.mean(fs.map { $0(base, epochs) }) } ?? base.restingHR))
        }
        return n
    }

    /// Breaths per minute in sleep, with the chosen method (Wateen peaks by default).
    public func respiratoryRate(night: SleepNight, epochs: [Epoch]) -> Double? {
        let fns = methods(.respiratoryRate, RespMethods.all) ?? [RespMethods.all[0].1]
        return adjust(.respiratoryRate, Self.mean(fns.map { $0(night, epochs) }))
    }

    /// Wateen's recovery, with the chosen method's score when it isn't Wateen's own.
    public func recovery(base: RecoveryScore?, night: SleepNight, history: [SleepNight], needHours: Double) -> RecoveryScore? {
        guard let base, !Self.isOwn(ids[.recovery]),
              let fns = methods(.recovery, RecoveryMethods.all),
              let hrv = night.rmssd, let rhr = night.restingHR else { return base }
        let inputs: [RecoveryInput] = history.compactMap { h in
            guard let v = h.rmssd, let r = h.restingHR, !h.lowQuality else { return nil }
            return RecoveryInput(hrv: v, restingHR: r, asleepHours: h.asleepMinutes / 60, efficiency: h.efficiency, skinTemp: h.skinTemp,
                                 respiratoryRate: h.respiratoryRate)
        }
        let perf = SleepScore(night: night, previous: Array(history.suffix(8)), needHours: needHours).score.map(Double.init)
        let t = RecoveryInput(hrv: hrv, restingHR: rhr, asleepHours: night.asleepMinutes / 60, efficiency: night.efficiency, skinTemp: night.skinTemp,
                              respiratoryRate: night.respiratoryRate, sleepPerformance: perf)
        guard let s = adjust(.recovery, Self.mean(fns.map { $0(t, inputs, needHours) })) else { return base }
        return base.overriding(score: Int(s.rounded()))
    }

    public func strain(base: StrainScore?, epochs: [Epoch], restingHR: Double, age: Int, female: Bool) -> StrainScore? {
        guard let base, !Self.isOwn(ids[.strain]),
              let fns = methods(.strain, StrainMethods.all),
              let s = adjust(.strain, Self.mean(fns.map { $0(epochs, restingHR, age, female) })) else { return base }
        return base.overriding(strain: s)
    }
}
