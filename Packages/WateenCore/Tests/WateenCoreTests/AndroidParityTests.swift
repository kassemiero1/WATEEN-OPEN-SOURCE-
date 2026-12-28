import XCTest
@testable import WateenCore

/// Runs the made-up days of wateen-android/parity through the Swift core and writes
/// every number to swift.json. ParityTest.kt does the same steps under the same names;
/// parity/compare.py checks them. Does nothing unless parity/run.sh starts it.
final class AndroidParityTests: XCTestCase {
    struct E: Decodable { let t: Double, bpm: Double?, rr: [Double], movement: Double?, steps: Int, temp: Double?, motion: Int?, peak: Double? }
    struct R: Decodable { let t: Double, bpm: Int?, rr: [Double], steps: Int?, temp: Double?, motion: Int?, accel: Double? }
    struct P: Decodable { let load: Double, whoop: Double }
    struct Input: Decodable {
        let restingHR: Double, age: Int, weightKg: Double, heightCm: Double, days: Int, t0: Double
        let epochs: [E], records: [R], whoop: [WhoopDay], whoopNaps: [WhoopNap], strain: [P]
        let chunks: [String], standardHR: [String], life: [HealthspanDay], rest: [R], csv: [String: String]
    }

    private var out: [String: Double?] = [:]
    private func put(_ k: String, _ v: Double?) { XCTAssertFalse(out.keys.contains(k), "twice: \(k)"); out.updateValue(v, forKey: k) }
    private func put(_ k: String, _ v: Int?) { put(k, v.map(Double.init)) }
    private func put(_ k: String, _ v: Bool) { put(k, v ? 1.0 : 0.0) }
    private func put(_ k: String, _ v: Date?) { put(k, v?.timeIntervalSince1970) }

    private func putNight(_ k: String, _ n: SleepNight) {
        put("\(k).inBed", n.inBed); put("\(k).outOfBed", n.outOfBed); put("\(k).asleep", n.asleepMinutes)
        put("\(k).efficiency", n.efficiency); put("\(k).latency", n.latencyMinutes); put("\(k).wakeups", n.wakeups)
        put("\(k).rmssd", n.rmssd); put("\(k).rhr", n.restingHR); put("\(k).temp", n.skinTemp); put("\(k).tempMean", n.skinTempMean); put("\(k).breathing", n.respiratoryRate)
        put("\(k).coverage", n.coverage); put("\(k).hrvCoverage", n.hrvCoverage); put("\(k).liveOnly", n.liveOnly == true); put("\(k).lowQuality", n.lowQuality)
        for (i, s) in n.stages.enumerated() { put("\(k).stage.\(i)", s.rawValue) }
        for s in SleepStage.allCases { put("\(k).minutes.\(s.rawValue)", n.minutes[s]) }
    }

    private func unhex(_ s: String) -> [UInt8] {
        let c = Array(s)
        return stride(from: 0, to: c.count, by: 2).map { UInt8(String(c[$0...($0 + 1)]), radix: 16)! }
    }
    /// Bytes as numbers, six at a time (exact in a Double).
    private func put(_ k: String, bytes b: [UInt8]) {
        put("\(k).size", b.count)
        for (i, from) in stride(from: 0, to: b.count, by: 6).enumerated() {
            put("\(k).\(i)", b[from..<min(b.count, from + 6)].reduce(0.0) { $0 * 256 + Double($1) })
        }
    }
    private func putRecord(_ k: String, _ r: BandRecord) {
        put("\(k).time", r.time); put("\(k).bpm", r.bpm); put("\(k).rr", r.rr.reduce(0, +)); put("\(k).steps", r.steps); put("\(k).activity", r.activity)
        put("\(k).temp", r.skinTemp); put("\(k).motion", r.motion?.rawValue); put("\(k).accel", r.accel)
    }

