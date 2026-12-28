import Foundation

// MARK: - Sleep detection and staging (estimate)
//
// Open heuristic, not a clinical hypnogram:
// 1. Sleep period: the longest run of epochs that are still (band flag
//    still/sleep, or movement below a threshold) with HR under the day's
//    median, allowing breaks up to 20 minutes. At least 3 hours.
// 2. Stages, per epoch inside the period, from heart rate and HRV relative
//    to that night (the autonomic signature of each stage: deep sleep has the
//    lowest, steadiest HR and highest parasympathetic HRV; REM has higher,
//    more variable HR with stillness; see Herzig et al. 2017, Fonseca et al.
//    2018 on cardiorespiratory sleep staging):
//      wake  = movement, or HR well above the night median
//      deep  = 5-min smoothed ln RMSSD at or above the night's 60th percentile
//              with 5-min smoothed HR under the night's median (strong vagal
//              tone with a calm heart); nights without beat-to-beat data use
//              the HR rule (smoothed HR under the 40th / 30th percentile)
//      REM   = still, HR above the night median and HR swinging (5-min SD high),
//              not in the first 60 minutes
//      light = everything else
//    Stages are smoothed (isolated single epochs take their neighbours' stage).

public enum SleepStage: Int, Codable, Sendable, CaseIterable {
    case awake = 0, light = 1, deep = 2, rem = 3
    public var title: String {
        switch self {
        case .awake: "Awake"
        case .light: "Light"
        case .deep: "Deep"
        case .rem: "REM"
        }
    }
}

public struct SleepNight: Sendable, Equatable, Codable {
    public let inBed: Date
    public let outOfBed: Date
    public let stages: [SleepStage]      // one per 30 s epoch from inBed
    public let asleepMinutes: Double
    public let efficiency: Double        // asleep / in bed
    public let latencyMinutes: Double    // in bed -> first 10 min of sleep
    public let wakeups: Int              // wake bouts >= 2 min after sleep onset
    public let minutes: [SleepStage: Double]
    public let rmssd: Double?            // over deep + light epochs (log-mean of 5-min stretches)
    public let restingHR: Double?        // median HR while asleep (see analyze)
    /// The middle value of the night (see SleepAnalyzer.skinTemp).
    public var skinTemp: Double?
    public var skinTempMean: Double?
    /// Breaths per minute while asleep, from breathing's rhythm in the R-R
    /// intervals (see SleepAnalyzer.respiratoryRate). nil in older files.
    public var respiratoryRate: Double?
    /// nil for nights Wateen measured, "whoop" for nights from a Whoop export.
    public var source: String?
    /// Measured from live heart rate only (no motion), so less certain.
    public var liveOnly: Bool?
    /// Share of the night with on-wrist heart rate (0-1). nil for imported nights.
    public var coverage: Double?
    /// Share of sleep epochs with usable beat-to-beat intervals (0-1).
    public var hrvCoverage: Double?
    /// The deep-sleep resting HR a night had before saved nights moved to the median
    /// (BandStore.migrateRestingHR), kept for the record. Nothing reads it now.
    public var effortHR: Double?

    /// The resting HR that effort maths (strain, zones, calories, activities) is built on:
    /// the median while asleep, the same as restingHR. Strain's curve and the heart-rate
    /// zones were fitted against it.
    public var effortRestHR: Double? { restingHR }

    public var fellAsleep: Date { inBed.addingTimeInterval(latencyMinutes * 60) }
    public var isImported: Bool { source != nil }

    public init(inBed: Date, outOfBed: Date, stages: [SleepStage], asleepMinutes: Double, efficiency: Double,
                latencyMinutes: Double, wakeups: Int, minutes: [SleepStage: Double], rmssd: Double?,
                restingHR: Double?, skinTemp: Double?, source: String? = nil, liveOnly: Bool? = nil,
                coverage: Double? = nil, hrvCoverage: Double? = nil, respiratoryRate: Double? = nil,
                effortHR: Double? = nil, skinTempMean: Double? = nil) {
        self.inBed = inBed; self.outOfBed = outOfBed; self.stages = stages; self.asleepMinutes = asleepMinutes
        self.efficiency = efficiency; self.latencyMinutes = latencyMinutes; self.wakeups = wakeups
        self.minutes = minutes; self.rmssd = rmssd; self.restingHR = restingHR; self.skinTemp = skinTemp
        self.source = source; self.liveOnly = liveOnly
        self.coverage = coverage; self.hrvCoverage = hrvCoverage; self.respiratoryRate = respiratoryRate
        self.effortHR = effortHR; self.skinTempMean = skinTempMean
    }
}

