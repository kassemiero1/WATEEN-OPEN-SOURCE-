package com.wateen.shared.bakeoff

import com.wateen.shared.health.*
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.imports.WhoopWorkout
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.sqrt
import kotlinx.serialization.Serializable

// Port of Scoreboard.swift: every recorded night through every version of every metric, against WHOOP's numbers.

/** WHOOP's numbers for one wake-up day, from any source. */
@Serializable
data class ReferenceDay(val wakeDay: Moment, val values: Map<BakeoffMetric, Double> = emptyMap(), val stages: ReferenceStages? = null,
                        val workouts: List<WhoopWorkout> = emptyList(), val sources: List<String> = emptyList()) {
    operator fun get(m: BakeoffMetric) = values[m]
    /** What's missing here comes from [o]. */
    fun filled(o: ReferenceDay) = copy(
        values = o.values + values, stages = if (stages == null || (!stages.checked && o.stages?.checked == true)) o.stages ?: stages else stages,
        workouts = workouts.ifEmpty { o.workouts }, sources = (sources + o.sources).distinct(),
    )

    companion object {
        fun merge(lists: List<List<ReferenceDay>>, cal: Cal = Cal()): Map<Moment, ReferenceDay> {
            val out = LinkedHashMap<Moment, ReferenceDay>()
            for (r in lists.flatten()) { val d = cal.startOfDay(r.wakeDay); out[d] = out[d]?.filled(r) ?: r.copy(wakeDay = d) }
            return out
        }

        fun from(whoop: WhoopImport, cal: Cal = Cal()): List<ReferenceDay> {
            val out = LinkedHashMap<Moment, ReferenceDay>()
            fun percent(v: Double?) = v?.let { if (it <= 1) it * 100 else it }
            for (w in whoop.days) {
                val day = cal.startOfDay(w.wakeOnset ?: (w.cycleStart + 86400.0))
                val values = run {
                    listOf(BakeoffMetric.recovery to w.recovery, BakeoffMetric.hrv to w.hrv, BakeoffMetric.restingHR to w.restingHR, BakeoffMetric.respiratoryRate to w.respiratoryRate,
                        BakeoffMetric.skinTemp to w.skinTemp, BakeoffMetric.spo2 to w.spo2, BakeoffMetric.sleepTime to w.asleepMin, BakeoffMetric.inBed to w.inBedMin,
                        BakeoffMetric.efficiency to percent(w.efficiency), BakeoffMetric.lightMin to w.lightMin, BakeoffMetric.deepMin to w.deepMin, BakeoffMetric.remMin to w.remMin,
                        BakeoffMetric.awakeMin to w.awakeMin, BakeoffMetric.sleepPerformance to percent(w.sleepPerformance), BakeoffMetric.sleepNeed to w.sleepNeedMin,
                        BakeoffMetric.sleepDebt to w.sleepDebtMin, BakeoffMetric.strain to w.strain, BakeoffMetric.calories to w.kcal, BakeoffMetric.dayAvgHR to w.avgHR, BakeoffMetric.dayMaxHR to w.maxHR)
                }
                out[day] = ReferenceDay(day, values.mapNotNull { (m, v) -> v?.let { m to it } }.toMap(), sources = listOf("whoop-export"))
            }
            for (w in whoop.workouts) {
                val day = cal.startOfDay(w.start)
                val r = out[day] ?: ReferenceDay(day, sources = listOf("whoop-export"))
                out[day] = r.copy(workouts = r.workouts + w)
            }
            return out.values.sortedBy { it.wakeDay.t }
        }
    }
}

/** One recorded night: 18:00 the evening before to 14:00, and the wake day itself. */
class BakeoffNight(val wakeDay: Moment, val sleepWindow: List<Epoch>, val dayEpochs: List<Epoch>)