    private func band(_ x: Input, _ records: [BandRecord], _ cal: Calendar) {
        func at(_ t: Double) -> Date { Date(timeIntervalSince1970: t) }
        var assembler = FrameAssembler(), offload = HistoryOffload()
        var n = 0, chunk = 0
        for c in x.chunks {
            for p in assembler.feed(unhex(c)) {
                let k = "band.\(n)"; n += 1
                put("\(k).type", Int(p.type)); put("\(k).seq", Int(p.seq))
                if let h = HeartRateDecoder.realtime(p) { put("\(k).hr", h.bpm); put("\(k).hrTime", h.time); put("\(k).hrRR", h.rr.reduce(0, +)) }
                if let b = BatteryEvent(p) { put("\(k).battery", b.percent); put("\(k).mv", b.millivolts); put("\(k).charging", b.charging) }
                if let t = ConsoleDecoder.text(p) { put("\(k).text", bytes: Array(t.utf8)) }
                put("\(k).tap", TapLearner.signature(p)?.count)
                if let r = CommandResponse(p) {
                    put("\(k).result", Int(r.resultByte)); let h = HelloInfo(body: r.body)
                    put("\(k).helloBattery", h.batteryPercent); put("\(k).helloTime", h.bandTime)
                    put("\(k).firmware", h.firmware.flatMap { FirmwareVersion($0) }?.mayNeedToken == true)
                }
                switch offload.handle(p, now: at(0)) {
                case .persist(let c):
                    put("offload.\(chunk).frames", c.rawFrames.count); put("offload.\(chunk).ack", bytes: offload.saved(token: c.token)!.frame(sequence: 7))
                    for (i, r) in c.records.enumerated() { putRecord("offload.\(chunk).\(i)", r) }
                    chunk += 1
                case .finished(let total): put("offload.total", total)
                case nil: break
                }
            }
        }
        put("band.dropped", assembler.droppedBytes); put("band.bad", assembler.badFrames); put("band.unknown", offload.unknownLayouts)
        for (i, h) in x.standardHR.enumerated() {
            let b = HeartRateDecoder.standard(unhex(h), at: at(0))
            put("standard.hr\(i).bpm", b?.bpm); put("standard.hr\(i).rr", b?.rr.reduce(0, +))
        }

        // What the app sends.
        let alarm = BandAlarmRecord(id: 2, fireAt: at(x.t0 + 0.9), duration: 45, crescendo: true)
        let commands: [BandCommand] = [.setAlarm(alarm), .readAlarm(id: 1), .disableAlarm(id: 3), .disableAllAlarms, .runHaptics(.gentle),
                                       .stopHaptics, .hello, .battery, .dataRange, .startHistory, .realtimeHR(on: true)]
        for (i, c) in commands.enumerated() { put("send.\(i)", bytes: c.frame(sequence: UInt8(200 + i))) }
        for d in 0..<10 {
            for w in [Set<Int>(), [2, 6]] {
                for (h, m) in [(6, 45), (2, 30), (0, 0)] {
                    let a = WakeAlarm(hour: h, minute: m, weekdays: w)
                    put("alarm.\(d).\(w.count).\(h)", a.nextOccurrence(after: at(x.t0 + Double(d) * 86400 + 20000), calendar: cal))
                    put("alarm.spring.\(d).\(w.count).\(h)", a.nextOccurrence(after: at(1772928000 + Double(d) * 43200), calendar: cal))   // March's clock change
                }
            }
        }

        // The file on disk.
        let file = RecordCodec.encode(Array(records.prefix(500)))
        put("file", bytes: Array(file))
        let again = RecordCodec.decode(file)
        put("file.records", again.count); putRecord("file.last", again.last!)
        let live = again.map { r -> BandRecord in var c = r; c.motion = nil; return c }
        put("file.merged", RecordCodec.merge(again + live + Array(records.dropFirst(400).prefix(300))).count)

        // Alerts over a day, one check a minute.
        var memory = BandAlertMemory()
        var points: [StressPoint] = []
        for i in 0..<600 {
            let level: Double = i % 200 > 150 ? 2.4 : 1.1
            points.append(StressPoint(time: at(x.t0 + Double(i) * 60), value: i % 41 == 0 ? nil : level, active: i % 97 == 0))
        }
        let workout = DetectedWorkout(start: at(x.t0 + 6000), end: at(x.t0 + 9000), avgHR: 130, maxHR: 150, strain: 8, stepsPerMinute: nil)
        let kinds: [BandAlertKind] = [.bedtime, .stress, .strainTarget, .workout, .lowBattery]
        for i in 0..<600 {
            let now = at(x.t0 + Double(i) * 60 + 5)
            let battery: Double = i < 300 ? 40 - Double(i) / 10 : 25
            let workouts: [DetectedWorkout] = i > 151 ? [workout] : []
            let inputs = BandAlertInputs(now: now, windDownMinutes: 1290, stress: Array(points.prefix(i + 1)), strain: Double(i) / 40,
                                         strainTarget: 9...12, workouts: workouts, battery: battery,
                                         charging: (280...290).contains(i), quiet: (100...130).contains(i))
            if let kind = BandAlertRules.due(inputs, enabled: Set(kinds), memory: &memory, calendar: cal) { put("alert.\(i)", kinds.firstIndex(of: kind)) }
        }
        put("tap.learn", TapLearner.learn(still: ["event 5"], tapping: ["event 5", "event 5", "event 17", "event 17", "event 4"])?.count)
    }

