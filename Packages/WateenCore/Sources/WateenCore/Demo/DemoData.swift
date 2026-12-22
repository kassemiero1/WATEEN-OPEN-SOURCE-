import Foundation

// MARK: - Demo data (synthetic, for reviewing the app before the band)
//
// Makes about three weeks of believable band records: sleep in ~90-minute
// cycles (deep early, REM later), beat-to-beat intervals with breathing in
// them, skin temperature, motion, steps and some evening workouts. It also
// makes a matching "Whoop" export with noise, so the Scoreboard has something
// to score. None of it is real and none of it touches the real store.

public struct DemoDataset: Sendable {
    public var records: [BandRecord]
    public var whoop: WhoopImport
    public var screenshots: [ReferenceStages]
}

/// Small seeded generator so the demo looks the same every time.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// 0..<1
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
    /// Standard normal (Box-Muller).
    mutating func normal() -> Double {
        let u = max(1e-12, unit()), v = unit()
        return sqrt(-2 * log(u)) * cos(2 * .pi * v)
    }
}

public enum DemoData {
    /// Seconds per record. The codec keeps up to 8 beats per record, so 4 s
    /// covers every beat up to 120 bpm (workout beats are partly dropped).
    static let step: TimeInterval = 4

    private enum Phase { case awake, inBedAwake, light, deep, rem, walk, workout }

