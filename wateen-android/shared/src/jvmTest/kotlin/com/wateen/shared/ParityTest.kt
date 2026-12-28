package com.wateen.shared

import com.wateen.shared.age.*
import com.wateen.shared.bakeoff.*
import com.wateen.shared.band.*
import com.wateen.shared.cycle.CycleModel
import com.wateen.shared.faith.*
import com.wateen.shared.health.*
import com.wateen.shared.imports.WhoopExport
import com.wateen.shared.imports.WhoopComparison
import com.wateen.shared.imports.WhoopDay
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.imports.WhoopNap
import com.wateen.shared.imports.WhoopWorkout
import com.wateen.shared.intake.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import kotlin.test.Test
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * Runs the made-up days through the Kotlin core and writes every number to
 * kotlin.json. AndroidParityTests.swift does the same steps under the same
 * names; parity/compare.py checks them. Runs only from parity/run.sh.
 */
class ParityTest {
    @Serializable class E(val t: Double, val bpm: Double?, val rr: List<Double>, val movement: Double?, val steps: Int, val temp: Double?, val motion: Int?, val peak: Double?)
    @Serializable class R(val t: Double, val bpm: Int?, val rr: List<Double>, val steps: Int?, val temp: Double?, val motion: Int?, val accel: Double?)
    @Serializable class P(val load: Double, val whoop: Double)
    @Serializable class Input(val restingHR: Double, val age: Int, val weightKg: Double, val heightCm: Double, val days: Int, val t0: Double,
        val epochs: List<E>, val records: List<R>, val whoop: List<WhoopDay>, val whoopNaps: List<WhoopNap>, val strain: List<P>,
        val chunks: List<String>, val standardHR: List<String>, val life: List<HealthspanDay>, val rest: List<R>, val csv: Map<String, String>)

    private val out = LinkedHashMap<String, Double?>()
    private fun put(k: String, v: Double?) { check(k !in out) { "twice: $k" }; out[k] = v }
    private fun put(k: String, v: Int?) = put(k, v?.toDouble())
    private fun put(k: String, v: Boolean) = put(k, if (v) 1 else 0)
    private fun put(k: String, v: Moment?) = put(k, v?.t)

    private fun putNight(k: String, n: SleepNight) {
        put("$k.inBed", n.inBed); put("$k.outOfBed", n.outOfBed); put("$k.asleep", n.asleepMinutes)
        put("$k.efficiency", n.efficiency); put("$k.latency", n.latencyMinutes); put("$k.wakeups", n.wakeups)
        put("$k.rmssd", n.rmssd); put("$k.rhr", n.restingHR); put("$k.temp", n.skinTemp); put("$k.tempMean", n.skinTempMean); put("$k.breathing", n.respiratoryRate)
        put("$k.coverage", n.coverage); put("$k.hrvCoverage", n.hrvCoverage); put("$k.liveOnly", n.liveOnly == true); put("$k.lowQuality", n.lowQuality)
        n.stages.forEachIndexed { i, s -> put("$k.stage.$i", s.raw) }
        for (s in SleepStage.entries) put("$k.minutes.${s.raw}", n.minutes[s])
    }

    private fun unhex(s: String) = s.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    /** Bytes as numbers, six at a time (exact in a Double). */
    private fun put(k: String, b: ByteArray) { put("$k.size", b.size); b.toList().chunked(6).forEachIndexed { i, c -> put("$k.$i", c.fold(0.0) { a, v -> a * 256 + (v.toInt() and 0xFF) }) } }

    private fun putRecord(k: String, r: BandRecord) {
        put("$k.time", r.time); put("$k.bpm", r.bpm); put("$k.rr", r.rr.sum()); put("$k.steps", r.steps); put("$k.activity", r.activity)
        put("$k.temp", r.skinTemp); put("$k.motion", r.motion?.raw); put("$k.accel", r.accel)
    }