    private func life(_ x: Input, _ nights: [SleepNight], _ cal: Calendar) {
        func at(_ t: Double) -> Date { Date(timeIntervalSince1970: t) }
        func sum(_ t: String) -> Int { t.utf8.reduce(0) { $0 + Int($1) } }

        // Wateen Age and VO2 max.
        let lab = VO2Reference(date: at(x.t0 - 20 * 86400), value: 46, kind: .lab)
        for (si, sex) in [BiologicalSex.male, .female].enumerated() {
            for lean in [nil, 74.0] as [Double?] {
                for refs in [[], [lab]] {
                    let k = "age.\(si).\(lean != nil).\(refs.count)"
                    let p = HealthspanProfile(age: x.age, sex: sex, heightCm: x.heightCm, weightKg: x.weightKg, leanMassPct: lean)
                    let r = WateenAge.compute(days: x.life, profile: p, asOf: at(x.t0), refs: refs, calendar: cal)
                    let a = r.age, v = r.vo2
                    put("\(k).age", a?.age); put("\(k).range", a?.range); put("\(k).pace", a?.pace); put("\(k).days", a?.days)
                    for (i, c) in (a?.contributions ?? []).enumerated() { put("\(k).years\(i)", c.years); put("\(k).value\(i)", c.value); put("\(k).target\(i)", c.target) }
                    put("\(k).vo2", v?.value); put("\(k).error", v?.error); put("\(k).uth", v?.uth); put("\(k).shift", v?.calibration); put("\(k).index", v?.activityIndex)
                }
            }
        }
        let few = WateenAge.compute(days: Array(x.life.suffix(10)), profile: HealthspanProfile(age: 50, sex: .male, heightCm: 170, weightKg: 70), asOf: at(x.t0), calendar: cal)
        put("age.few", few.age != nil)

        // Caffeine, water, tonight's plan, calories.
        let cups: [(Double, Double)] = [(95, 7), (63, 13), (200, 15)]
        let doses = cups.map { CaffeineDose(milligrams: $0.0, time: at(x.t0 + $0.1 * 3600)) }
        let later = cups.map { CaffeineDose(milligrams: $0.0, time: at(x.t0 + 7 * 86400 + $0.1 * 3600)) }
        for half in [3.0, 5.0, 7.5] {
            let m = CaffeineModel(halfLifeHours: half)
            put("caffeine.\(half).back", m.lookback); put("caffeine.\(half).below", m.timeBelow(50, after: at(x.t0 + 14 * 3600), doses: doses))
            for (i, c) in m.curve(from: at(x.t0), to: at(x.t0 + 90000), step: 3600, doses: doses).enumerated() { put("caffeine.\(half).\(i)", c.milligrams) }
            for h in stride(from: 0, through: 23, by: 5) {
                let p = SleepPlan(now: at(x.t0 + 7 * 86400 + Double(h) * 3600), wakeMinutes: 390, needHours: 7.9, caffeine: m, doses: later, threshold: 40, calendar: cal)
                let k = "plan.\(half).\(h)"
                put("\(k).wake", p.wake); put("\(k).bed", p.bedtime); put("\(k).wind", p.windDown); put("\(k).meal", p.lastMeal)
                put("\(k).coffee", p.coffeeCutoff); put("\(k).left", p.caffeineAtBedtime)
            }
        }
        let water = x.life.suffix(20).map { WaterEntry(milliliters: 250, time: $0.sleepOnset!) }
        for (i, d) in Hydration.dailyTotals(water, endingOn: at(x.t0), days: 9, calendar: cal).enumerated() { put("water.\(i).day", d.day); put("water.\(i).ml", d.milliliters) }
        for (si, sex) in [BiologicalSex.male, .female].enumerated() {
            for a in ActivityLevel.allCases {
                for g in WeightGoal.allCases {
                    let e = EnergyTarget(sex: sex, age: x.age, heightCm: x.heightCm, weightKg: x.weightKg, activity: a, goal: g)
                    let packed: Double = e.kcal * 1e9 + e.proteinG * 1e6
                    put("energy.\(si).\(a.rawValue).\(g.rawValue)", packed + e.carbsG * 1e3 + e.fatG)
                }
            }
        }

        // Hijri dates over ten years, and a day of fasting.
        for d in stride(from: 0, to: 3650, by: 7) {
            let h = HijriDate(at(x.t0 - 5 * 365 * 86400 + Double(d) * 86400), adjustmentDays: d % 5 - 2)
            put("hijri.\(d)", h.year * 10000 + h.month * 100 + h.day)
        }
        for i in 0..<72 {
            let f = FastingDay(now: at(x.t0 + 6 * 86400 + Double(i) * 1800), suhoorEndMinutes: 291, iftarMinutes: 1068, calendar: cal)
            put("fast.\(i).fasting", f.state == .fasting); put("fast.\(i).start", f.fastStart); put("fast.\(i).iftar", f.iftar)
            put("fast.\(i).next", f.nextChange); put("fast.\(i).progress", f.progress)
        }

        // Food.
        put("food.count", FoodLibrary.all.count); put("food.categories", FoodLibrary.categories.count)
        for (i, f) in FoodLibrary.all.enumerated() {
            let packed: Double = f.kcal * 1e6 + f.protein * 1e4 + f.carbs * 100
            put("food.\(i)", packed + f.fat + (f.caffeine ?? 0) * 1e8)
            let words = [f.id, f.arabicName!, f.arabicServing!, f.brand ?? "", f.category!]
            put("food.\(i).id", sum(words.joined()))
        }
        for (q, t) in ["coffee", "EGG", "قهوه", "أرز", "كبسة", "Café", "zz"].enumerated() {
            let hits = FoodLibrary.search(t)
            put("search.\(q)", hits.count)
            for (i, f) in hits.prefix(5).enumerated() { put("search.\(q).\(i)", FoodLibrary.all.firstIndex(of: f)) }
        }
        let products = [
            #"{"status":1,"product":{"product_name":"Laban","brands":" Test, B","serving_quantity":"200","nutriments":{"energy-kcal_serving":120.6,"proteins_serving":"6.5","fat_serving":3}}}"#,
            #"{"status":"success","product":{"product_name_ar":"لبن","nutriments":{"energy_100g":500,"carbohydrates_100g":4.7}}}"#, #"{"status":0}"#, "x",
        ]
        for (i, j) in products.enumerated() {
            let f = OpenFoodFacts.parse(Data(j.utf8), barcode: "6281000000000")
            put("off.\(i)", f.map { (f: FoodItem) -> Double in let a: Double = f.kcal * 1e6 + f.protein * 1e4; return a + f.carbs * 100 + f.fat })
            put("off.\(i).text", f.map { (f: FoodItem) -> Int in sum([f.name, f.serving, f.brand ?? ""].joined(separator: "|")) })
        }

        // A made-up WHOOP export.
        if let w = try? WhoopExport.parse(files: x.csv.mapValues { Data($0.utf8) }) {
            put("whoop.journal", w.journalRows)
            for (i, d) in w.days.enumerated() {
                var v: [Double?] = [d.cycleStart.timeIntervalSince1970, d.recovery, d.restingHR, d.hrv, d.skinTemp, d.spo2, d.strain, d.kcal, d.maxHR, d.avgHR]
                v += [d.sleepOnset?.timeIntervalSince1970, d.wakeOnset?.timeIntervalSince1970, d.asleepMin, d.inBedMin, d.lightMin, d.deepMin]
                v += [d.remMin, d.awakeMin, d.sleepNeedMin, d.efficiency, d.respiratoryRate, d.sleepPerformance, d.sleepDebtMin, d.sleepConsistency]
                for (j, n) in v.enumerated() { put("whoop.day.\(i).\(j)", n) }
            }
            for (i, n) in w.nights.enumerated() {
                put("whoop.night.\(i).asleep", n.asleepMinutes); put("whoop.night.\(i).eff", n.efficiency)
                put("whoop.night.\(i).deep", n.minutes[.deep]); put("whoop.night.\(i).out", n.outOfBed)
            }
            for (i, n) in (w.naps ?? []).enumerated() { put("whoop.nap.\(i).on", n.onset); put("whoop.nap.\(i).wake", n.wake); put("whoop.nap.\(i).asleep", n.asleepMin) }
            for (i, o) in w.workouts.enumerated() {
                put("whoop.workout.\(i).start", o.start); put("whoop.workout.\(i).name", o.name.count)
                put("whoop.workout.\(i).min", o.durationMin); put("whoop.workout.\(i).strain", o.strain)
                for z in 0..<5 { put("whoop.workout.\(i).zone\(z)", o.zoneMinutes?[z]) }
            }
        }

        // Patterns, experiments, response to a coffee.
        var many: [SleepNight] = [], events: [PatternEngine.Event] = [], days: [DaySummary] = [], answers: [Date: [String: Bool]] = [:]
        for w in 0..<4 {
            for n in nights {
                let by = Double(w) * 10 * 86400, i = many.count
                let m = SleepNight(inBed: n.inBed.addingTimeInterval(by), outOfBed: n.outOfBed.addingTimeInterval(by), stages: n.stages, asleepMinutes: n.asleepMinutes,
                                   efficiency: n.efficiency, latencyMinutes: n.latencyMinutes, wakeups: n.wakeups, minutes: n.minutes, rmssd: n.rmssd.map { $0 + Double(w) * 1.7 },
                                   restingHR: n.restingHR, skinTemp: n.skinTemp, source: n.source, liveOnly: n.liveOnly, coverage: n.coverage, hrvCoverage: n.hrvCoverage)
                many.append(m)
                let meal: Double = i % 3 == 0 ? 2 : 5, coffee: Double = i % 2 == 0 ? 4 : 14
                events.append(.init(kind: .meal, time: m.inBed.addingTimeInterval(-meal * 3600)))
                events.append(.init(kind: .caffeine, time: m.inBed.addingTimeInterval(-coffee * 3600)))
                let day = cal.startOfDay(for: m.inBed.addingTimeInterval(-21600))
                days.append(DaySummary(day: day, strain: i % 9 == 4 ? nil : 6 + Double((i * 7) % 11), recovery: nil))
                answers[day] = ["a": i % 2 == 0, "b": i % 5 < 2]
            }
        }
        var found = PatternEngine.run(nights: many, events: events, days: days, calendar: cal)
        found += PatternEngine.journal(nights: many, habits: [(id: "a", title: "A"), (id: "b", title: "B")], answers: answers, calendar: cal)
        found += Experiment.Metric.allCases.compactMap { Experiment(name: "Test", metric: $0, start: at(x.t0 + 20 * 86400), days: 14).result(nights: many) }
        put("patterns", found.count)
        for (i, r) in found.enumerated() {
            put("pattern.\(i).p", r.pValue); put("pattern.\(i).delta", r.delta); put("pattern.\(i).hit", r.hitRate); put("pattern.\(i).strength", r.strength)
            put("pattern.\(i).n", r.exposedCount * 1000 + r.controlCount); put("pattern.\(i).id", r.id.count > 30 ? 1 : r.id.count)   // experiments: a random id
        }
        let rest = x.rest.map { BandRecord(time: at($0.t), bpm: $0.bpm, rr: $0.rr, motion: $0.motion.flatMap(MotionState.init(rawValue:))) }
        let e = InstantResponse.evaluate(at: at(x.t0 + 3600), records: rest)
        put("response.before", e?.beforeBPM); put("response.after", e?.afterBPM); put("response.peak", e?.peakMinutes); put("response.rmssd", e?.afterRMSSD)
    }

