package com.wateen.app.home

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.wateen.app.design.Icon
import com.wateen.app.design.Palette
import com.wateen.app.design.Words
import com.wateen.app.design.bothDates
import com.wateen.app.design.dayMonth
import com.wateen.app.design.dayNumber
import com.wateen.app.design.dayTitle
import com.wateen.app.design.duration
import com.wateen.app.design.water
import com.wateen.app.design.shortTime
import com.wateen.app.design.timeText
import com.wateen.app.design.weekday
import com.wateen.shared.health.Compared
import com.wateen.shared.health.DashboardValues
import com.wateen.shared.health.DetectedWorkout
import com.wateen.shared.health.Nap
import com.wateen.shared.health.PastDay
import com.wateen.shared.health.Person
import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.StrainPlanner
import com.wateen.shared.health.Today
import com.wateen.shared.intake.CaffeineModel
import com.wateen.shared.intake.SleepPlan
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import java.util.Locale
import kotlinx.coroutines.delay

/** The time, moving on once a minute while Home is open. */
@Composable
fun everyMinute(): Moment {
    var now by remember { mutableStateOf(Moment.now()) }
    LaunchedEffect(Unit) { while (true) { delay(60_000 - System.currentTimeMillis() % 60_000); now = Moment.now() } }
    return now
}

/** SleepPlanner on the iPhone, with its starting settings (wake 7:00, 8 hours) until Android has those settings. */
fun tonight(now: Moment): Tonight = SleepPlan.of(now, 7 * 60, 8.0, CaffeineModel(), emptyList(), 50.0).let { Tonight(shortTime(it.bedtime), shortTime(it.wake)) }

/** This week, Sunday to Saturday; [answered]: the days with Journal answers. */
fun week(now: Moment, arabic: Boolean, cal: Cal = Cal(), answered: List<Moment> = emptyList()): List<JournalDay> {
    val today = cal.startOfDay(now)
    val sunday = cal.addingDays(today, 1 - cal.weekday(today))
    return (0..6).map { cal.addingDays(sunday, it) }.map { JournalDay(weekday(it, arabic, true), weekday(it, arabic, false), answered.any { d -> cal.sameDay(d, it) }, it == today) }
}

/** Minutes as WHOOP writes them: 7:30. */
private fun clock(minutes: Double): String = maxOf(0, minutes.roundedInt()).let { "${it / 60}:${"%02d".format(Locale.ROOT, it % 60)}" }

/** Your own activities and names, for Home's rows. [strength]: minutes in the last 7 days. */
class Mine(val look: (DetectedWorkout) -> Look, val added: List<Added> = emptyList(), val strength: Double = 0.0, val vo2: Double? = null) {
    class Look(val icon: Icon, val title: String, val confirmed: Boolean = false)
    class Added(val icon: Icon, val title: String, val start: Moment, val end: Moment, val strain: Double?, val open: String)
    companion object { fun none(words: Words) = Mine({ w -> kind(w).let { (i, n) -> Look(i, words.tr(n)) } }) }
}

/** Only what the steps make plain (WorkoutTypeGuess.swift); anything else is "Activity". */
internal fun kind(w: DetectedWorkout): Pair<Icon, String> {
    val pace = w.stepsPerMinute ?: 0.0
    return when {
        pace >= 140 -> Icon.RUN to if (w.minutes < 15 && w.maxHR - w.avgHR > 30) "Sprints" else "Run"
        pace >= 80 -> if (w.minutes >= 75) Icon.HIKE to "Hiking" else Icon.WALK to "Walk"
        else -> Icon.PERSON to "Activity"
    }
}

/** The night first, then naps and workouts as they came. */
private fun rows(night: SleepNight?, nap: Nap?, workouts: List<DetectedWorkout>, words: Words, tagged: Boolean, mine: Mine): List<ActivityRow> {
    fun time(m: Moment) = timeText(m, words.arabic)
    val rest = listOfNotNull(nap?.let { it.start to ActivityRow(Icon.ARMCHAIR, clock(it.minutes), words.tr("Nap"), time(it.start), time(it.end), open = if (tagged) "sleep" else null) }) +
        workouts.map { w -> val l = mine.look(w); w.start to ActivityRow(l.icon, one(w.strain), l.title, time(w.start), time(w.end), Palette.activity, if (tagged && !l.confirmed) words.tr("Auto-detected") else null, "activity/${w.start.t}", w.minutes) } +
        mine.added.map { m -> m.start to ActivityRow(m.icon, m.strain?.let(::one) ?: "—", m.title, time(m.start), time(m.end), Palette.activity, null, m.open, m.end.since(m.start) / 60) }
    return listOfNotNull(night?.let { ActivityRow(Icon.MOON, clock(it.asleepMinutes), words.tr("Sleep"), time(it.inBed), time(it.outOfBed), open = "sleep") }) + rest.sortedBy { it.first.t }.map { it.second }
}

/** What was logged today. */
data class Eaten(val waterML: Double = 0.0, val caffeineMG: Double = 0.0, val protein: Double = 0.0)

/** What the round profile picture shows: the name's first letter. */
private fun initial(name: String) = name.ifEmpty { "و" }.let { it.substring(0, it.offsetByCodePoints(0, 1)) }