public enum SleepAnalyzer {
    public static let movementThreshold = 0.03   // g, gravity removed; verify on real data
    static let epochsPerMinute = 2.0

    public static func analyze(_ epochs: [Epoch], minHours: Double = 3) -> SleepNight? {
        let e = epochs.sorted { $0.start < $1.start }
        guard e.count >= Int(minHours * 120) else { return nil }
        let hrs = e.compactMap(\.bpm)
        guard let medianHR = Stats.percentile(hrs, 50) else { return nil }

        func still(_ x: Epoch) -> Bool {
            if let m = x.motion { return m == .sleep || m == .still }
            if let mv = x.movement { return mv < movementThreshold }
            return x.steps == 0
        }
        // Live-only data (locked firmware, standard heart-rate stream): no
        // motion at all, so sleep is found from heart rate alone, with a
        // stricter threshold.
        let liveOnly = !e.contains { $0.motion != nil || $0.movement != nil }
        let threshold = liveOnly ? (Stats.percentile(hrs, 60) ?? medianHR) : medianHR + 2
        func sleepy(_ x: Epoch) -> Bool { still(x) && (x.bpm ?? medianHR) <= threshold }
        // The band's "up" flag with a still wrist and a sleeping heart rate.
        // It keeps a run going
        // but can't make it longer at the end: after it, the run grows again only once
        // 10 minutes of sleep follow (else waking up, lying still, stretched the morning).
        func bridges(_ x: Epoch) -> Bool {
            x.motion == .up && (x.movement.map { $0 < movementThreshold } ?? false) && (x.bpm ?? medianHR) <= threshold
        }

        // Longest run of sleepy epochs, bridging gaps up to 20 min (40 epochs).
        var best: Range<Int>?, runStart: Int?, gap = 0, lastSleepy = -1
        var bridged = false, sleepyAfter = 0
        for i in e.indices {
            // More than 20 minutes without data (band off, or out of range) ends a run.
            if i > 0, e[i].start.timeIntervalSince(e[i - 1].start) > 20 * 60, let s = runStart, lastSleepy >= s {
                let r = s..<(lastSleepy + 1)
                if best == nil || r.count > best!.count { best = r }
                runStart = nil; gap = 0; bridged = false
            }
            if sleepy(e[i]) {
                if runStart == nil { runStart = i }
                gap = 0
                if bridged {
                    sleepyAfter += 1
                    if sleepyAfter >= 20 { bridged = false; lastSleepy = i }
                } else {
                    lastSleepy = i
                }
            } else if runStart != nil, bridges(e[i]) {
                gap = 0
                if !bridged { bridged = true; sleepyAfter = 0 }
            } else if let s = runStart {
                gap += 1
                // A gap in time (missing data) also counts.
                if gap > 40 {
                    let r = s..<(lastSleepy + 1)
                    if best == nil || r.count > best!.count { best = r }
                    runStart = nil; gap = 0; bridged = false
                }
            }
        }
        if let s = runStart, lastSleepy >= s {
            let r = s..<(lastSleepy + 1)
            if best == nil || r.count > best!.count { best = r }
        }
        guard var period = best, Double(period.count) / 120 >= minHours else { return nil }
        // A night's first sleep, cut off from the rest by a short wake-up, belongs to it. Not from
        // heart rate alone: a quiet evening reads as sleep there.
        let early = minHours >= 3 && !liveOnly ? firstSleep(e, before: period.lowerBound).map { period.lowerBound - $0 } ?? 0 : 0
        period = (period.lowerBound - early)..<period.upperBound
        var night = Array(e[period])

        let nightHR = night.compactMap(\.bpm)
        let earlyMedian = Stats.percentile(night.prefix(early).compactMap(\.bpm), 50)
        let p30 = Stats.percentile(nightHR, 30) ?? medianHR
        let nightMedian = Stats.percentile(nightHR, 50) ?? medianHR
        let epochRMSSD = night.map { HRV.rmssd($0.rr) }
        let rmssdMedian = Stats.percentile(epochRMSSD.compactMap { $0 }, 50)

        // Heart rate smoothed over 5 minutes (11 epochs), so deep sleep is found
        // as calm stretches rather than single low beats.
        let smoothHR: [Double] = night.indices.map { i in
            let lo = max(0, i - 5), hi = min(night.count - 1, i + 5)
            return Stats.mean(night[lo...hi].compactMap(\.bpm)) ?? nightMedian
        }
        // Deep (slow-wave) sleep: the calmest stretches of the night. In short:
        // smoothed HR under the 40th percentile in the first 60 % of the night,
        // under the 30th later (slow-wave sleep is front-loaded), steady HR,
        // and only clearly low HRV (under 60 % of the night's median) vetoes it.
        let deepEarly = Stats.percentile(smoothHR, 40) ?? p30
        let deepLate = Stats.percentile(smoothHR, 30) ?? p30
        // Slow-wave sleep is
        // the night's strongest vagal (parasympathetic) state: RMSSD highest,
        // heart rate low and steady (Trinder et al. 2001; Herzig et al. 2017;
        // Whoop stages from HR, HRV, breathing and motion). The HR rule stays for epochs with
        // no beat-to-beat data around them.
        let smoothLnRMSSD: [Double?] = night.indices.map { i in
            let lo = max(0, i - 5), hi = min(night.count - 1, i + 5)
            return Stats.mean(epochRMSSD[lo...hi].compactMap { $0 }.filter { $0 > 0 }.map { log($0) })
        }
        let vagalCut = Stats.percentile(smoothLnRMSSD.compactMap { $0 }, 60)
        let calmCut = Stats.percentile(smoothHR, 50) ?? nightMedian
        var stages: [SleepStage] = night.indices.map { i in
            let x = night[i]
            let hr = x.bpm ?? nightMedian
            let usual = i < early ? earlyMedian ?? nightMedian : nightMedian
            if !(still(x) || bridges(x)) || hr > usual + 10 { return .awake }
            // Rolling 5-minute HR swing.
            let lo = max(0, i - 5), hi = min(night.count - 1, i + 5)
            let window = night[lo...hi].compactMap(\.bpm)
            let swing = Stats.sd(window) ?? 0
            let fraction = Double(i) / Double(night.count)
            if let v = smoothLnRMSSD[i], let cut = vagalCut {
                if v >= cut, smoothHR[i] < calmCut { return .deep }
            } else {
                let lowHRV = epochRMSSD[i].map { r in rmssdMedian.map { r < 0.6 * $0 } ?? false } ?? false
                if smoothHR[i] < (fraction < 0.6 ? deepEarly : deepLate), swing < 6, !lowHRV { return .deep }
            }
            if hr > nightMedian, swing >= 1.5, i > 120 { return .rem }
            return .light
        }
        // Smooth isolated epochs.
        for i in 1..<max(1, stages.count - 1) where stages[i - 1] == stages[i + 1] && stages[i] != stages[i - 1] {
            stages[i] = stages[i - 1]
        }
        // The night ends at the last real wake-up, as WHOOP's does: under 15 minutes that
        // look like sleep after 15+ minutes awake in bed don't stretch it.
        let end = Self.lastWakeUp(stages)
        if end < stages.count {
            stages = Array(stages[..<end]); night = Array(night[..<end])
        }
        // The night starts 5 minutes before the first 10 minutes of unbroken sleep, as WHOOP's
        // does: lying still but awake before that isn't in bed.
        if let first = stages.indices.first(where: { i in
            i + 20 <= stages.count && stages[i..<(i + 20)].allSatisfy { $0 != .awake } }), first > 10 {
            stages = Array(stages[(first - 10)...]); night = Array(night[(first - 10)...])
        }

        let asleep = stages.filter { $0 != .awake }.count
        // Latency: first epoch that starts 10 minutes (20 epochs) of sleep.
        var onset = 0
        for i in stages.indices {
            let end = min(stages.count, i + 20)
            if stages[i..<end].allSatisfy({ $0 != .awake }) { onset = i; break }
        }
        // Wake events: every awake bout after falling asleep (not the final
        // wake-up). Whoop counts short ones:
        var wakeups = 0, run = 0
        for s in stages[onset...] {
            if s == .awake { run += 1 } else { if run >= 1 { wakeups += 1 }; run = 0 }
        }
        // What the app shows: WHOOP's split of the sleep (see whoopSplit). HRV, resting HR and
        // breathing below keep the band's own stages, which they were checked on.
        let shown = Self.whoopSplit(night, stages)
        var mins: [SleepStage: Double] = [:]
        for s in SleepStage.allCases { mins[s] = Double(shown.filter { $0 == s }.count) / epochsPerMinute }

        let sleepRR = zip(night, stages).filter { $0.1 == .deep || $0.1 == .light }.flatMap { $0.0.rr }
        // The night's HRV: RMSSD in each 5-minute stretch (10 epochs) that is mostly light or deep
        // sleep (8+ epochs), averaged on the log scale. A night with under 3 such stretches
        // keeps the pooled RMSSD.
        var windowLn: [Double] = []
        var w = 0
        while w + 10 <= night.count {
            let idx = (w..<(w + 10)).filter { stages[$0] == .light || stages[$0] == .deep }
            if idx.count >= 8, let r = HRV.rmssd(idx.flatMap { night[$0].rr }), r > 0 { windowLn.append(log(r)) }
            w += 10
        }
        let nightRMSSD = windowLn.count >= 3 ? Stats.mean(windowLn).map { exp($0) } : HRV.rmssd(sleepRR)
        // Fallback for short nights (see below): mean heart rate during deep (slow-wave)
        // sleep, with the night's last deep stretch counted twice. Falls back to the calmest third
        // when there's no deep sleep with heart rate.
        let deepHR: [Double] = zip(night, stages).compactMap { $0.1 == .deep ? $0.0.bpm : nil }
        var lastDeepHR: [Double] = []
        if let end = stages.lastIndex(of: .deep) {
            var i = end
            while i > 0, stages[i - 1] == .deep { i -= 1 }
            if end - i + 1 >= 10 { lastDeepHR = night[i...end].compactMap(\.bpm) }
        }
        let asleepHR: [Double?] = zip(night, stages).map { $0.1 == .awake ? nil : $0.0.bpm }
        var windows: [Double] = []
        if asleepHR.count >= 10 {
            for i in 0...(asleepHR.count - 10) {
                let w = asleepHR[i..<(i + 10)].compactMap { $0 }
                if w.count >= 8, let m = Stats.mean(w) { windows.append(m) }
            }
        }
        let calm = windows.sorted().prefix(max(1, windows.count / 3))
        // Deep-sleep mean stays as the fallback for short nights.
        let asleepBPM = asleepHR.compactMap { $0 }
        let lowest: Double? = asleepBPM.count >= 120
            ? Stats.percentile(asleepBPM, 50)
            : deepHR.count >= 20 ? Stats.mean(deepHR + lastDeepHR)
            : (windows.isEmpty ? nil : Stats.mean(Array(calm)))
        let temps = night.compactMap(\.skinTemp)

        // Data quality: time with on-wrist heart rate, and sleep with R-R data.
        let inBed = night.first!.start, outOfBed = night.last!.start.addingTimeInterval(Epoch.length)
        let expected = max(1.0, outOfBed.timeIntervalSince(inBed) / Epoch.length)
        let covered = Double(night.filter { Wear.onWrist($0) }.count) / expected
        let sleepEpochs = zip(night, stages).filter { $0.1 != .awake }
        let withRR = sleepEpochs.filter { $0.0.rr.count >= 10 }.count
        let rrShare: Double? = sleepEpochs.isEmpty || !night.contains(where: { !$0.rr.isEmpty })
            ? nil : Double(withRR) / Double(sleepEpochs.count)

        return SleepNight(inBed: inBed, outOfBed: outOfBed,
                          stages: shown, asleepMinutes: Double(asleep) / epochsPerMinute,
                          efficiency: Double(asleep) / Double(stages.count),
                          latencyMinutes: Double(onset) / epochsPerMinute, wakeups: wakeups, minutes: mins,
                          rmssd: nightRMSSD, restingHR: lowest, skinTemp: skinTemp(night), liveOnly: liveOnly ? true : nil,
                          coverage: min(1, covered), hrvCoverage: rrShare,
                          respiratoryRate: respiratoryRate(night, stages: stages), skinTempMean: Stats.mean(temps))
    }