    /// The Lab's scoreboard.
    private func lab(_ x: Input, _ epochs: [Epoch], _ cal: Calendar) {
        func hash(_ s: String) -> Double { s.utf8.reduce(7.0) { ($0 * 31 + Double($1)).truncatingRemainder(dividingBy: 1e9) } }
        var nights: [BakeoffNight] = []
        for again in 0...1 {
            let by = Double(again * x.days) * 86400
            for d in 0..<x.days {
                let at = Date(timeIntervalSince1970: x.t0 + Double(d) * 86400 + 12 * 3600)
                func part(_ a: Double, _ b: Double) -> [Epoch] {
                    epochs.filter { $0.start >= at.addingTimeInterval(a * 3600) && $0.start < at.addingTimeInterval(b * 3600) }.map {
                        Epoch(start: $0.start.addingTimeInterval(by), bpm: $0.bpm, rr: $0.rr, movement: $0.movement, steps: $0.steps,
                              skinTemp: $0.skinTemp, motion: $0.motion, peakBPM: $0.peakBPM)
                    }
                }
                nights.append(BakeoffNight(wakeDay: cal.startOfDay(for: at.addingTimeInterval(by + 86400)), sleepWindow: part(0, 24), dayEpochs: part(12, 36)))
            }
        }
        var refs: [ReferenceDay] = []
        for (i, n) in nights.enumerated() {
            let w = Double(i % 5) - 2, day = n.wakeDay
            func seg(_ s: SleepStage, _ a: Double, _ b: Double) -> StageSegment { StageSegment(stage: s, start: day.addingTimeInterval(a), end: day.addingTimeInterval(b)) }
            let values: [BakeoffMetric: Double] = [.recovery: 60 + 8 * w, .hrv: 55 + 4 * w, .restingHR: 54 - w, .respiratoryRate: 14.5 + w / 5,
                                                   .skinTemp: 33.5 + w / 10, .sleepTime: 420 + 9 * w, .strain: 11 + w, .calories: 2400 + 90 * w, .dayMaxHR: 150 + w]
            let stages = ReferenceStages(wakeDay: day, segments: [seg(.light, -3600, 7200), seg(.deep, 7200, 12600), seg(.rem, 12600, 21600)], source: "screenshot")
            var run = WhoopWorkout(start: day.addingTimeInterval(17 * 3600), end: day.addingTimeInterval(18 * 3600), name: "Run", strain: 9 + w, kcal: 400 + 10 * w,
                                   avgHR: 130 + w, maxHR: 160, durationMin: 60)
            run.zoneMinutes = [10, 10, 20, 10, 5]
            refs.append(ReferenceDay(wakeDay: day, values: values, stages: stages, workouts: [run], sources: ["whoop-export"]))
        }
        let boards = Bakeoff.run(nights: nights, references: ReferenceDay.merge([refs], calendar: cal),
                                 profile: BakeoffProfile(age: x.age, female: false, weightKg: x.weightKg, heightCm: x.heightCm), needHours: 7.75, calendar: cal)
        let sure: Set<String> = ["sleep.wateen.1"]
        let chance: Set<String> = ["sleepTime", "efficiency", "lightMin", "deepMin", "remMin", "awakeMin", "stages", "sleepPerformance"]
        for b in boards {
            let m = b.metric.rawValue
            put("lab.\(m).versions", b.versions.count); put("lab.\(m).rows", b.nights.count)
            for v in b.versions where !chance.contains(m) || sure.contains(v.info.id) {
                let k = "lab.\(m).\(v.info.id)"
                put("\(k).pairs", v.pairs * 100 + v.testPairs); put("\(k).miss", v.miss); put("\(k).bias", v.bias); put("\(k).se", v.missSE); put("\(k).test", v.testMiss); put("\(k).kappa", v.kappa); put("\(k).knobs", v.complexity)
                put("\(k).text", hash(v.info.name + v.info.version + v.info.note))
                for (i, n) in b.nights.enumerated() { if let y = n.values[v.info.id] { put("\(k).night\(i)", y) } }
                if let c = b.calibration[v.info.id] { put("\(k).a", c[0]); put("\(k).b", c[1]) }
            }
            if !chance.contains(m) { put("lab.\(m).used", b.versions.firstIndex { $0.info.id == b.inUse(manual: nil)?.id } ?? -1) }
        }
        let hr = boards.first { $0.metric == .hrv }!
        put("lab.csv", hash(ScoresExport.csv(boards: [hr], inUse: [.hrv: hr.inUse(manual: nil)!.id], timeZone: cal.timeZone)))

        // A picked blend and a calibrated version, used live.
        let pick = BakeoffChoice(ids: [.hrv: Blend.id(.hrv), .restingHR: "rhr.sweep.p5.cal", .respiratoryRate: "resp.sweep.mean", .strain: "strain.sweep.lucia",
                                       .sleepTime: "sleep.wateen.1", .recovery: "rec.sweep.full.7d.sd.cdf"],
                                 cal: [.restingHR: [4, 0.9]], blend: [.hrv: ["hrv.median5.1", "hrv.sweep.sleep.180.median"]])
        var made: [SleepNight] = []
        for (i, n) in nights.enumerated() {
            let night = pick.night(from: n.sleepWindow)
            put("live.\(i).has", night != nil)
            guard let night else { continue }
            put("live.\(i).hrv", night.rmssd); put("live.\(i).rhr", night.restingHR); put("live.\(i).asleep", night.asleepMinutes); put("live.\(i).resp", pick.respiratoryRate(night: night, epochs: n.sleepWindow))
            let own = RecoveryScore(night: night, baseline: Baseline(history: made), sleepNeedHours: 7.75, previous: Array(made.suffix(4)))
            put("live.\(i).recovery", pick.recovery(base: own, night: night, history: made, needHours: 7.75)?.score)
            put("live.\(i).strain", pick.strain(base: StrainScore(epochs: n.dayEpochs, restingHR: x.restingHR, age: x.age, female: false),
                                                epochs: n.dayEpochs, restingHR: x.restingHR, age: x.age, female: false)?.strain)
            made.append(night)
        }

        // WHOOP's month next to Wateen's.
        let days: [WhoopDay] = made.enumerated().map { i, n in
            var d = WhoopDay(cycleStart: n.inBed.addingTimeInterval(-50000))
            d.recovery = 50 + Double(i); d.hrv = 52 + Double(i % 4); d.restingHR = 55; d.strain = 10 + Double(i % 3); d.wakeOnset = n.outOfBed; d.asleepMin = 400 + Double(i)
            return d
        }
        let same = WhoopComparison.rows(whoop: days, nights: made, recoveries: made.enumerated().map { (day: $1.outOfBed, score: 40 + 2 * $0) },
                                        days: made.enumerated().map { DaySummary(day: $1.outOfBed, strain: 9 + Double($0 % 5), recovery: nil) }, calendar: cal)
        put("compare.rows", same.count)
        for a in WhoopComparison.agreement(same) {
            put("compare.\(a.metric).n", a.pairs); put("compare.\(a.metric).mean", a.meanDiff); put("compare.\(a.metric).apart", a.meanAbsDiff); put("compare.\(a.metric).r", a.correlation)
        }
    }