data class VersionScore(
    val info: MethodInfo,
    /** Nights used to choose, their mean miss (or mean disagreement in %) and mean difference. */
    val pairs: Int, val miss: Double?, val bias: Double?, val kappa: Double?, val missSE: Double? = null,
    /** Held-out nights: never used to choose or calibrate. */
    val testPairs: Int = 0, val testMiss: Double? = null,
) {
    val allPairs get() = pairs + testPairs
    /** 0 = written by hand; sweeps, blends and calibration add more. */
    val complexity get() = (if (".sweep." in info.id) 1 else 0) + (if (Blend.MARKER in info.id) 2 else 0) + (if (info.id.endsWith(Calibration.SUFFIX)) 2 else 0)
}

/** Every 4th paired night is held out, so its miss is an honest check of the winner. */
object Holdout {
    const val EVERY = 4
    const val MIN_NIGHTS = 8

    fun testDays(rows: List<NightValues>): Set<Moment> {
        val paired = rows.filter { it.reference != null && it.values.isNotEmpty() }.map { it.day }.sorted()
        return if (paired.size < MIN_NIGHTS) emptySet() else paired.filterIndexed { i, _ -> i % EVERY == EVERY - 1 }.toSet()
    }
    internal fun errors(id: String, rows: List<NightValues>) = rows.mapNotNull { r -> val v = r.values[id]; if (r.reference == null || v == null) null else v - r.reference }
    internal fun se(misses: List<Double>): Double? = if (misses.size < 2) null else Stats.sd(misses)!! / sqrt(misses.size.toDouble())
}

/** One night (or workout) with WHOOP's value and each version's. */
data class NightValues(val day: Moment, val label: String?, val reference: Double?, val values: Map<String, Double>)

data class MetricBoard(
    val metric: BakeoffMetric, val versions: List<VersionScore>, val nights: List<NightValues>,
    /** a and b for the "calibrated" versions: WHOOP is about a + b x value. */
    val calibration: Map<String, List<Double>> = emptyMap(), val blends: Map<String, List<String>> = emptyMap(),
) {
    val ranked: List<VersionScore> by lazy { versions.filter { it.miss != null }.sortedWith(compareBy({ it.miss }, { it.info.id })) + versions.filter { it.miss == null } }
    /** The closest few, always with the version in use. */
    fun top(n: Int, manual: String?): List<VersionScore> {
        val list = ranked.take(n)
        val id = inUse(manual)?.id ?: return list
        return if (list.any { it.info.id == id }) list else list + versions.filter { it.info.id == id }.take(1)
    }
    val whoopNights get() = nights.count { it.reference != null }

    /** The smallest miss once there are enough nights; within one standard error of it, the simplest version. */
    val winner: VersionScore? by lazy {
        val ok = versions.filter { it.allPairs >= AUTO_PICK_NIGHTS && it.miss != null }
        ok.minByOrNull { it.miss!! }?.let { best ->
            val limit = best.miss!! + (best.missSE ?: 0.0)
            ok.filter { it.miss!! <= limit + 1e-9 }.minWithOrNull(compareBy({ it.complexity }, { it.miss }, { it.info.id }))
        }
    }
    /** A choice made by hand, else the winner, else Wateen's own. */
    fun inUse(manual: String?): MethodInfo? = versions.firstOrNull { it.info.id == manual }?.info
        ?: if (metric in MANUAL_ONLY) versions.firstOrNull()?.info else winner?.info ?: versions.firstOrNull()?.info

    companion object {
        const val AUTO_PICK_NIGHTS = 10
        /** Never switched by the scoreboard itself. */
        val MANUAL_ONLY = setOf(BakeoffMetric.strain)
    }
}

object Bakeoff {
    private val need = MethodInfo("need.wateen.1", "Wateen", "1", "Base need + 0.05 h per strain point over 10 + a third of the last 3 nights' shortfall (max 1.5 h).")
    private val debt = MethodInfo("debt.wateen.1", "Wateen", "1", "The part of need that comes from the last 3 nights' shortfall (a third of it, max 1.5 h).")
    private val dayHR = MethodInfo("dayhr.wateen.1", "Wateen", "2", "Over every worn epoch of the wake day: beats / time for the average, highest single reading for max.")
    private val workoutHR = MethodInfo("wohr.wateen.1", "Wateen", "2", "Over Whoop's workout window: beats / time for the average, highest single reading for max.")
    private val zones = MethodInfo("zones.wateen.1", "Wateen", "1", "Minutes at 50-60 ... 90-100 % of HR max, compared zone by zone; the number is the total minutes apart, so lower is better.")
    private val detect = MethodInfo("detect.wateen.1", "Wateen", "1", "10+ min at 50 %+ of heart-rate reserve; a Whoop workout counts as found when they overlap by half.")