    private fun band(x: Input, records: List<BandRecord>, cal: Cal) {
        val assembler = FrameAssembler()
        val offload = HistoryOffload()
        var n = 0
        var chunk = 0
        for (c in x.chunks) for (p in assembler.feed(unhex(c))) {
            val k = "band.$n"; n += 1
            put("$k.type", p.type); put("$k.seq", p.seq)
            HeartRateDecoder.realtime(p)?.let { put("$k.hr", it.bpm); put("$k.hrTime", it.timeUnix.toDouble()); put("$k.hrRR", it.rrMs.sum()) }
            BatteryEvent.from(p)?.let { put("$k.battery", it.percent); put("$k.mv", it.millivolts); put("$k.charging", it.charging) }
            ConsoleDecoder.text(p)?.let { put("$k.text", it.encodeToByteArray()) }
            put("$k.tap", TapLearner.signature(p)?.length)
            CommandResponse.from(p)?.let { r ->
                put("$k.result", r.result); val h = HelloInfo(r.body)
                put("$k.helloBattery", h.batteryPercent); put("$k.helloTime", h.bandTimeUnix?.toDouble()); put("$k.firmware", FirmwareVersion.parse(h.firmware)?.mayNeedToken == true)
            }
            when (val e = offload.handle(p, Moment(0.0))) {
                is HistoryOffload.Event.Persist -> {
                    put("offload.$chunk.frames", e.chunk.rawFrames.size); put("offload.$chunk.ack", offload.saved(e.chunk.token)!!.frame(7))
                    e.chunk.records.forEachIndexed { i, r -> putRecord("offload.$chunk.$i", r) }
                    chunk += 1
                }
                is HistoryOffload.Event.Finished -> put("offload.total", e.totalRecords)
                null -> {}
            }
        }
        put("band.dropped", assembler.droppedBytes); put("band.bad", assembler.badFrames); put("band.unknown", offload.unknownLayouts)
        x.standardHR.forEachIndexed { i, h -> HeartRateDecoder.standard(unhex(h), 0).let { put("standard.hr$i.bpm", it?.bpm); put("standard.hr$i.rr", it?.rrMs?.sum()) } }

        // What the app sends.
        val alarm = BandAlarmRecord(id = 2, fireAt = Moment(x.t0 + 0.9), duration = 45, crescendo = true)
        listOf(BandCommand.SetAlarm(alarm), BandCommand.ReadAlarm(1), BandCommand.DisableAlarm(3), BandCommand.DisableAllAlarms, BandCommand.RunHaptics(HapticPattern.gentle),
            BandCommand.StopHaptics, BandCommand.Hello, BandCommand.Battery, BandCommand.DataRange, BandCommand.StartHistory, BandCommand.RealtimeHR(true))
            .forEachIndexed { i, c -> put("send.$i", c.frame(200 + i)) }
        for (d in 0 until 10) for (w in listOf(emptySet(), setOf(2, 6))) for ((h, m) in listOf(6 to 45, 2 to 30, 0 to 0)) {
            put("alarm.$d.${w.size}.$h", WakeAlarm(h, m, w).nextOccurrence(Moment(x.t0 + d * 86400 + 20000), cal))
            put("alarm.spring.$d.${w.size}.$h", WakeAlarm(h, m, w).nextOccurrence(Moment(1772928000.0 + d * 43200), cal))   // March's clock change
        }

        // The file on disk.
        val file = RecordCodec.encode(records.take(500))
        put("file", file)
        val again = RecordCodec.decode(file)
        put("file.records", again.size); putRecord("file.last", again.last())
        put("file.merged", RecordCodec.merge(again + again.map { it.copy(motion = null) } + records.drop(400).take(300)).size)

        // Alerts over a day, one check a minute.
        var memory = BandAlertMemory()
        val points = (0 until 600).map { StressPoint(Moment(x.t0 + it * 60), if (it % 41 == 0) null else if (it % 200 > 150) 2.4 else 1.1, it % 97 == 0) }
        val workout = DetectedWorkout(Moment(x.t0 + 6000), Moment(x.t0 + 9000), 130.0, 150.0, 8.0, null)
        for (i in 0 until 600) {
            val now = Moment(x.t0 + i * 60 + 5)
            val (kind, next) = BandAlertRules.due(BandAlertInputs(now, 1290, points.take(i + 1), i / 40.0, 9.0..12.0, if (i > 151) listOf(workout) else emptyList(),
                if (i < 300) 40 - i / 10.0 else 25.0, i in 280..290, i in 100..130), BandAlertKind.entries.toSet(), memory, cal)
            memory = next
            if (kind != null) put("alert.$i", listOf("bedtime", "stress", "strainTarget", "workout", "lowBattery").indexOf(kind.key))
        }
        put("tap.learn", TapLearner.learn(listOf("event 5"), listOf("event 5", "event 5", "event 17", "event 17", "event 4"))?.length)
    }