    /// Where the sleep just before `i` began: The heart rate is higher in the first hours, so against the whole night's
    static func firstSleep(_ e: [Epoch], before i: Int) -> Int? {
        let from = max(0, i - 480)
        guard i - from >= 90, let n = analyze(Array(e[from..<i]), minHours: 0.5), n.asleepMinutes >= 45,
              e[i].start.timeIntervalSince(n.outOfBed) <= 20 * 60,
              i - (e[from..<i].firstIndex { $0.start >= n.outOfBed } ?? i) <= 40 else { return nil }
        return e[from..<i].firstIndex { $0.start >= n.inBed }
    }

    /// A saved night whose first sleep was cut off (see firstSleep), whole again from its records
    /// (`epochs` from 5 hours before it). nil when nothing was cut off.
    public static func rejoined(_ n: SleepNight, epochs: [Epoch]) -> SleepNight? {
        guard !n.isImported, let whole = analyze(epochs), whole.inBed <= n.inBed.addingTimeInterval(-45 * 60),
              abs(whole.outOfBed.timeIntervalSince(n.outOfBed)) <= 10 * 60, whole.asleepMinutes > n.asleepMinutes else { return nil }
        return whole
    }

    /// WHOOP's skin temperature: the middle value of the night.
    public static func skinTemp(_ night: [Epoch]) -> Double? { Stats.percentile(night.compactMap(\.skinTemp), 50) }