    fun infos(m: BakeoffMetric): List<MethodInfo> = when (m) {
        BakeoffMetric.hrv -> HRVMethods.all.map { it.info }
        BakeoffMetric.restingHR -> RHRMethods.all.map { it.info }
        BakeoffMetric.respiratoryRate -> RespMethods.all.map { it.info }
        BakeoffMetric.skinTemp -> TempMethods.all.map { it.info }
        BakeoffMetric.spo2 -> emptyList()
        BakeoffMetric.recovery -> RecoveryMethods.all.map { it.info }
        BakeoffMetric.sleepNeed -> listOf(need)
        BakeoffMetric.sleepDebt -> listOf(debt)
        BakeoffMetric.strain, BakeoffMetric.workoutStrain -> StrainMethods.all.map { it.info }
        BakeoffMetric.calories, BakeoffMetric.workoutCalories -> CalorieMethods.all.map { it.info }
        BakeoffMetric.dayAvgHR, BakeoffMetric.dayMaxHR -> listOf(dayHR)
        BakeoffMetric.workoutAvgHR, BakeoffMetric.workoutMaxHR -> listOf(workoutHR)
        BakeoffMetric.workoutZones -> listOf(zones)
        BakeoffMetric.workoutFound -> listOf(detect)
        else -> SleepMethods.all.map { it.info }
    }

    private fun <F> values(list: List<Method<F>>, run: (F) -> Double?): Map<String, Double> {
        val out = LinkedHashMap<String, Double>()
        for (m in list) run(m.run)?.let { out[m.info.id] = it }
        return out
    }

