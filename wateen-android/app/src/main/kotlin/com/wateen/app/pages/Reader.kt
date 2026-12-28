package com.wateen.app.pages

import com.wateen.app.band.BandStore
import com.wateen.app.home.Insights
import com.wateen.app.settings.Choices
import com.wateen.app.settings.Profile
import com.wateen.shared.age.*
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.concurrent.ConcurrentHashMap

/** Last night's resting heart rate for effort. */
val Today.effortRest get() = night?.effortRestHR ?: baseline.effortRestingHR ?: 60.0
fun Today.burnModel(p: Person) = p.burnModel(baseline.effortRestingHR ?: effortRest, zones.maxHR)

/** Works out what the pages show, off the main thread. What takes long is remembered. */
class Reader(private val store: BandStore, private val insights: Insights, private val choices: Choices, private val activities: Activities, private val moved: (Moment) -> List<String> = { emptyList() }) {
    private val naps = NapFinder(store)
    @Volatile private var lastPast: PastDay? = null
    /** Finished days' zones and workouts; [forget] when the band has sent more. */
    private val days = ConcurrentHashMap<List<Any?>, StrainDay>()
    private val stressDays = ConcurrentHashMap<List<Any?>, StressSpan>()
    private val nightStress = ConcurrentHashMap<List<Any?>, Double>()
    fun forget() { days.clear(); stressDays.clear(); nightStress.clear(); lastPast = null }

    private fun noon(label: Moment) = label + 12 * 3600.0
    private val need get() = choices.sleepNeed

    suspend fun past(label: Moment): PastDay? = withContext(Dispatchers.Default) {
        lastPast?.takeIf { Cal().sameDay(it.span.label, label) } ?: insights.past(label, Moment.now())?.also { lastPast = it }
    }

    // Each page twice: at once from what is known, then with everything.

    fun sleep(t: Today, label: Moment?, past: PastDay?, now: Moment, detail: SleepDetail = SleepDetail()): SleepReading {
        val night = if (label == null) t.night else past?.night
        val parts = if (label == null) t.lastNeed else past?.need
        val prior = t.nights.filter { n -> night == null || n.outOfBed < night.outOfBed && n.outOfBed > night.outOfBed - 30 * 86400.0 }.takeLast(30)
        return SleepReading(now, label, night, if (label == null) t.sleep else past?.sleep, parts?.total ?: t.tonightNeed ?: need, parts, prior, detail, t.baseline.lnRMSSD != null, t.nightsLeft, t.baseline.skinTemp, if (label == null) t.nap else past?.nap)
    }
    suspend fun sleepWhole(t: Today, label: Moment?, now: Moment): SleepReading = withContext(Dispatchers.Default) {
        val r = sleep(t, label, label?.let { past(it) }, now)
        r.copy(detail = SleepDetail.load(store, naps, r.night, need, r.need, t.baseline.restingHR?.mean, t.baseline.lnRMSSD?.mean, label?.let(::noon) ?: now, Cal()))
    }

    private val emptyWeek get() = Cal().let { c -> Week((6 downTo 0).map { c.startOfDay(Moment.now(), -it) }, emptyMap(), emptyMap()) }

    fun recovery(t: Today, label: Moment?, past: PastDay?, week: Week = emptyWeek): RecoveryReading {
        val cal = Cal()
        return if (label != null) RecoveryReading(label, past?.night, past?.recovery, past?.sleepPercent, week, habits = moved(label))
        else RecoveryReading(null, t.night, t.recovery?.score, t.sleepPercent, week, yesterdayStrain = t.days.firstOrNull { cal.sameDay(it.day, cal.startOfDay(t.day.label, -1)) }?.strain, habits = moved(t.day.label), recovery = t.recovery, baseline = t.baseline, nightsLeft = t.nightsLeft)
    }
    suspend fun recoveryWhole(t: Today, label: Moment?, now: Moment) = withContext(Dispatchers.Default) {
        recovery(t, label, label?.let { past(it) }, Week.load(RecoveryReading.metrics, store, need, label?.let(::noon) ?: now, Cal(), naps)).let { r ->
            // Last night as its ring shows it.
            val at = t.night?.let { n -> r.week.days.indexOf(Cal().startOfDay(n.outOfBed)) } ?: -1; val p = t.sleepPercent
            if (label != null || at < 0 || p == null) r else r.copy(week = r.week.copy(values = r.week.values + (TrendMetric.SLEEP_SCORE to r.week.of(TrendMetric.SLEEP_SCORE).toMutableList().also { it[at] = p.toDouble() })))
        }
    }

    /** The last week of what Coach's answers speak about. */
    suspend fun coachWeek(now: Moment): Week = withContext(Dispatchers.Default) { Week.load(com.wateen.shared.ai.CoachNumber.entries.map { it.metric }, store, need, now, Cal()) }