    private fun life(x: Input, nights: List<SleepNight>, cal: Cal) {
        // Wateen Age and VO2 max.
        for (sex in Sex.entries) for (lean in listOf(null, 74.0)) for (refs in listOf(emptyList(), listOf(VO2Reference(Moment(x.t0 - 20 * 86400.0), 46.0, VO2Reference.Kind.LAB)))) {
            val k = "age.${sex.ordinal}.${lean != null}.${refs.size}"
            val p = HealthspanProfile(x.age, sex, x.heightCm, x.weightKg, lean)
            val (a, v) = WateenAge.compute(x.life, p, Moment(x.t0), refs, cal)
            put("$k.age", a?.age); put("$k.range", a?.range); put("$k.pace", a?.pace); put("$k.days", a?.days)
            a?.contributions?.forEachIndexed { i, c -> put("$k.years$i", c.years); put("$k.value$i", c.value); put("$k.target$i", c.target) }
            put("$k.vo2", v?.value); put("$k.error", v?.error); put("$k.uth", v?.uth); put("$k.shift", v?.calibration); put("$k.index", v?.activityIndex)
        }
        put("age.few", WateenAge.compute(x.life.takeLast(10), HealthspanProfile(50, Sex.MALE, 170.0, 70.0), Moment(x.t0), cal = cal).first != null)

        // Caffeine, water, tonight's plan, calories.
        val doses = listOf(95.0 to 7, 63.0 to 13, 200.0 to 15).map { (mg, h) -> CaffeineDose(mg, Moment(x.t0 + h * 3600)) }
        for (half in listOf(3.0, 5.0, 7.5)) {
            val m = CaffeineModel(half)
            put("caffeine.$half.back", m.lookback); put("caffeine.$half.below", m.timeBelow(50.0, Moment(x.t0 + 14 * 3600.0), doses))
            m.curve(Moment(x.t0), Moment(x.t0 + 90000.0), 3600.0, doses).forEachIndexed { i, c -> put("caffeine.$half.$i", c.milligrams) }
            for (h in 0..23 step 5) {
                val p = SleepPlan.of(Moment(x.t0 + 7 * 86400.0 + h * 3600), 390, 7.9, m, doses.map { it.copy(time = it.time + 7 * 86400.0) }, 40.0, cal = cal)
                put("plan.$half.$h.wake", p.wake); put("plan.$half.$h.bed", p.bedtime); put("plan.$half.$h.wind", p.windDown); put("plan.$half.$h.meal", p.lastMeal)
                put("plan.$half.$h.coffee", p.coffeeCutoff); put("plan.$half.$h.left", p.caffeineAtBedtime)
            }
        }
        Hydration.dailyTotals(x.life.takeLast(20).map { WaterEntry(250.0, it.sleepOnset!!) }, Moment(x.t0), 9, cal).forEachIndexed { i, (d, ml) -> put("water.$i.day", d); put("water.$i.ml", ml) }
        for (sex in Sex.entries) for (a in ActivityLevel.entries) for (g in WeightGoal.entries) EnergyTarget.of(sex, x.age, x.heightCm, x.weightKg, a, g).let {
            put("energy.${sex.ordinal}.${a.key}.${g.key}", it.kcal * 1e9 + it.proteinG * 1e6 + it.carbsG * 1e3 + it.fatG)
        }

        // Hijri dates over ten years, and a day of fasting.
        for (d in 0 until 3650 step 7) HijriDate.of(Moment(x.t0 - 5 * 365 * 86400.0 + d * 86400), d % 5 - 2, cal).let { put("hijri.$d", it.year * 10000 + it.month * 100 + it.day) }
        for (i in 0 until 72) FastingDay.of(Moment(x.t0 + 6 * 86400.0 + i * 1800), 291, 1068, cal).let {
            put("fast.$i.fasting", it.state == FastingDay.State.FASTING); put("fast.$i.start", it.fastStart); put("fast.$i.iftar", it.iftar); put("fast.$i.next", it.nextChange); put("fast.$i.progress", it.progress)
        }

        // Food.
        FoodLibrary.load(File("../../Packages/WateenCore/Sources/WateenCore/Nutrition/FoodLibraryData.swift").readText())
        put("food.count", FoodLibrary.all.size); put("food.categories", FoodLibrary.categories.size)
        FoodLibrary.all.forEachIndexed { i, f -> put("food.$i", f.kcal * 1e6 + f.protein * 1e4 + f.carbs * 100 + f.fat + (f.caffeine ?: 0.0) * 1e8); put("food.$i.id", (f.id + f.arabicName + f.arabicServing + f.brand.orEmpty() + f.category).encodeToByteArray().sumOf { it.toInt() and 0xFF }) }
        listOf("coffee", "EGG", "قهوه", "أرز", "كبسة", "Café", "zz").forEachIndexed { q, t ->
            val hits = FoodLibrary.search(t); put("search.$q", hits.size); hits.take(5).forEachIndexed { i, f -> put("search.$q.$i", FoodLibrary.all.indexOf(f)) }
        }
        listOf("""{"status":1,"product":{"product_name":"Laban","brands":" Test, B","serving_quantity":"200","nutriments":{"energy-kcal_serving":120.6,"proteins_serving":"6.5","fat_serving":3}}}""",
            """{"status":"success","product":{"product_name_ar":"لبن","nutriments":{"energy_100g":500,"carbohydrates_100g":4.7}}}""", """{"status":0}""", "x").forEachIndexed { i, j ->
            val f = OpenFoodFacts.parse(j, "6281000000000")
            put("off.$i", f?.let { it.kcal * 1e6 + it.protein * 1e4 + it.carbs * 100 + it.fat }); put("off.$i.text", f?.let { it.name + "|" + it.serving + "|" + it.brand.orEmpty() }?.encodeToByteArray()?.sumOf { it.toInt() and 0xFF })
        }

        // A made-up WHOOP export.
        val w = WhoopExport.parse(x.csv, cal)
        put("whoop.journal", w.journalRows)
        w.days.forEachIndexed { i, d ->
            listOf(d.cycleStart.t, d.recovery, d.restingHR, d.hrv, d.skinTemp, d.spo2, d.strain, d.kcal, d.maxHR, d.avgHR, d.sleepOnset?.t, d.wakeOnset?.t, d.asleepMin, d.inBedMin, d.lightMin, d.deepMin,
                d.remMin, d.awakeMin, d.sleepNeedMin, d.efficiency, d.respiratoryRate, d.sleepPerformance, d.sleepDebtMin, d.sleepConsistency).forEachIndexed { j, v -> put("whoop.day.$i.$j", v) }
        }
        w.nights.forEachIndexed { i, n -> put("whoop.night.$i.asleep", n.asleepMinutes); put("whoop.night.$i.eff", n.efficiency); put("whoop.night.$i.deep", n.minutes[SleepStage.DEEP]); put("whoop.night.$i.out", n.outOfBed) }
        w.naps.orEmpty().forEachIndexed { i, n -> put("whoop.nap.$i.on", n.onset); put("whoop.nap.$i.wake", n.wake); put("whoop.nap.$i.asleep", n.asleepMin) }
        w.workouts.forEachIndexed { i, o ->
            put("whoop.workout.$i.start", o.start); put("whoop.workout.$i.name", o.name.length); put("whoop.workout.$i.min", o.durationMin); put("whoop.workout.$i.strain", o.strain)
            for (z in 0 until 5) put("whoop.workout.$i.zone$z", o.zoneMinutes?.get(z))
        }

        // Patterns, experiments, response to a coffee.
        val many = (0 until 4).flatMap { w -> nights.map { n -> val by = w * 10 * 86400.0; n.copy(inBed = n.inBed + by, outOfBed = n.outOfBed + by, rmssd = n.rmssd?.plus(w * 1.7)) } }
        val events = many.flatMapIndexed { i, n -> listOf(PatternEngine.Event(PatternEngine.Event.Kind.MEAL, n.inBed - (if (i % 3 == 0) 2.0 else 5.0) * 3600), PatternEngine.Event(PatternEngine.Event.Kind.CAFFEINE, n.inBed - (if (i % 2 == 0) 4.0 else 14.0) * 3600)) }
        val days = many.mapIndexed { i, n -> DaySummary(cal.startOfDay(n.inBed - 21600.0), if (i % 9 == 4) null else 6.0 + (i * 7) % 11, null) }
        val answers = many.mapIndexed { i, n -> cal.startOfDay(n.inBed - 21600.0) to mapOf("a" to (i % 2 == 0), "b" to (i % 5 < 2)) }.toMap()
        val found = PatternEngine.run(many, events, days, cal) + PatternEngine.journal(many, listOf(PatternEngine.Habit("a", "A"), PatternEngine.Habit("b", "B")), answers, cal) +
            Experiment.Metric.entries.mapNotNull { Experiment("X", "Test", it, Moment(x.t0 + 20 * 86400.0), 14).result(many, cal) }
        put("patterns", found.size)
        found.forEachIndexed { i, r -> put("pattern.$i.p", r.pValue); put("pattern.$i.delta", r.delta); put("pattern.$i.hit", r.hitRate); put("pattern.$i.strength", r.strength); put("pattern.$i.n", r.exposedCount * 1000 + r.controlCount); put("pattern.$i.id", r.id.length) }
        InstantResponse.evaluate(Moment(x.t0 + 3600.0), x.rest.map { BandRecord(Moment(it.t), it.bpm, it.rr, motion = it.motion?.let(MotionState::of)) }).let {
            put("response.before", it?.beforeBPM); put("response.after", it?.afterBPM); put("response.peak", it?.peakMinutes); put("response.rmssd", it?.afterRMSSD)
        }
    }