    fun run(nights: List<BakeoffNight>, references: Map<Moment, ReferenceDay>, profile: BakeoffProfile, needHours: Double, cal: Cal = Cal()): List<MetricBoard> {
        val rows = HashMap<BakeoffMetric, MutableList<NightValues>>()
        val stageScores = HashMap<String, MutableList<StageAgreement>>()
        val inputs = mutableListOf<RecoveryInput>()
        val past = mutableListOf<SleepNight>()
        var lastStrain: Double? = null
        fun add(m: BakeoffMetric, day: Moment, ref: Double?, v: Map<String, Double>, label: String? = null) {
            if (v.isNotEmpty() || ref != null) rows.getOrPut(m) { mutableListOf() } += NightValues(day, label, ref, v)
        }
        fun one(info: MethodInfo, v: Double?) = if (v == null) emptyMap() else mapOf(info.id to v)

        for (n in nights.sortedBy { it.wakeDay.t }) {
            val day = cal.startOfDay(n.wakeDay)
            val ref = references[day]

            val needed = SleepNeed.hours(needHours, lastStrain, past, cal = cal)
            add(BakeoffMetric.sleepNeed, day, ref?.get(BakeoffMetric.sleepNeed), one(need, needed * 60))
            add(BakeoffMetric.sleepDebt, day, ref?.get(BakeoffMetric.sleepDebt), one(debt, SleepDebt.hours(past, needHours, cal = cal) * 60))

            // Every way of finding and staging the night.
            val evening = Evening(n.sleepWindow)
            val v = HashMap<BakeoffMetric, LinkedHashMap<String, Double>>()
            var base: SleepNight? = null
            for (method in SleepMethods.all) {
                val night = method.run(evening) ?: continue
                val id = method.info.id
                if (id == SleepMethods.core[0].info.id) base = night
                fun put(m: BakeoffMetric, x: Double) { v.getOrPut(m) { LinkedHashMap() }[id] = x }
                put(BakeoffMetric.sleepTime, night.asleepMinutes)
                put(BakeoffMetric.inBed, night.outOfBed.since(night.inBed) / 60)
                put(BakeoffMetric.efficiency, night.efficiency * 100)
                put(BakeoffMetric.lightMin, night.minutes[SleepStage.LIGHT] ?: 0.0)
                put(BakeoffMetric.deepMin, night.minutes[SleepStage.DEEP] ?: 0.0)
                put(BakeoffMetric.remMin, night.minutes[SleepStage.REM] ?: 0.0)
                put(BakeoffMetric.awakeMin, night.minutes[SleepStage.AWAKE] ?: 0.0)
                put(BakeoffMetric.sleepPerformance, minOf(100.0, night.asleepMinutes / (needed * 60) * 100))
                ref?.stages?.let { StageAgreement.score(night, it) }?.let { put(BakeoffMetric.stages, it.agreement * 100); stageScores.getOrPut(id) { mutableListOf() } += it }
            }
            for (m in SLEEP) add(m, day, ref?.get(m) ?: (if (m == BakeoffMetric.sleepTime) ref?.stages?.asleepMinutes else null), v[m].orEmpty())
            if (ref?.stages != null) add(BakeoffMetric.stages, day, 100.0, v[BakeoffMetric.stages].orEmpty())

            // The night's signals over Wateen's own sleep, so every version sees the same night.
            val b = base
            if (b != null && !b.lowQuality) {
                val slept = Slept(b, n.sleepWindow)
                for ((m, list) in listOf(BakeoffMetric.hrv to HRVMethods.all, BakeoffMetric.restingHR to RHRMethods.all, BakeoffMetric.respiratoryRate to RespMethods.all, BakeoffMetric.skinTemp to TempMethods.all))
                    add(m, day, ref?.get(m), values(list) { it(slept) })
                if (b.rmssd != null && b.restingHR != null) {
                    val input = RecoveryInput(b.rmssd, b.restingHR, b.asleepMinutes / 60, b.efficiency, b.skinTemp, b.respiratoryRate, SleepScore(b, past.takeLast(8), needed, cal = cal).score?.toDouble())
                    add(BakeoffMetric.recovery, day, ref?.get(BakeoffMetric.recovery), values(RecoveryMethods.all) { it(input, inputs, needHours) })
                    inputs += input
                }
                past += b
            }
            add(BakeoffMetric.spo2, day, ref?.get(BakeoffMetric.spo2), emptyMap())

            // The wake day. A WHOOP cycle is a full day, resting burn included.
            val rest = b?.restingHR ?: inputs.lastOrNull()?.restingHR ?: 60.0
            // Wateen's own strain counts from the usual resting heart rate.
            val usual = Baseline(past).effortRestingHR ?: rest
            fun strains(w: Worn): Map<String, Double> = values(StrainMethods.all) { it(w, rest, profile.age, profile.female) }.toMutableMap().also { m ->
                val own = StrainMethods.core[0]
                own.run(w, usual, profile.age, profile.female)?.let { m[own.info.id] = it }
            }
            val worn = Worn(n.dayEpochs)
            val strain = strains(worn)
            add(BakeoffMetric.strain, day, ref?.get(BakeoffMetric.strain), strain)
            add(BakeoffMetric.calories, day, ref?.get(BakeoffMetric.calories), values(CalorieMethods.all) { it(worn, 1440.0, rest, profile) })
            add(BakeoffMetric.dayAvgHR, day, ref?.get(BakeoffMetric.dayAvgHR), one(dayHR, Epoch.averageHR(n.dayEpochs)))
            add(BakeoffMetric.dayMaxHR, day, ref?.get(BakeoffMetric.dayMaxHR), one(dayHR, n.dayEpochs.filter { it.bpm != null }.mapNotNull { it.topBPM }.maxOrNull()))
            lastStrain = strain[StrainMethods.core[0].info.id]

            // WHOOP's workouts, each over its own window.
            val found = WorkoutDetector.detect(n.dayEpochs, rest, profile.age, profile.female)
            for (w in ref?.workouts.orEmpty()) {
                val end = w.end ?: (w.start + (w.durationMin ?: 30.0) * 60)
                val length = end.since(w.start)
                val overlap = found.maxOfOrNull { maxOf(0.0, minOf(it.end, end).since(maxOf(it.start, w.start))) } ?: 0.0
                add(BakeoffMetric.workoutFound, w.start, 100.0, one(detect, if (overlap >= length / 2) 100.0 else 0.0), w.name)
                val ep = n.dayEpochs.filter { it.start >= w.start && it.start < end }
                val part = Worn(ep)
                if (part.beats < 10) continue
                add(BakeoffMetric.workoutStrain, w.start, w.strain, strains(part), w.name)
                add(BakeoffMetric.workoutCalories, w.start, w.kcal, values(CalorieMethods.all) { it(part, length / 60, rest, profile) }, w.name)
                add(BakeoffMetric.workoutAvgHR, w.start, w.avgHR, one(workoutHR, Epoch.averageHR(ep)), w.name)
                add(BakeoffMetric.workoutMaxHR, w.start, w.maxHR, one(workoutHR, ep.mapNotNull { it.topBPM }.maxOrNull()), w.name)
                w.zoneMinutes?.let { z -> add(BakeoffMetric.workoutZones, w.start, 0.0, one(zones, StrainScore.of(ep, rest, profile.age, profile.female).zoneMinutes.zip(z).sumOf { (x, y) -> abs(x - y) }), w.name) }
            }
        }
        return BakeoffMetric.entries.map { m -> board(m, rows[m].orEmpty().sortedByDescending { it.day.t }, stageScores) }
    }