    public static func make(end: Date, days: Int = 21, seed: UInt64 = 2026,
                            age: Int = 30, female: Bool = false, calendar: Calendar = .current) -> DemoDataset {
        var rng = SeededRandom(seed: seed)
        let today = calendar.startOfDay(for: end)
        let first = calendar.date(byAdding: .day, value: -days, to: today)!
        var records: [BandRecord] = []
        records.reserveCapacity(days * 21_600)
        var whoopDays: [WhoopDay] = []
        var workouts: [WhoopWorkout] = []
        var shots: [ReferenceStages] = []
        var latent = 0.0
        var stepsCounter = 0
        var beatClock = first.addingTimeInterval(18 * 3600)
        var rrPhase = 0.0
        var debt = 0.0

        // Each loop: the evening before `wake day` 18:00 to the wake day 18:00.
        for d in 1...days {
            let wakeDay = calendar.date(byAdding: .day, value: d, to: first)!
            let evening = wakeDay.addingTimeInterval(-6 * 3600)
            let dayEnd = min(end, wakeDay.addingTimeInterval(18 * 3600))
            guard evening < end else { break }
            latent = 0.6 * latent + 0.8 * rng.normal()
            let rest = 54 - 2.5 * latent + rng.normal() * 0.8
            let rmssd = 58 * exp(0.16 * latent + 0.05 * rng.normal())
            let resp = 14.5 + 0.5 * rng.normal()
            let nightTemp = 34.3 + 0.25 * rng.normal() + (latent < -1.3 ? 0.5 : 0)
            let inBed = wakeDay.addingTimeInterval(-50 * 60 + rng.normal() * 35 * 60)
            let latency = max(4, 12 + rng.normal() * 5)
            let onset = inBed.addingTimeInterval(latency * 60)
            let sleepHours = min(8.8, max(5.2, 7.1 + 0.6 * rng.normal()))
            let wake = onset.addingTimeInterval(sleepHours * 3600)
            let outOfBed = wake.addingTimeInterval(rng.range(3, 12) * 60)

            // Sleep stages per minute.
            var stages: [Phase] = []
            let total = Int(sleepHours * 60)
            var m = 0, cycle = 0
            while m < total {
                let deep = max(0, Int(38 - 11 * Double(cycle) + rng.normal() * 5))
                let rem = min(40, Int(8 + 8 * Double(cycle) + rng.normal() * 4))
                let light = max(20, 90 - deep - rem + Int(rng.normal() * 8))
                let lead = light / 2
                stages += Array(repeating: .light, count: lead)
                stages += Array(repeating: .deep, count: deep)
                stages += Array(repeating: .light, count: light - lead)
                stages += Array(repeating: .rem, count: max(0, rem))
                if rng.unit() < 0.7 { stages += Array(repeating: .inBedAwake, count: Int(rng.range(1, 5))) }
                m = stages.count; cycle += 1
            }
            stages = Array(stages.prefix(total))
            func stageAt(_ t: Date) -> Phase? {
                guard t >= onset, t < wake else { return nil }
                let i = Int(t.timeIntervalSince(onset) / 60)
                return i < stages.count ? stages[i] : nil
            }

            // The day: walks and maybe an evening workout.
            var walks: [(Date, Date)] = []
            var t0 = outOfBed.addingTimeInterval(20 * 60)
            while t0 < wakeDay.addingTimeInterval(17 * 3600) {
                let len = rng.range(6, 18) * 60
                walks.append((t0, t0.addingTimeInterval(len)))
                t0 = t0.addingTimeInterval(len + rng.range(35, 80) * 60)
            }
            var workout: (start: Date, end: Date, peak: Double, name: String)?
            if d % 7 != 0, rng.unit() < 0.6 {
                let s = wakeDay.addingTimeInterval(17 * 3600 - 60 * 60 + rng.normal() * 20 * 60)
                let names = ["Running", "Functional Fitness", "Cycling", "Weightlifting"]
                workout = (s, s.addingTimeInterval(rng.range(35, 60) * 60), rng.range(140, 168),
                           names[Int(rng.unit() * Double(names.count)) % names.count])
            }
            func phase(_ t: Date) -> Phase {
                if let s = stageAt(t) { return s }
                if t >= inBed && t < outOfBed { return .inBedAwake }
                if let w = workout, t >= w.start && t < w.end { return .workout }
                if walks.contains(where: { t >= $0.0 && t < $0.1 }) { return .walk }
                return .awake
            }

            // Records.
            var t = evening
            var lastHR = rest + 18
            while t < dayEnd {
                let p = phase(t)
                let hour = calendar.component(.hour, from: t)
                var target: Double, hrv: Double, accel: Double, temp: Double
                var motion: MotionState, activity = 0
                switch p {
                case .deep: target = rest + 1; hrv = rmssd * 1.3; accel = 0.004; temp = nightTemp + 0.1; motion = .sleep
                case .light: target = rest + 4; hrv = rmssd; accel = 0.007; temp = nightTemp; motion = .sleep
                case .rem: target = rest + 8 + 3 * rng.normal(); hrv = rmssd * 0.8; accel = 0.006; temp = nightTemp - 0.1; motion = .sleep
                case .inBedAwake: target = rest + 12; hrv = rmssd * 0.7; accel = 0.03 + 0.04 * rng.unit(); temp = nightTemp - 0.3; motion = .still
                case .awake: target = rest + 18 + (hour >= 13 && hour < 15 ? 4 : 0); hrv = rmssd * 0.5; accel = 0.04 + 0.05 * rng.unit(); temp = 32.8; motion = .wake
                case .walk: target = rest + 42; hrv = rmssd * 0.3; accel = 0.25; temp = 32.4; motion = .wake; activity = 1
                case .workout:
                    let w = workout!
                    let x = t.timeIntervalSince(w.start) / w.end.timeIntervalSince(w.start)
                    let ramp = min(1, x / 0.2) * min(1, (1 - x) / 0.1 + 0.6)
                    target = rest + 30 + (w.peak - rest - 30) * ramp + 4 * sin(x * 20)
                    hrv = 8; accel = 0.7; temp = 32.0; motion = .wake; activity = 2
                }
                lastHR += (target - lastHR) * (p == .workout || p == .walk ? 0.25 : 0.12) + rng.normal() * 0.6
                let hr = max(38, lastHR)
                if activity > 0 { stepsCounter += activity == 2 ? 5 : Int(rng.range(4, 6)) }

                // Beats for this record, with breathing (RSA) and noise.
                var rr: [Double] = []
                let recEnd = t.addingTimeInterval(step)
                if beatClock < t { beatClock = t }
                while beatClock < recEnd {
                    let mean = 60000 / hr
                    rrPhase += 2 * .pi * resp / 60 * mean / 1000
                    let v = mean + hrv * 0.5 * sin(rrPhase) + hrv * 0.45 * rng.normal()
                    let beat = max(300, min(2000, v))
                    if rr.count < 8 { rr.append(beat) }
                    beatClock = beatClock.addingTimeInterval(beat / 1000)
                }
                records.append(BandRecord(time: t, bpm: Int(hr.rounded()), rr: rr, steps: stepsCounter,
                                          activity: activity, skinTemp: temp + rng.normal() * 0.05,
                                          motion: motion, accel: max(0, accel + rng.normal() * 0.002)))
                t = recEnd
            }

            // Whoop's numbers for this night and day, with noise.
            func minutes(_ s: Phase) -> Double { Double(stages.filter { $0 == s }.count) }
            let light = minutes(.light), deepM = minutes(.deep), remM = minutes(.rem)
            let awakeM = minutes(.inBedAwake) + latency + outOfBed.timeIntervalSince(wake) / 60
            let asleep = light + deepM + remM
            let inBedMin = outOfBed.timeIntervalSince(inBed) / 60
            let need = 8 * 60 + debt * 0.3
            debt = max(0, min(180, debt + (8 * 60 - asleep)))
            let rec = 100 / (1 + exp(-(1.3 * latent + 0.35 + 0.3 * rng.normal())))
            var day = WhoopDay(cycleStart: onset)
            day.recovery = (rec * 0.98).rounded()
            day.restingHR = (rest + rng.normal()).rounded()
            day.hrv = (rmssd * (1 + 0.08 * rng.normal())).rounded()
            day.skinTemp = ((nightTemp + rng.normal() * 0.1) * 10).rounded() / 10
            day.spo2 = ((95.8 + 0.8 * rng.normal()) * 10).rounded() / 10
            day.sleepOnset = onset; day.wakeOnset = wake
            day.asleepMin = (asleep * (1 + 0.04 * rng.normal())).rounded()
            day.inBedMin = inBedMin.rounded()
            day.lightMin = (light * (1 + 0.1 * rng.normal())).rounded()
            day.deepMin = (deepM * (1 + 0.12 * rng.normal())).rounded()
            day.remMin = (remM * (1 + 0.12 * rng.normal())).rounded()
            day.awakeMin = (awakeM * (1 + 0.1 * rng.normal())).rounded()
            day.sleepNeedMin = need.rounded()
            day.sleepDebtMin = debt.rounded()
            day.efficiency = ((asleep / inBedMin) * 100).rounded()
            day.sleepPerformance = min(100, (asleep / need * 100).rounded())
            day.respiratoryRate = ((resp + 0.3 * rng.normal()) * 10).rounded() / 10

            // Day strain, calories and HR from the generated day (wake to 18:00 + estimate of the evening).
            let dayRecs = records.filter { $0.time >= outOfBed && $0.time < dayEnd }
            let dayEpochs = Epoch.build(from: dayRecs)
            let hrs = dayEpochs.compactMap(\.bpm)
            if hrs.count > 60 {
                let s = StrainScore(epochs: dayEpochs, restingHR: rest, age: age, female: female)
                day.strain = ((s.strain * 1.05 + 1.2 + 0.6 * rng.normal()) * 10).rounded() / 10
                day.avgHR = (hrs.reduce(0, +) / Double(hrs.count)).rounded()
                day.maxHR = hrs.max()?.rounded()
                day.kcal = (1750 + s.trimp * 5.5 + 80 * rng.normal()).rounded()
            }
            if let w = workout, w.end <= end {
                let ep = Epoch.build(from: records.filter { $0.time >= w.start && $0.time < w.end })
                let s = StrainScore(epochs: ep, restingHR: rest, age: age, female: female)
                let wh = ep.compactMap(\.bpm)
                let dur = w.end.timeIntervalSince(w.start) / 60
                workouts.append(WhoopWorkout(start: w.start, end: w.end, name: w.name,
                                             strain: ((s.strain * 0.95 + 1.0 + 0.5 * rng.normal()) * 10).rounded() / 10,
                                             kcal: (dur * rng.range(8, 11)).rounded(),
                                             avgHR: wh.isEmpty ? nil : (wh.reduce(0, +) / Double(wh.count)).rounded(),
                                             maxHR: wh.max()?.rounded(), durationMin: dur.rounded(),
                                             zoneMinutes: s.zoneMinutes.map { max(0, ($0 + rng.normal()).rounded()) }))
            }
            whoopDays.append(day)

            // A "checked screenshot" for the last five nights, from the true stages.
            if d > days - 5 {
                var segs: [StageSegment] = []
                var i = 0
                while i < stages.count {
                    var j = i
                    while j < stages.count && stages[j] == stages[i] { j += 1 }
                    let st: SleepStage = stages[i] == .deep ? .deep : stages[i] == .rem ? .rem : stages[i] == .light ? .light : .awake
                    segs.append(StageSegment(stage: st, start: onset.addingTimeInterval(Double(i) * 60),
                                             end: onset.addingTimeInterval(Double(j) * 60)))
                    i = j
                }
                shots.append(ReferenceStages(wakeDay: wakeDay, segments: segs, source: "screenshot", checked: true))
            }
        }
        return DemoDataset(records: records,
                           whoop: WhoopImport(days: whoopDays, workouts: workouts, journalRows: 0, naps: []),
                           screenshots: shots)
    }
}