    fun strain(t: Today, label: Moment?, past: PastDay?, now: Moment, week: Week = emptyWeek, history: List<StrainDay> = emptyList()): StrainReading {
        val person = insights.person(now)
        return if (label != null) StrainReading(now, label, past?.strain, past?.score, past?.recovery, past?.steps, past?.kcal, null, past?.workouts.orEmpty(), history, week, past?.zones ?: t.zones, t.baseline, person, t.strain?.zoneMinutes, t.workouts)
        else StrainReading(now, null, t.strain?.strain, t.strain, t.recovery?.score, t.steps, t.burn?.totalKcal, t.burn?.activeKcal, t.workouts, history, week, t.zones, t.baseline, person)
    }
    suspend fun strainWhole(t: Today, label: Moment?, now: Moment) = withContext(Dispatchers.Default) {
        strain(t, label, label?.let { past(it) }, now, Week.load(StrainReading.metrics, store, need, now, Cal()), before(t, 30, now))
    }

    /** The [count] days before the day of [after], oldest first. */
    private fun before(t: Today, count: Int, after: Moment): List<StrainDay> {
        val cal = Cal(); val person = insights.person(after); val rest = t.baseline.effortRestingHR ?: t.effortRest
        val settled = cal.startOfDay(Moment.now(), -1)
        return (count downTo 1).map { back ->
            val next = cal.startOfDay(after, 1 - back); val day = cal.startOfDay(after, -back)
            fun read() = StrainDay.before(next, 1, store, rest, person, t.zones, cal).first()
            if (day >= settled) read() else days.getOrPut(listOf(day, rest, t.zones.lowerBounds, t.zones.maxHR, person.age, person.female)) { read() }
        }
    }

    /** A detected activity of today or an earlier day, by when it started. */
    suspend fun workout(t: Today, start: Moment): Pair<DetectedWorkout, HeartZones>? {
        fun List<DetectedWorkout>.at() = firstOrNull { kotlin.math.abs(it.start.since(start)) < 1 }
        t.workouts.at()?.let { return it to t.zones }
        val cal = Cal()
        // After midnight, the day before may still hold it.
        for (label in listOf(cal.startOfDay(start), cal.startOfDay(start, -1))) past(label)?.let { p -> p.workouts.at()?.let { return it to p.zones } }
        return null
    }
    suspend fun stats(t: Today, w: DetectedWorkout, zones: HeartZones): ActivityStats = withContext(Dispatchers.Default) {
        val e = Epoch.build(store.records(w.start, w.end))
        val model = t.burnModel(insights.person(Moment.now()))
        activities.note(listOf(logged(w, e, zones, model)))
        ActivityStats.of(w, e, zones, model, activities.month(w.start))
    }
    /** Today's activities, kept to set the next ones against. */
    fun note(t: Today) {
        val model = t.burnModel(insights.person(t.at))
        activities.note(t.workouts.map { logged(it, Epoch.build(store.records(it.start, it.end)), t.zones, model) }, (t.night?.outOfBed ?: t.day.start).t..t.at.t)
    }

    /** Null without enough heart rate. */
    suspend fun strainOf(start: Moment, minutes: Double): Double? = withContext(Dispatchers.Default) {
        val t = insights.today.value ?: return@withContext null
        val p = insights.person(start)
        val e = Epoch.build(store.records(start, start + minutes * 60))
        if (e.count { it.bpm != null } < 5) null else StrainScore.of(e, t.baseline.effortRestingHR ?: t.effortRest, p.age, p.female, t.zones).strain
    }
    fun meter(): WorkoutMeter {
        val now = Moment.now(); val p = insights.person(now); val t = insights.today.value
        val rest = t?.let { it.baseline.effortRestingHR ?: it.effortRest } ?: 60.0; val zones = t?.zones ?: p.zones(rest, p.highestSeen)
        return WorkoutMeter(zones, rest, p.burnModel(rest, zones.maxHR))
    }

    fun trends(t: Today): TrendSource = object : TrendSource {
        override val now = Moment.now(); override val baseline = t.baseline; override val zones = t.zones
        override suspend fun series(m: TrendMetric, days: Int, end: Moment) = withContext(Dispatchers.Default) {
            val cal = Cal()
            if (m == TrendMetric.VO2) store.vo2Days().filter { it.day >= cal.startOfDay(end, -(days - 1)) && it.day <= end } else Trends.series(m, store, need, days, end, cal, naps) { n, last ->
                val usual = t.baseline.lnRMSSD?.mean; val rest = t.baseline.restingHR?.mean
                if (usual == null) null else listOf(n.inBed, n.outOfBed, usual, rest, last, store.stamp(n.inBed, n.outOfBed)).let { k -> nightStress[k] ?: NightStress.highPercent(store, n, rest, usual, last)?.also { nightStress[k] = it } }
            }.let { found ->
                // Last night exactly as the Sleep page's ring and rows show it.
                val at = t.night?.let { cal.startOfDay(it.outOfBed) }; val shown = when (m) { TrendMetric.SLEEP_SCORE -> t.sleepPercent?.toDouble(); TrendMetric.HOURS_NEEDED -> t.sleep?.hours; TrendMetric.CONSISTENCY -> t.sleep?.regularity; else -> null }
                if (at == null || shown == null || at < cal.startOfDay(end, -(days - 1)) || at > end) found else (found.filter { it.day != at } + TrendPoint(at, shown)).sortedBy { it.day.t }
            }
        }
        override suspend fun strainDays(count: Int, after: Moment) = withContext(Dispatchers.Default) {
            val cal = Cal()
            before(t, count, after).map { d -> if (cal.sameDay(d.day, now)) StrainDay(d.day, t.strain?.zoneMinutes, t.workouts) else d }
        }
    }