    private val SLEEP = listOf(BakeoffMetric.sleepTime, BakeoffMetric.inBed, BakeoffMetric.efficiency, BakeoffMetric.lightMin, BakeoffMetric.deepMin, BakeoffMetric.remMin, BakeoffMetric.awakeMin, BakeoffMetric.sleepPerformance)

    private fun board(m: BakeoffMetric, list: List<NightValues>, stageScores: Map<String, List<StageAgreement>>): MetricBoard {
        val test = Holdout.testDays(list)
        fun score(info: MethodInfo, rows: List<NightValues>): VersionScore {
            val (held, train) = rows.partition { it.day in test }
            val diffs = Holdout.errors(info.id, train)
            val tested = Holdout.errors(info.id, held)
            val stages = m == BakeoffMetric.stages
            return VersionScore(info, diffs.size, Stats.mean(diffs.map { abs(it) }), if (stages) null else Stats.mean(diffs),
                if (stages) Stats.mean(stageScores[info.id].orEmpty().mapNotNull { it.kappa }) else null, Holdout.se(diffs.map { abs(it) }), tested.size, Stats.mean(tested.map { abs(it) }))
        }
        val own = infos(m).map { score(it, list) }
        if (m !in Calibration.METRICS) return MetricBoard(m, own, list)
        val blend = Blend.make(m, own, list)
        val rows = blend?.rows ?: list
        val all = if (blend == null) own else own + score(blend.info, rows)
        val extra = Calibration.versions(all, rows.filter { it.day !in test }, rows.filter { it.day in test })
        return MetricBoard(m, all + extra.map { it.first }, rows, extra.associate { (s, c) -> s.info.id to c }, blend?.let { mapOf(it.info.id to it.parts) }.orEmpty())
    }
}

/** The average of the three versions closest on the training nights. */
object Blend {
    const val MARKER = ".blend."
    class Made(val info: MethodInfo, val parts: List<String>, val rows: List<NightValues>)
    fun id(m: BakeoffMetric) = m.name + MARKER + "top3"

    internal fun make(m: BakeoffMetric, versions: List<VersionScore>, rows: List<NightValues>): Made? {
        val top = versions.filter { it.pairs >= 5 && it.miss != null }.sortedBy { it.miss }.take(3)
        if (top.size < 3) return null
        val parts = top.map { it.info.id }
        return Made(MethodInfo(id(m), "Blend of top 3", "1", "The average of the three closest versions: " + top.joinToString("; ") { it.info.name } + "."), parts, rows.map { r ->
            val x = parts.mapNotNull { r.values[it] }
            if (x.size < parts.size) r else r.copy(values = r.values + (id(m) to Stats.mean(x)!!))
        })
    }
}