/** Home on an earlier day; [p] is null while it loads. */
fun pastState(p: PastDay?, day: Moment, now: Moment, words: Words, cal: Cal = Cal(), name: String = "", mine: Mine = Mine.none(words), answered: List<Moment> = emptyList()): HomeState =
    HomeState(initial(name), null, 0, null, false, p?.sleepPercent, p?.recovery, p?.strain, p?.recovery?.let(StrainPlanner::target), null, null,
        // WHOOP's own activities on days the band didn't record.
        p?.let { rows(it.night, it.nap, it.workouts, words, false, mine) + if (it.measured) emptyList() else it.whoopWorkouts.map { w -> ActivityRow(Icon.MIXED, w.strain?.let(::one) ?: "—", w.name, timeText(w.start, words.arabic), timeText(w.end ?: w.start, words.arabic), Palette.activity, words.tr("From Whoop")) } }.orEmpty(), week = week(day, words.arabic, cal, answered),
        dayTitle = dayTitle(day, words.arabic), past = PastView(p?.measured, bothDates(day, words.arabic)))

/** Home from the band's data. The battery and connection come from the band itself. */
fun homeState(t: Today?, person: Person, now: Moment, words: Words, cal: Cal = Cal(), name: String = "", mine: Mine = Mine.none(words), tonight: Tonight = tonight(now), rows: List<DashMetric> = DashMetric.START, bpm: Int? = null, eaten: Eaten = Eaten(), answered: List<Moment> = emptyList()): HomeState {
    fun time(m: Moment) = timeText(m, words.arabic)
    val empty = HomeState(initial(name), null, 0, null, false, null, null, null, null, null, null, emptyList(), tonight, week(now, words.arabic, cal, answered))
    if (t == null) return empty.copy(dashboard = rows.map { DashItem(it) }, nightsLeft = 3)

    val stress = t.stress?.latest

    val d = DashboardValues(t, person, now, cal)
    fun item(m: DashMetric, c: Compared, text: (Double) -> String) =
        DashItem(m, c.value?.let(text), c.usual?.let(text), if (c.direction > 0) Trend.UP else if (c.direction < 0) Trend.DOWN else Trend.FLAT, c.good)
    fun whole(v: Double) = "${v.roundedInt()}"
    fun grouped(v: Double) = "%,d".format(Locale.ROOT, v.roundedInt())
    fun share(v: Double) = "${v.roundedInt()}%"
    val board = rows.map { m -> when (m) {
        DashMetric.HRV -> item(m, d.hrv, ::whole)
        DashMetric.RESTING_HR -> item(m, d.restingHR, ::whole)
        DashMetric.STEPS -> item(m, d.steps, ::grouped)
        DashMetric.ZONES_LOW -> item(m, d.zonesLow, ::clock)
        DashMetric.ZONES_HIGH -> item(m, d.zonesHigh, ::clock)
        DashMetric.STRENGTH -> clock(mine.strength).let { DashItem(m, it, it) }
        DashMetric.VO2 -> DashItem(m, mine.vo2?.let(::whole))
        DashMetric.STRESS_CHART, DashMetric.WEEK_CHART -> DashItem(m)
        DashMetric.AVG_HR -> DashItem(m, bpm?.toString())
        DashMetric.DAY_STRAIN -> item(m, d.dayStrain, ::one)
        DashMetric.ASLEEP -> item(m, d.asleep, ::clock)
        DashMetric.ZONES_ALL -> item(m, d.zonesAll, ::clock)
        DashMetric.RECOVERY -> item(m, d.recovery, ::share)
        DashMetric.BREATHING -> item(m, d.breathing, ::one)
        DashMetric.RESTORATIVE -> item(m, d.restorativeShare, ::share)
        DashMetric.RESTORATIVE_HOURS -> item(m, d.restorativeMinutes, ::clock)
        DashMetric.CONSISTENCY -> item(m, d.consistency, ::share)
        DashMetric.PERFORMANCE -> item(m, d.performance, ::share)
        DashMetric.EFFICIENCY -> item(m, d.efficiency, ::share)
        DashMetric.NEEDED -> item(m, d.needed) { duration(it * 60, words.arabic) }
        DashMetric.IN_BED -> item(m, d.inBed, ::clock)
        DashMetric.WEIGHT -> DashItem(m, words.tr("%@ kg", one(person.weightKg)))
        DashMetric.WATER -> DashItem(m, water(eaten.waterML, words))
        DashMetric.CAFFEINE -> DashItem(m, words.tr("%lld mg", eaten.caffeineMG.roundedInt()))
        DashMetric.PROTEIN -> DashItem(m, words.tr("%lld g", eaten.protein.roundedInt()))
        DashMetric.SKIN_TEMP -> item(m, d.skinTemp) { one(it) + "°" }
        DashMetric.CALORIES -> item(m, d.calories, ::grouped)
        DashMetric.SLEEP_DEBT -> item(m, d.sleepDebt, ::clock)
    } }
    val today = cal.startOfDay(now)
    val days = (6 downTo 0).map { back ->
        val day = cal.startOfDay(today, -back)
        val saved = t.summary(day, cal)
        // Today's strain is still growing, so only its recovery is drawn.
        WeekDay(weekday(day, words.arabic, true), dayNumber(day), if (back == 0) null else saved?.strain, if (back == 0) t.recovery?.score else saved?.recovery, back == 0)
    }
    return empty.copy(
        sleep = t.sleepPercent, recovery = t.recovery?.score, strain = t.strain?.strain, target = t.recovery?.let { StrainPlanner.target(it.score) },
        stress = stress?.value, stressTime = stress?.let { time(it.readAt(now)) }, activities = rows(t.night, t.nap, t.workouts, words, true, mine),
        dashboard = board, nightsLeft = t.nightsLeft, health = t.health, stressChart = StressChart(t.stress?.points.orEmpty(), now), days = days,
        nightHours = t.nights.takeLast(7).map { it.asleepMinutes / 60 },
        overMidnight = !cal.sameDay(t.day.label, now),
        dayTitle = if (cal.sameDay(t.day.label, now)) null else words.tr("%@ to Today", dayMonth(t.day.label, words.arabic)))
}