    fun stress(t: Today): StressSource = object : StressSource {
        private val person = insights.person(t.at); private val rest = t.baseline.effortRestingHR ?: t.effortRest
        private val logged = activities.manual.all.filter { it.minutes > 0 }.map { it.start..(it.start + it.minutes * 60) }
        override val now = Moment.now(); override val today = t.stress; override val nightsLeft = t.nightsLeft
        override val ready = t.baseline.lnRMSSD != null; override val dayStart = t.day.start
        /** Finished days don't change until the band sends more. */
        private fun span(from: Moment, to: Moment): StressSpan {
            fun load() = StressSpan.load(from, to, store, rest, t.baseline.lnRMSSD!!.mean, person, t.zones, logged)
            return if (to >= now) load() else stressDays.getOrPut(listOf(from, to, rest, t.baseline.lnRMSSD!!.mean, logged.size, t.zones.lowerBounds)) { load() }
        }
        override suspend fun read(back: Int) = withContext(Dispatchers.Default) {
            val cal = Cal(); val day = cal.startOfDay(now, -back)
            // Today: the last 24 hours. An earlier day: that calendar day.
            val main = if (back == 0) StressSpan.load(now - 86400.0, now, store, rest, t.baseline.lnRMSSD!!.mean, person, t.zones, logged) else span(day, cal.startOfDay(day, 1))
            main to StressSpan.days(7, cal.startOfDay(day, -1), now, cal, ::span)
        }
        override suspend fun high() = withContext(Dispatchers.Default) {
            val cal = Cal(); val today = cal.startOfDay(now); val points = StressSpan.load(dayStart ?: today, now, store, rest, t.baseline.lnRMSSD!!.mean, person, t.zones, logged).points
            // The same weekday in the four weeks before, each from when you fell asleep, up to this time of day.
            val past = listOf(7, 14, 21, 28).map { back ->
                val day = cal.startOfDay(now, -back); val next = cal.startOfDay(day, 1)
                span(t.nights.firstOrNull { it.outOfBed >= day && it.outOfBed < next }?.fellAsleep ?: day, next).points.filter { it.time < day + now.since(today) }
            }
            HighStress(points, StressDay(points).highMinutes, StressMonitor.typicalHigh(past))
        }
        override suspend fun days(count: Int) = withContext(Dispatchers.Default) { StressSpan.days(count, now, now, Cal(), ::span) }
    }

    /** Wateen Age and what it is made of. Slow the first time: it reads half a year of heart rate, then keeps each finished day. */
    suspend fun healthspan(profile: Profile, now: Moment): Healthspan = withContext(Dispatchers.Default) {
        val cal = Cal(); val today = cal.startOfDay(now); val from = cal.startOfDay(now, -Healthspan.DAYS)
        val person = insights.person(now)
        val all = store.nights(); val nights = all.filter { it.outOfBed >= from }
        val rest = nights.mapNotNull { n -> n.effortRestHR?.let { cal.startOfDay(n.outOfBed) to it } }.reversed().toMap()
        val usual = rest.values.sorted().let { it.getOrNull(it.size / 2) } ?: 60.0
        val kept = store.spans().associateBy { it.day }
        val fresh = mutableListOf<ZoneSpan>()
        val spans = (0..Healthspan.DAYS).mapNotNull { i ->
            val day = cal.startOfDay(from, i)
            if (day > today) return@mapNotNull null
            val next = cal.startOfDay(day, 1); val stamp = store.stamp(day, next - 1.0)
            kept[day]?.takeIf { day < today && it.stamp == stamp } ?: ZoneSpan.of(day, store.records(day, next), person.zones(rest[day] ?: usual, person.highestSeen), stamp)?.also { if (day < today) fresh += it }
        }
        if (fresh.isNotEmpty()) store.keepSpans(fresh, from)
        val manual = activities.manual.all
        val strength = if (manual.isEmpty()) null else manual.filter { Healthspan.isStrength(it.name) }.groupBy { cal.startOfDay(it.start) }.mapValues { (_, all) -> all.sumOf { it.minutes } }
        val p = HealthspanProfile(person.age, if (person.female) Sex.FEMALE else Sex.MALE, profile.heightCm, profile.weightKg, choices.leanMass.takeIf { it > 0 })
        Healthspan.of(Healthspan.days(nights, store.days(), spans, strength, from, cal, store.whoop(), store.apple()?.days.orEmpty(), { naps.recent(it, all) }), p, now, activities.vo2Tests.all, cal).also { h -> h.vo2?.let { store.keepVo2(TrendPoint(today, kotlin.math.round(it.value * 10) / 10)) } }
    }
}