    /** The Lab's scoreboard. */
    private fun lab(x: Input, epochs: List<Epoch>, cal: Cal) {
        val nights = (0..1).flatMap { again -> val by = again * x.days * 86400.0
            (0 until x.days).map { d ->
                val at = Moment(x.t0 + d * 86400 + 12 * 3600)
                fun part(a: Double, b: Double) = epochs.filter { it.start >= at + a * 3600 && it.start < at + b * 3600 }.map { it.copy(start = it.start + by) }
                BakeoffNight(cal.startOfDay(at + by + 86400.0), part(0.0, 24.0), part(12.0, 36.0))
            }
        }
        val refs = nights.mapIndexed { i, n -> val w = i % 5 - 2.0
            ReferenceDay(n.wakeDay, mapOf(BakeoffMetric.recovery to 60 + 8 * w, BakeoffMetric.hrv to 55 + 4 * w, BakeoffMetric.restingHR to 54 - w, BakeoffMetric.respiratoryRate to 14.5 + w / 5,
                BakeoffMetric.skinTemp to 33.5 + w / 10, BakeoffMetric.sleepTime to 420 + 9 * w, BakeoffMetric.strain to 11 + w, BakeoffMetric.calories to 2400 + 90 * w, BakeoffMetric.dayMaxHR to 150 + w),
                ReferenceStages.of(n.wakeDay, listOf(StageSegment(SleepStage.LIGHT, n.wakeDay - 3600.0, n.wakeDay + 7200.0), StageSegment(SleepStage.DEEP, n.wakeDay + 7200.0, n.wakeDay + 12600.0), StageSegment(SleepStage.REM, n.wakeDay + 12600.0, n.wakeDay + 21600.0)), "screenshot"),
                listOf(WhoopWorkout(n.wakeDay + 17 * 3600.0, n.wakeDay + 18 * 3600.0, "Run", 9 + w, 400 + 10 * w, 130 + w, 160.0, 60.0, listOf(10.0, 10.0, 20.0, 10.0, 5.0))), listOf("whoop-export"))
        }
        val boards = Bakeoff.run(nights, ReferenceDay.merge(listOf(refs), cal), BakeoffProfile(x.age, false, x.weightKg, x.heightCm), 7.75, cal)
        val sure = setOf("sleep.wateen.1")
        val chance = setOf("sleepTime", "efficiency", "lightMin", "deepMin", "remMin", "awakeMin", "stages", "sleepPerformance")
        for (b in boards) {
            val m = b.metric.name
            put("lab.$m.versions", b.versions.size); put("lab.$m.rows", b.nights.size)
            for (v in b.versions) if (m !in chance || v.info.id in sure) {
                val k = "lab.$m.${v.info.id}"
                put("$k.pairs", v.pairs * 100 + v.testPairs); put("$k.miss", v.miss); put("$k.bias", v.bias); put("$k.se", v.missSE); put("$k.test", v.testMiss); put("$k.kappa", v.kappa); put("$k.knobs", v.complexity)
                put("$k.text", (v.info.name + v.info.version + v.info.note).encodeToByteArray().fold(7.0) { a, c -> (a * 31 + (c.toInt() and 0xFF)) % 1e9 })
                b.nights.forEachIndexed { i, n -> n.values[v.info.id]?.let { put("$k.night$i", it) } }
                b.calibration[v.info.id]?.let { put("$k.a", it[0]); put("$k.b", it[1]) }
            }
            if (m !in chance) put("lab.$m.used", b.versions.indexOfFirst { it.info.id == b.inUse(null)?.id })
        }
        val hr = boards.first { it.metric == BakeoffMetric.hrv }
        put("lab.csv", ScoresExport.csv(listOf(hr), mapOf(BakeoffMetric.hrv to hr.inUse(null)!!.id), cal.zone).encodeToByteArray().fold(7.0) { a, c -> (a * 31 + (c.toInt() and 0xFF)) % 1e9 })

        // A picked blend and a calibrated version, used live.
        val pick = BakeoffChoice(mapOf(BakeoffMetric.hrv to Blend.id(BakeoffMetric.hrv), BakeoffMetric.restingHR to "rhr.sweep.p5.cal", BakeoffMetric.respiratoryRate to "resp.sweep.mean", BakeoffMetric.strain to "strain.sweep.lucia",
            BakeoffMetric.sleepTime to "sleep.wateen.1", BakeoffMetric.recovery to "rec.sweep.full.7d.sd.cdf"), mapOf(BakeoffMetric.restingHR to listOf(4.0, 0.9)), mapOf(BakeoffMetric.hrv to listOf("hrv.median5.1", "hrv.sweep.sleep.180.median")))
        val made = mutableListOf<SleepNight>()
        for ((i, n) in nights.withIndex()) {
            val night = pick.night(n.sleepWindow); put("live.$i.has", night != null); if (night == null) continue
            put("live.$i.hrv", night.rmssd); put("live.$i.rhr", night.restingHR); put("live.$i.asleep", night.asleepMinutes); put("live.$i.resp", pick.respiratoryRate(night, n.sleepWindow))
            put("live.$i.recovery", pick.recovery(RecoveryScore.of(night, Baseline(made), 7.75, made.takeLast(4), cal = cal), night, made.toList(), 7.75, cal)?.score)
            put("live.$i.strain", pick.strain(StrainScore.of(n.dayEpochs, x.restingHR, x.age, false), n.dayEpochs, x.restingHR, x.age, false)?.strain)
            made += night
        }

        // WHOOP's month next to Wateen's.
        val days = made.mapIndexed { i, n -> WhoopDay(n.inBed - 50000.0, recovery = 50.0 + i, hrv = 52.0 + i % 4, restingHR = 55.0, strain = 10.0 + i % 3, wakeOnset = n.outOfBed, asleepMin = 400.0 + i) }
        val same = WhoopComparison.rows(days, made, made.mapIndexed { i, n -> n.outOfBed to 40 + 2 * i }, made.mapIndexed { i, n -> DaySummary(n.outOfBed, 9.0 + i % 5, null) }, cal)
        put("compare.rows", same.size)
        WhoopComparison.agreement(same).forEach { put("compare.${it.metric}.n", it.pairs); put("compare.${it.metric}.mean", it.meanDiff); put("compare.${it.metric}.apart", it.meanAbsDiff); put("compare.${it.metric}.r", it.correlation) }
    }