    /// A night saved with the average, moved to the middle value from its own records. nil when
    /// it is already done, isn't the band's, or less than half of its records are there.
    public static func middleSkinTemp(of n: SleepNight, epochs: [Epoch]) -> SleepNight? {
        guard !n.isImported, n.skinTempMean == nil, let mean = n.skinTemp else { return nil }
        let night = epochs.filter { $0.start >= n.inBed && $0.start < n.outOfBed && $0.skinTemp != nil }
        guard Double(night.count) >= n.outOfBed.timeIntervalSince(n.inBed) / Epoch.length / 2, let middle = skinTemp(night) else { return nil }
        var m = n; m.skinTemp = middle; m.skinTempMean = mean
        return m
    }

    /// The minutes of each stage follow the shares below; the
    /// band decides only which minutes they are: deep goes to the calmest, most vagal and
    /// earliest stretches (high 5-minute HRV, low heart rate), REM to the liveliest later ones
    /// (heart rate and its swing above the night's usual, rarely in the first hour), the rest
    /// is light. Awake time is the band's and isn't touched.
    static func whoopSplit(_ night: [Epoch], _ stages: [SleepStage]) -> [SleepStage] {
        let n = night.count
        let asleep = stages.indices.filter { stages[$0] != .awake }
        guard asleep.count >= 20 else { return stages }
        let a = Double(asleep.count) / epochsPerMinute
        let deepN = Int((epochsPerMinute * min(a, max(0, 47 + 0.235 * a))).rounded())
        let remN = Int((epochsPerMinute * min(a - Double(deepN) / epochsPerMinute, max(0, -28 + 0.319 * a))).rounded())
        let usual = Stats.percentile(night.compactMap(\.bpm), 50) ?? 60
        let epochRMSSD = night.map { HRV.rmssd($0.rr) }
        var smoothHR = [Double](repeating: usual, count: n), swing = [Double](repeating: 0, count: n)
        var smoothLn = [Double?](repeating: nil, count: n)
        for i in 0..<n {
            let lo = max(0, i - 5), hi = min(n - 1, i + 5)
            let w = night[lo...hi].compactMap(\.bpm)
            smoothHR[i] = Stats.mean(w) ?? usual
            swing[i] = Stats.sd(w) ?? 0
            smoothLn[i] = Stats.mean(epochRMSSD[lo...hi].compactMap { $0 }.filter { $0 > 0 }.map { log($0) })
        }
        func zScore(_ pop: [Double]) -> (Double) -> Double {
            let m = Stats.mean(pop) ?? 0, sd = max(1e-6, Stats.sd(pop) ?? 1)
            return { ($0 - m) / sd }
        }
        let zHR = zScore(asleep.map { smoothHR[$0] })
        let lnPop = asleep.compactMap { smoothLn[$0] }
        let zLn = zScore(lnPop)
        let zBeat = zScore(asleep.map { night[$0].bpm ?? usual })
        let zSwing = zScore(asleep.map { swing[$0] })
        func deepScore(_ i: Int) -> Double {
            var v = -zHR(smoothHR[i]) - Double(i) / Double(n)
            if lnPop.count > 10, let l = smoothLn[i] { v += zLn(l) }
            return v
        }
        func remScore(_ i: Int) -> Double {
            zBeat(night[i].bpm ?? usual) + zSwing(swing[i]) + Double(i) / Double(n) - (i <= 120 ? 3 : 0)
        }
        var out = stages.map { $0 == .awake ? SleepStage.awake : .light }
        for i in asleep.sorted(by: { deepScore($0) > deepScore($1) }).prefix(deepN) { out[i] = .deep }
        let rest = asleep.filter { out[$0] == .light }
        for i in rest.sorted(by: { remScore($0) > remScore($1) }).prefix(remN) { out[i] = .rem }
        // Smooth isolated epochs (never across awake time).
        for i in 1..<max(1, n - 1) where out[i - 1] == out[i + 1] && out[i] != out[i - 1] && out[i] != .awake && out[i - 1] != .awake {
            out[i] = out[i - 1]
        }
        return out
    }