/** WHOOP is about a + b x value, fitted on training nights and scored leave-one-out. */
object Calibration {
    const val SUFFIX = ".cal"
    internal val METRICS = setOf(BakeoffMetric.hrv, BakeoffMetric.restingHR, BakeoffMetric.recovery, BakeoffMetric.strain, BakeoffMetric.respiratoryRate, BakeoffMetric.skinTemp, BakeoffMetric.calories)

    fun fit(x: List<Double>, y: List<Double>): Pair<Double, Double>? {
        if (x.size < 3) return null
        val mx = Stats.mean(x)!!; val my = Stats.mean(y)!!
        var sxy = 0.0
        var sxx = 0.0
        for (i in x.indices) { sxy += (x[i] - mx) * (y[i] - my); sxx += (x[i] - mx) * (x[i] - mx) }
        if (sxx <= 1e-9) return my - mx to 1.0
        val b = (sxy / sxx).coerceIn(0.33, 3.0)
        return my - b * mx to b
    }

    internal fun versions(raw: List<VersionScore>, train: List<NightValues>, test: List<NightValues>): List<Pair<VersionScore, List<Double>>> {
        fun xy(id: String, rows: List<NightValues>) = rows.mapNotNull { r -> val x = r.values[id]; if (r.reference == null || x == null) null else x to r.reference }
        return raw.filter { it.pairs >= 5 && it.miss != null }.sortedBy { it.miss }.take(8).mapNotNull { v ->
            val pairs = xy(v.info.id, train)
            val diffs = pairs.indices.mapNotNull { i ->
                val rest = pairs.filterIndexed { j, _ -> j != i }
                fit(rest.map { it.first }, rest.map { it.second })?.let { (a, b) -> a + b * pairs[i].first - pairs[i].second }
            }
            val (a, b) = fit(pairs.map { it.first }, pairs.map { it.second }) ?: return@mapNotNull null
            if (diffs.isEmpty()) return@mapNotNull null
            val misses = diffs.map { abs(it) }
            val held = xy(v.info.id, test).map { (x, y) -> abs(a + b * x - y) }
            VersionScore(MethodInfo(v.info.id + SUFFIX, v.info.name + ", calibrated", v.info.version,
                v.info.note + " Then corrected to Whoop's scale: ${fixed(a, 2)} + ${fixed(b, 3)} × value, fitted on your training nights."),
                misses.size, Stats.mean(misses), Stats.mean(diffs), null, Holdout.se(misses), held.size, Stats.mean(held)) to listOf(a, b)
        }
    }
}

/** The version in use for each metric; a missing one is Wateen's own. What the live numbers follow. */
@Serializable
data class BakeoffChoice(val ids: Map<BakeoffMetric, String> = emptyMap(), val cal: Map<BakeoffMetric, List<Double>> = emptyMap(), val blend: Map<BakeoffMetric, List<String>> = emptyMap()) {
    /** One method or a blend's parts; null keeps the default. */
    internal fun <F> methods(m: BakeoffMetric, list: List<Method<F>>): List<F>? {
        val id = ids[m]?.removeSuffix(Calibration.SUFFIX) ?: return null
        val wanted = if (Blend.MARKER in id) blend[m].orEmpty().ifEmpty { return null } else listOf(id)
        return wanted.map { p -> list.firstOrNull { it.info.id == p }?.run ?: return null }
    }
    private fun <F> average(fns: List<F>, run: (F) -> Double?): Double? = Stats.mean(fns.map { run(it) ?: return null })
    fun calibrated(m: BakeoffMetric) = ids[m]?.endsWith(Calibration.SUFFIX) == true
    fun adjust(m: BakeoffMetric, x: Double?): Double? {
        val c = cal[m]
        return if (x == null || c == null || c.size != 2 || !calibrated(m)) x else c[0] + c[1] * x
    }