    func testWriteResults() throws {
        guard let dir = ProcessInfo.processInfo.environment["WATEEN_PARITY_DIR"] else { throw XCTSkip("only from parity/run.sh") }
        let folder = URL(fileURLWithPath: dir)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let x = try decoder.decode(Input.self, from: Data(contentsOf: folder.appendingPathComponent("input.json")))
        func at(_ t: Double) -> Date { Date(timeIntervalSince1970: t) }
        let epochs = x.epochs.map {
            Epoch(start: at($0.t), bpm: $0.bpm, rr: $0.rr, movement: $0.movement, steps: $0.steps, skinTemp: $0.temp,
                  motion: $0.motion.flatMap(MotionState.init(rawValue:)), peakBPM: $0.peak)
        }
        let cal = Calendar.current

        // Seconds into 30-second blocks.
        let records = x.records.map {
            BandRecord(time: at($0.t), bpm: $0.bpm, rr: $0.rr, steps: $0.steps, activity: nil, skinTemp: $0.temp,
                       motion: $0.motion.flatMap(MotionState.init(rawValue:)), accel: $0.accel)
        }
        band(x, records, cal)
        for (i, e) in Epoch.build(from: records).enumerated() {
            put("build.\(i).start", e.start); put("build.\(i).bpm", e.bpm); put("build.\(i).rr", e.rr.reduce(0, +)); put("build.\(i).movement", e.movement)
            put("build.\(i).steps", e.steps); put("build.\(i).temp", e.skinTemp); put("build.\(i).motion", e.motion?.rawValue); put("build.\(i).peak", e.peakBPM)
        }

        // Nights and naps, day by day.
        var nights: [SleepNight] = [], naps: [Nap] = []
        for d in 0..<x.days {
            let from = at(x.t0 + Double(d) * 86400 + 12 * 3600), to = from.addingTimeInterval(86400)
            let day = epochs.filter { $0.start >= from && $0.start < to }
            let n = SleepAnalyzer.analyze(day)
            put("day\(d).hasNight", n != nil)
            if let n {
                putNight("day\(d).night", n); nights.append(n)
                put("day\(d).again.rhr", SleepAnalyzer.restingHR(of: n, epochs: day))
                put("day\(d).again.breathing", SleepAnalyzer.respiratoryRate(of: n, epochs: day))
            }
            let rest = day.filter { e in
                guard let n else { return true }
                return e.start < n.inBed.addingTimeInterval(-1800) || e.start > n.outOfBed.addingTimeInterval(1800)
            }
            let all = NapDetector.all(rest)
            put("day\(d).naps", all.count); put("day\(d).napsFinished", NapDetector.finished(rest).count)
            for (i, p) in all.enumerated() { put("day\(d).nap\(i).start", p.start); put("day\(d).nap\(i).end", p.end) }
            naps += all
            for (i, g) in Wear.gaps(day, from: from, to: to).enumerated() { put("day\(d).gap\(i).start", g.start); put("day\(d).gap\(i).end", g.end) }
            put("day\(d).worn", Wear.wornMinutes(day, from: from, to: to))
        }
        let f = nights[0]
        let extra = SleepNight(inBed: f.inBed.addingTimeInterval(30000), outOfBed: f.outOfBed.addingTimeInterval(30000), stages: f.stages,
                               asleepMinutes: 60, efficiency: f.efficiency, latencyMinutes: f.latencyMinutes, wakeups: f.wakeups,
                               minutes: f.minutes, rmssd: f.rmssd, restingHR: f.restingHR, skinTemp: f.skinTemp)
        let split = MainSleep.split(nights + [extra])
        put("split.mains", split.mains.count); put("split.naps", split.naps.count)

        // Strain, activities, stress and calories for each tracking day.
        let zones = HeartZones(restingHR: x.restingHR, maxHR: HeartZones.maxHR(age: x.age, userSet: nil, highestSeen: 189))
        for (i, z) in zones.lowerBounds.enumerated() { put("zones.\(i)", z) }
        var strainOf: [Date: Double] = [:]
        for d in 0..<x.days {
            let now = at(x.t0 + Double(x.days) * 86400 + 12 * 3600)
            guard let s = TrackingDay.span(label: at(x.t0 + Double(d + 1) * 86400 + 6 * 3600), nights: nights, calendar: cal, now: now) else { continue }
            put("day\(d).span.label", s.label); put("day\(d).span.start", s.start); put("day\(d).span.end", s.end)
            let end = s.until(now)
            let day = epochs.filter { $0.start >= s.start && $0.start < end }
            for female in [false, true] {
                let st = StrainScore(epochs: day, restingHR: x.restingHR, age: x.age, female: female, zones: zones)
                put("day\(d).strain.\(female)", st.strain); put("day\(d).trimp.\(female)", st.trimp); put("day\(d).load.\(female)", st.load)
                for (i, m) in st.zoneMinutes.enumerated() { put("day\(d).zone\(i).\(female)", m) }
                if !female { strainOf[s.label] = st.strain }
                let burn = EnergyBurn(epochs: day, elapsed: end.timeIntervalSince(s.start), restingHR: x.restingHR, age: x.age, female: female,
                                      weightKg: x.weightKg, heightCm: x.heightCm, maxHR: zones.maxHR)
                put("day\(d).kcal.active.\(female)", burn.activeKcal); put("day\(d).kcal.resting.\(female)", burn.restingKcal)
            }
            for (i, w) in WorkoutDetector.detect(day, restingHR: x.restingHR, age: x.age, female: false, zones: zones, usualHR: x.restingHR + 2).enumerated() {
                let k = "day\(d).workout\(i)"
                put("\(k).start", w.start); put("\(k).end", w.end); put("\(k).avg", w.avgHR); put("\(k).max", w.maxHR); put("\(k).strain", w.strain); put("\(k).spm", w.stepsPerMinute)
            }
            let t = StressMonitor.day(day, restingHR: x.restingHR, baselineLnRMSSD: 3.7)
            put("day\(d).stress.points", t.points.count); put("day\(d).stress.average", t.average); put("day\(d).stress.high", t.highMinutes)
            put("day\(d).stress.medium", t.mediumMinutes); put("day\(d).stress.low", t.lowMinutes)
            for (i, p) in t.points.enumerated() { put("day\(d).stress.\(i)", p.value); put("day\(d).moving.\(i)", p.active) }
        }

        // Need, sleep score and recovery, with the standard tuning and a fitted one.
        let fitted = WhoopTuningFit.fit(days: x.whoop, naps: x.whoopNaps, strain: x.strain.map { .init(load: $0.load, whoop: $0.whoop) })
        put("fit.strainStart", fitted.strainStart); put("fit.strainRise", fitted.strainRise); put("fit.hrv", fitted.wHRV); put("fit.middle", fitted.recoveryMiddle); put("fit.rhr", fitted.wRHR)
        put("fit.sleep", fitted.wSleep); put("fit.breathing", fitted.wBreathing); put("fit.base", fitted.sleepBaseHours)
        put("fit.points", fitted.strainPoints + 100 * fitted.recoveryPoints + 10000 * fitted.sleepPoints + 1000000 * fitted.needPoints)
        put("fit.err", (fitted.strainErr + fitted.recoveryErr + fitted.sleepErr).reduce(0, +))
        defer { WhoopTuning.current = .standard }
        for (name, tuning) in [("standard", WhoopTuning.standard), ("fitted", fitted)] {
            WhoopTuning.current = tuning
            for (i, n) in nights.enumerated() {
                let before = Array(nights[..<i])
                let need = SleepNeed.hours(base: 7.75, strain: 11.3, recentNights: before, strainOfDay: { strainOf[$0] }, naps: naps)
                put("\(name).\(i).need", need)
                put("\(name).\(i).debt", SleepDebt.hours(nights: before, needHours: 7.75, naps: naps, strainOfDay: { strainOf[$0] }))
                let s = SleepScore(night: n, previous: before, needHours: need, naps: naps)
                put("\(name).\(i).sleep", s.score); put("\(name).\(i).hours", s.hours); put("\(name).\(i).regularity", s.regularity)
                guard let r = RecoveryScore(night: n, baseline: Baseline(history: before), sleepNeedHours: need, previous: before, naps: naps) else { continue }
                put("\(name).\(i).recovery", r.score); put("\(name).\(i).hrvZ", r.hrvZ); put("\(name).\(i).rhrZ", r.rhrZ); put("\(name).\(i).breathingZ", r.breathingZ)
                put("\(name).\(i).tempDelta", r.tempDelta); put("\(name).\(i).breathingPoints", r.breathingPoints)
                for (j, v) in r.drivers.enumerated() { put("\(name).\(i).driver\(j)", v.points) }
            }
            for t in [0, 3, 20, 90, 300, 5000] { put("\(name).strainOf.\(t)", StrainScore.fromLoad(Double(t))); put("\(name).loadOf.\(t)", StrainScore.load(forStrain: Double(t % 23))) }
            for z in 0...4 {
                put("\(name).projected.\(z)", StrainPlanner.projected(currentLoad: 20, minutes: 35, zone: z))
                put("\(name).toReach.\(z)", StrainPlanner.minutesToReach(12, currentLoad: 20, zone: z))
            }
        }
        WhoopTuning.current = .standard
        for (i, s) in RecoveryHistory.scores(nights: nights, sleepNeedHours: 8).enumerated() { put("history.\(i)", s.score.score) }

        // Cycle, calories against WHOOP's.
        let cycle = CycleModel(periodStarts: [0, 27, 57, 84].map { at(x.t0 + ($0 - 80) * 86400) }, calendar: cal)
        put("cycle.length", cycle.averageLength)
        let phases: [CycleModel.Phase] = [.menstrual, .follicular, .ovulation, .luteal]
        for d in stride(from: -90, through: 40, by: 3) {
            let m = at(x.t0 + Double(d) * 86400 + 5000)
            put("cycle.\(d).day", cycle.day(on: m)); put("cycle.\(d).phase", cycle.phase(on: m).flatMap { phases.firstIndex(of: $0) })
            put("cycle.\(d).next", cycle.nextPeriod(after: m))
        }
        let runs = [(120.0, 400.0), (135.0, 610.0), (150.0, 600.0)].map { hr, kcal in
            WhoopWorkout(start: at(x.t0), end: nil, name: "Run", strain: nil, kcal: kcal, avgHR: hr, maxHR: nil, durationMin: 50, zoneMinutes: nil)
        }
        let burn = BurnModel(restingHR: x.restingHR, maxHR: nil, age: x.age, female: false, weightKg: x.weightKg, heightCm: x.heightCm).calibrated(to: runs)
        put("burn.scale", burn.scale); put("burn.kcal", burn.kcal(avgHR: 140, minutes: 45))

        life(x, nights, cal)
        lab(x, epochs, cal)
        try JSONEncoder().encode(out).write(to: folder.appendingPathComponent("swift.json"))
    }
}