    /// Breaths per minute while asleep. Breathing speeds the heart up on the
    /// in-breath and slows it on the out-breath (respiratory sinus
    /// arrhythmia), so each breath leaves one bump in the R-R intervals.
    /// Sleep epochs in blocks of 5 minutes; per block `breaths(_:)`; median of
    /// blocks in 6-30 /min, minus `breathingLevel`.
    public static func respiratoryRate(_ night: [Epoch], stages: [SleepStage]) -> Double? {
        let asleep = zip(night, stages).filter { $0.1 != .awake }.map(\.0)
        var rates: [Double] = []
        var k = 0
        while k + 10 <= asleep.count {
            let rr = HRV.clean(asleep[k..<(k + 10)].flatMap(\.rr))
            k += 10
            if let r = breaths(rr) { rates.append(r) }
        }
        return Stats.percentile(rates, 50).map { $0 - breathingLevel }
    }

    /// Breaths per minute in one block of Malik-cleaned R-R (nil under 120 beats or
    /// outside 6-30): R-R minus a 5-beat moving mean, bumps over 3 ms counted per minute
    /// of beats.
    public static func breaths(_ rr: [Double]) -> Double? {
        guard rr.count >= 120 else { return nil }
        var d: [Double] = []
        for i in 2..<(rr.count - 2) { d.append(rr[i] - rr[(i - 2)...(i + 2)].reduce(0, +) / 5) }
        var count = 0
        for i in 1..<(d.count - 1) where d[i] > d[i - 1] && d[i] >= d[i + 1] && d[i] > 3 { count += 1 }
        let r = Double(count) / max(0.1, rr.reduce(0, +) / 60000)
        return (6...30).contains(r) ? r : nil
    }