    /** The night with the chosen sleep, HRV and resting heart rate methods. */
    fun night(epochs: List<Epoch>): SleepNight? {
        val sleep = (SleepMethods.all.firstOrNull { it.info.id == ids[BakeoffMetric.sleepTime] } ?: SleepMethods.core[0]).run
        val n = sleep(Evening(epochs)) ?: return null
        val h = methods(BakeoffMetric.hrv, HRVMethods.all)
        val r = methods(BakeoffMetric.restingHR, RHRMethods.all)
        if (h == null && r == null && cal[BakeoffMetric.hrv] == null && cal[BakeoffMetric.restingHR] == null) return n
        val slept = Slept(n, epochs)
        return n.copy(rmssd = adjust(BakeoffMetric.hrv, if (h != null) average(h) { it(slept) } else n.rmssd),
            restingHR = adjust(BakeoffMetric.restingHR, if (r != null) average(r) { it(slept) } else n.restingHR))
    }

    fun respiratoryRate(night: SleepNight, epochs: List<Epoch>): Double? = Slept(night, epochs).let { s ->
        adjust(BakeoffMetric.respiratoryRate, average(methods(BakeoffMetric.respiratoryRate, RespMethods.all) ?: listOf(RespMethods.core[0].run)) { it(s) }) }

    fun recovery(base: RecoveryScore?, night: SleepNight, history: List<SleepNight>, needHours: Double, cal: Cal): RecoveryScore? {
        if (base == null || isOwn(ids[BakeoffMetric.recovery]) || night.rmssd == null || night.restingHR == null) return base
        val fns = methods(BakeoffMetric.recovery, RecoveryMethods.all) ?: return base
        fun input(n: SleepNight, perf: Double?) = RecoveryInput(n.rmssd!!, n.restingHR!!, n.asleepMinutes / 60, n.efficiency, n.skinTemp, n.respiratoryRate, perf)
        val inputs = history.filter { it.rmssd != null && it.restingHR != null && !it.lowQuality }.map { input(it, null) }
        val tonight = input(night, SleepScore(night, history.takeLast(8), needHours, cal = cal).score?.toDouble())
        return adjust(BakeoffMetric.recovery, average(fns) { it(tonight, inputs, needHours) })?.let { base.overriding(it.roundedInt()) } ?: base
    }

    fun strain(base: StrainScore?, epochs: List<Epoch>, restingHR: Double, age: Int, female: Boolean): StrainScore? {
        if (base == null || isOwn(ids[BakeoffMetric.strain])) return base
        val worn = Worn(epochs)
        val fns = methods(BakeoffMetric.strain, StrainMethods.all) ?: return base
        return adjust(BakeoffMetric.strain, average(fns) { it(worn, restingHR, age, female) })?.let { base.overriding(it) } ?: base
    }

    companion object {
        fun isOwn(id: String?) = id == null || (".wateen." in id && !id.endsWith(Calibration.SUFFIX))

        /** What the boards put in use. Picks frozen by a lock stay, with only the ones made by hand on top. */
        fun from(boards: List<MetricBoard>, manual: (BakeoffMetric) -> String?, frozen: BakeoffChoice? = null): BakeoffChoice {
            val ids = frozen?.ids.orEmpty().toMutableMap(); val cal = frozen?.cal.orEmpty().toMutableMap(); val blend = frozen?.blend.orEmpty().toMutableMap()
            for (b in boards) {
                if (frozen != null && manual(b.metric) == null) continue
                val id = b.inUse(manual(b.metric))?.id
                ids.remove(b.metric); cal.remove(b.metric); blend.remove(b.metric)
                if (id == null) continue
                ids[b.metric] = id
                b.calibration[id]?.let { cal[b.metric] = it }
                b.blends[id.removeSuffix(Calibration.SUFFIX)]?.let { blend[b.metric] = it }
            }
            // One detector gives sleep time and stages: stages lead when scored.
            val st = boards.firstOrNull { it.metric == BakeoffMetric.stages }
            if (frozen == null && st != null && (st.winner != null || manual(BakeoffMetric.stages) != null))
                st.inUse(manual(BakeoffMetric.stages))?.id?.let { ids[BakeoffMetric.sleepTime] = it } ?: ids.remove(BakeoffMetric.sleepTime)
            return BakeoffChoice(ids, cal, blend)
        }
    }
}