    @Test fun writeResults() {
        val dir = System.getenv("WATEEN_PARITY_DIR") ?: return
        val x = Json { ignoreUnknownKeys = true }.decodeFromString<Input>(File(dir, "input.json").readText())
        val epochs = x.epochs.map { Epoch(Moment(it.t), it.bpm, it.rr, it.movement, it.steps, it.temp, it.motion?.let(MotionState::of), it.peak) }
        val cal = Cal()

        // Seconds into 30-second blocks.
        val records = x.records.map { BandRecord(Moment(it.t), it.bpm, it.rr, it.steps, null, it.temp, it.motion?.let(MotionState::of), it.accel) }
        band(x, records, cal)
        Epoch.build(records).forEachIndexed { i, e ->
                put("build.$i.start", e.start); put("build.$i.bpm", e.bpm); put("build.$i.rr", e.rr.sum()); put("build.$i.movement", e.movement)
                put("build.$i.steps", e.steps); put("build.$i.temp", e.skinTemp); put("build.$i.motion", e.motion?.raw); put("build.$i.peak", e.peakBPM)
            }

        // Nights and naps, day by day.
        val nights = mutableListOf<SleepNight>()
        val naps = mutableListOf<Nap>()
        for (d in 0 until x.days) {
            val from = Moment(x.t0 + d * 86400 + 12 * 3600)
            val day = epochs.filter { it.start >= from && it.start < from + 86400.0 }
            val n = SleepAnalyzer.analyze(day)
            put("day$d.hasNight", n != null)
            if (n != null) {
                putNight("day$d.night", n); nights += n
                put("day$d.again.rhr", SleepAnalyzer.restingHR(n, day)); put("day$d.again.breathing", SleepAnalyzer.respiratoryRate(n, day))
            }
            val rest = day.filter { n == null || it.start < n.inBed - 1800.0 || it.start > n.outOfBed + 1800.0 }
            val all = NapDetector.all(rest)
            put("day$d.naps", all.size); put("day$d.napsFinished", NapDetector.finished(rest).size)
            all.forEachIndexed { i, p -> put("day$d.nap$i.start", p.start); put("day$d.nap$i.end", p.end) }
            naps += all
            Wear.gaps(day, from, from + 86400.0).forEachIndexed { i, g -> put("day$d.gap$i.start", g.start); put("day$d.gap$i.end", g.end) }
            put("day$d.worn", Wear.wornMinutes(day, from, from + 86400.0))
        }
        val split = MainSleep.split(nights + nights.first().let { it.copy(inBed = it.inBed + 30000.0, outOfBed = it.outOfBed + 30000.0, asleepMinutes = 60.0) })
        put("split.mains", split.mains.size); put("split.naps", split.naps.size)

        // Strain, activities, stress and calories for each tracking day.
        val zones = HeartZones(x.restingHR, HeartZones.maxHR(x.age, null, 189.0))
        zones.lowerBounds.forEachIndexed { i, z -> put("zones.$i", z) }
        val strainOf = HashMap<Double, Double>()
        for (d in 0 until x.days) {
            val now = Moment(x.t0 + x.days * 86400 + 12 * 3600)
            val s = TrackingDay.span(Moment(x.t0 + (d + 1) * 86400 + 6 * 3600), nights, cal, now) ?: continue
            put("day$d.span.label", s.label); put("day$d.span.start", s.start); put("day$d.span.end", s.end)
            val end = s.until(now)
            val day = epochs.filter { it.start >= s.start && it.start < end }
            for (female in listOf(false, true)) {
                val st = StrainScore.of(day, x.restingHR, x.age, female, zones)
                put("day$d.strain.$female", st.strain); put("day$d.trimp.$female", st.trimp); put("day$d.load.$female", st.load)
                st.zoneMinutes.forEachIndexed { i, m -> put("day$d.zone$i.$female", m) }
                if (!female) strainOf[s.label.t] = st.strain
                val burn = EnergyBurn.of(day, end.since(s.start), BurnModel.of(x.restingHR, zones.maxHR, x.age, female, x.weightKg, x.heightCm))
                put("day$d.kcal.active.$female", burn.activeKcal); put("day$d.kcal.resting.$female", burn.restingKcal)
            }
            WorkoutDetector.detect(day, x.restingHR, x.age, false, zones = zones, usualHR = x.restingHR + 2).forEachIndexed { i, w ->
                val k = "day$d.workout$i"
                put("$k.start", w.start); put("$k.end", w.end); put("$k.avg", w.avgHR); put("$k.max", w.maxHR); put("$k.strain", w.strain); put("$k.spm", w.stepsPerMinute)
            }
            StressMonitor.day(day, x.restingHR, 3.7).let { t ->
                put("day$d.stress.points", t.points.size); put("day$d.stress.average", t.average); put("day$d.stress.high", t.highMinutes)
                put("day$d.stress.medium", t.mediumMinutes); put("day$d.stress.low", t.lowMinutes)
                t.points.forEachIndexed { i, p -> put("day$d.stress.$i", p.value); put("day$d.moving.$i", p.active) }
            }
        }

        // Need, sleep score and recovery, with the standard tuning and a fitted one.
        val fitted = WhoopTuningFit.fit(x.whoop, x.whoopNaps, x.strain.map { WhoopTuningFit.StrainPoint(it.load, it.whoop) })
        put("fit.strainStart", fitted.strainStart); put("fit.strainRise", fitted.strainRise); put("fit.hrv", fitted.wHRV); put("fit.middle", fitted.recoveryMiddle); put("fit.rhr", fitted.wRHR)
        put("fit.sleep", fitted.wSleep); put("fit.breathing", fitted.wBreathing); put("fit.base", fitted.sleepBaseHours)
        put("fit.points", fitted.strainPoints + 100 * fitted.recoveryPoints + 10000 * fitted.sleepPoints + 1000000 * fitted.needPoints)
        put("fit.err", (fitted.strainErr + fitted.recoveryErr + fitted.sleepErr).sum())
        for ((name, tuning) in listOf("standard" to WhoopTuning.STANDARD, "fitted" to fitted)) {
            WhoopTuning.current = tuning
            for ((i, n) in nights.withIndex()) {
                val before = nights.subList(0, i)
                val need = SleepNeed.hours(7.75, 11.3, before, naps, cal) { strainOf[it.t] }
                put("$name.$i.need", need); put("$name.$i.debt", SleepDebt.hours(before, 7.75, naps, cal) { strainOf[it.t] })
                val s = SleepScore(n, before, need, naps, cal)
                put("$name.$i.sleep", s.score); put("$name.$i.hours", s.hours); put("$name.$i.regularity", s.regularity)
                val r = RecoveryScore.of(n, Baseline(before), need, before, naps, cal) ?: continue
                put("$name.$i.recovery", r.score); put("$name.$i.hrvZ", r.hrvZ); put("$name.$i.rhrZ", r.rhrZ); put("$name.$i.breathingZ", r.breathingZ)
                put("$name.$i.tempDelta", r.tempDelta); put("$name.$i.breathingPoints", r.breathingPoints)
                r.drivers.forEachIndexed { j, v -> put("$name.$i.driver$j", v.points) }
            }
            for (t in listOf(0, 3, 20, 90, 300, 5000)) { put("$name.strainOf.$t", StrainScore.fromLoad(t.toDouble())); put("$name.loadOf.$t", StrainScore.load((t % 23).toDouble())) }
            for (z in 0..4) { put("$name.projected.$z", StrainPlanner.projected(20.0, 35.0, z)); put("$name.toReach.$z", StrainPlanner.minutesToReach(12.0, 20.0, z)) }
        }
        WhoopTuning.current = WhoopTuning.STANDARD
        RecoveryHistory.scores(nights, cal) { 8.0 }.forEachIndexed { i, s -> put("history.$i", s.score.score) }

        // Cycle, calories against WHOOP's.
        val cycle = CycleModel(listOf(0, 27, 57, 84).map { Moment(x.t0 + (it - 80) * 86400.0) }, cal = cal)
        put("cycle.length", cycle.averageLength)
        for (d in -90..40 step 3) { val m = Moment(x.t0 + d * 86400.0 + 5000); put("cycle.$d.day", cycle.day(m)); put("cycle.$d.phase", cycle.phase(m)?.ordinal); put("cycle.$d.next", cycle.nextPeriod(m)) }
        val burn = BurnModel.of(x.restingHR, null, x.age, false, x.weightKg, x.heightCm)
            .calibrated(listOf(120.0 to 400.0, 135.0 to 610.0, 150.0 to 600.0).map { (hr, k) -> WhoopWorkout(Moment(x.t0), name = "Run", kcal = k, avgHR = hr, durationMin = 50.0) })
        put("burn.scale", burn.scale); put("burn.kcal", burn.kcal(140.0, 45.0))

        life(x, nights, cal)
        lab(x, epochs, cal)
        File(dir, "kotlin.json").writeText(Json.encodeToString(out as Map<String, Double?>))
    }
}