    /// The bump count reads about half a breath a minute above Whoop's breathing rate, so it is taken off and the band's
    /// numbers sit on Whoop's scale, next to nights imported from Whoop.
    public static let breathingLevel = 0.5

    /// Where the night ends: at the start of the last awake stretch of `awake` epochs or
    /// more when under `tail` epochs come after it (sleep-looking minutes, awake blips),
    /// repeatedly.
    static func lastWakeUp(_ stages: [SleepStage], tail: Int = 40, awake: Int = 30) -> Int {
        var end = stages.count
        while end > 0 {
            var i = end
            var found: Range<Int>?
            while i > 0 {
                guard stages[i - 1] == .awake else { i -= 1; continue }
                var k = i
                while k > 0, stages[k - 1] == .awake { k -= 1 }
                if i - k >= awake { found = k..<i; break }
                i = k
            }
            guard let r = found, r.lowerBound > 0, end - r.upperBound < tail else { break }
            end = r.lowerBound
        }
        return end
    }

    /// A saved night's breathing rate worked out from its records, epochs matched to its
    /// stages by time.
    public static func respiratoryRate(of n: SleepNight, epochs: [Epoch]) -> Double? {
        let pairs = BK.sleepEpochs(n, epochs)
        return respiratoryRate(pairs.map(\.0), stages: pairs.map(\.1))
    }

    /// A saved night's resting HR worked out again from its records, epochs matched to
    /// its stages by time (for recalculating nights saved before the median).
    public static func restingHR(of n: SleepNight, epochs: [Epoch]) -> Double? {
        let pairs = BK.sleepEpochs(n, epochs)
        return restingHR(night: pairs.map(\.0), stages: pairs.map(\.1))
    }

    /// WHOOP's resting HR: the median heart rate over every asleep epoch.
    public static func restingHR(night: [Epoch], stages: [SleepStage]) -> Double? {
        let hr = zip(night, stages).compactMap { $0.1 == .awake ? nil : $0.0.bpm }.filter { (30...220).contains($0) }
        guard hr.count >= 20 else { return nil }
        let s = hr.sorted(), m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }
}
