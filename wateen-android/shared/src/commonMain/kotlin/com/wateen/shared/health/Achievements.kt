package com.wateen.shared.health

import com.wateen.shared.age.HealthspanInput
import com.wateen.shared.age.WateenAgeResult
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// Port of Achievements.swift: levels, the day streak and achievements, from your own data on the phone.

data class Badge(
    val id: String,
    /** English, shown in the app's language (activities: the activity's name). */
    val title: String, val detail: String, val category: Category, val outline: Outline, val kind: Kind = Kind.MILESTONES,
    /** Fills %@ in [detail]: the activity's name. */
    val detailArg: String? = null, val symbol: String? = null,
    /** Each time it happened, oldest first; empty where Wateen keeps no dates. */
    val dates: List<Moment> = emptyList(), val count: Int = 0,
    /** Healthspan: years this takes off (negative) or adds to your Wateen Age. */
    val years: Double? = null,
) {
    enum class Category(val title: String) { SLEEP("Sleep"), RECOVERY("Recovery"), STRAIN("Strain"), HEALTHSPAN("Healthspan"), OTHER("Other"), ACTIVITIES("Activities") }
    /** Counted through 5, 10, 25…; counted each time; or on while it takes years off. */
    enum class Kind { MILESTONES, TIMES, STATE }
    enum class Outline { HEXAGON, SHIELD, DIAMOND, PEBBLE, SEAL, CLOVER }

    val stepsReached get() = STEPS.filter { it <= count }
    /** The milestone reached, 0 before the first; otherwise the count. */
    val reached get() = if (kind == Kind.MILESTONES) stepsReached.lastOrNull() ?: 0 else count
    val next get() = STEPS.firstOrNull { it > count } ?: ((count / 1000 + 1) * 1000)
    val earned get() = if (kind == Kind.STATE) (years ?: 0.0) < 0 else reached > 0
    /** Coloured once there is any progress. */
    val active get() = if (kind == Kind.STATE) earned else count > 0
    /** What it adds to the Total. */
    val times get() = when (kind) { Kind.MILESTONES -> stepsReached.size; Kind.TIMES -> count; Kind.STATE -> if (earned) 1 else 0 }
    /** How far it has been earned, to know what is new. */
    val rank get() = if (kind == Kind.STATE) (if (earned) 1 else 0) else reached
    fun date(n: Int) = dates.getOrNull(n - 1)

    companion object { val STEPS = listOf(5, 10, 25, 50, 100, 250, 500, 1000) }
}

/** WHOOP's 30 levels, by nights slept with the band. */
data class BandLevel(val number: Int) {
    val tierIndex get() = if (number <= 5) number - 1 else 5 + (number - 6) / 5
    val tier get() = TIERS[tierIndex]
    val needed get() = THRESHOLDS[number - 1]
    val nextNeeded get() = THRESHOLDS.getOrNull(number)

    companion object {
        val TIERS = listOf("Carbon", "Iron", "Steel", "Gunmetal", "Titanium", "Bronze", "Silver", "Gold", "Platinum", "Diamond")
        val THRESHOLDS = listOf(0, 4, 7, 14, 21, 30, 40, 50, 65, 80, 100, 125, 150, 200, 250, 300, 400, 500, 650, 800, 1000, 1200, 1400, 1600, 1800, 2000, 2250, 2500, 2750, 3000)
        fun at(nights: Int) = BandLevel(THRESHOLDS.indexOfLast { it <= nights } + 1)
    }
}

object StreakMilestones {
    private val all = listOf(5, 10, 25, 50, 100, 200, 365)
    fun next(n: Int) = all.firstOrNull { it > n } ?: (n + 100)
    fun previous(n: Int) = all.lastOrNull { it <= n } ?: 0
    /** The one to celebrate now, if it was reached and not shown yet. */
    fun due(streak: Int, shown: Int) = previous(streak).takeIf { it > shown }
}

/** An activity you logged or named. */
class LoggedType(val id: String, val name: String, val symbol: String, val start: Moment)

class Achievements(val badges: List<Badge>, val nights: Int, val streak: Int, val best: Int, val worn: Set<Moment>, val firstNight: Moment?) {
    val level get() = BandLevel.at(nights)
    val total get() = badges.sumOf { it.times }
    val unique get() = badges.count { it.earned }

    /** Earned since [seen], newest first, at most three; and what to remember as seen because it isn't shown. Null before the first look: nothing is replayed. */
    fun news(seen: Map<String, Int>?): Pair<List<Badge>, Map<String, Int>> {
        if (seen == null) return emptyList<Badge>() to badges.associate { it.id to it.rank }
        val new = badges.filter { it.rank > (seen[it.id] ?: 0) }.sortedByDescending { it.date(it.reached)?.t ?: Double.NEGATIVE_INFINITY }
        return new.take(3) to mark(seen, new.drop(3))
    }

    companion object {
        val NONE = Achievements(emptyList(), 0, 0, 0, emptySet(), null)
        fun mark(seen: Map<String, Int>, shown: List<Badge>) = seen + shown.map { it.id to maxOf(seen[it.id] ?: 0, it.rank) }

        fun of(
            allNights: List<SleepNight>, allDays: List<DaySummary>, need: Double, activities: List<LoggedType>, journal: List<Moment>, breaths: Int, age: WateenAgeResult?, now: Moment, cal: Cal,
        ): Achievements {
            val nights = allNights.filter { !it.isImported && !it.lowQuality }
            val days = allDays.filter { it.source == null }.sortedBy { it.day.t }
            fun day(m: Moment) = cal.startOfDay(m)
            fun follows(a: Moment, b: Moment) = cal.daysBetween(a, b) == 1

            val worn = (nights.map { day(it.outOfBed) } + days.filter { it.strain != null }.map { day(it.day) }).toSet()
            val streak = Streak.of(worn, now, cal)
            var best = 0; var run = 0; var last: Moment? = null
            for (d in worn.sortedBy { it.t }) { run = if (last?.let { follows(it, d) } == true) run + 1 else 1; best = maxOf(best, run); last = d }

            val scored = nights.mapIndexed { i, n -> day(n.outOfBed) to SleepScore(n, nights.subList(0, i).takeLast(8), need, cal = cal) }.sortedBy { it.first.t }

            // Human Metronome: 7 nights in a row of 90%+ consistency averaging 70%+ performance.
            val metronome = mutableListOf<Moment>(); val steady = mutableListOf<Pair<Moment, SleepScore>>()
            for (s in scored) {
                steady.lastOrNull()?.first?.let { if (it != s.first && !follows(it, s.first)) steady.clear() }
                if (steady.lastOrNull()?.first == s.first) continue
                if ((s.second.regularity ?: 0.0) < 90) { steady.clear(); continue }
                steady += s
                if (steady.size == 7) { if (steady.sumOf { it.second.score ?: 0 } / 7.0 >= 70) { metronome += s.first; steady.clear() } else steady.removeAt(0) }
            }
            // Green Week: 7 green days in a row.
            val greenWeeks = mutableListOf<Moment>(); var green = 0; var before: Moment? = null
            for (d in days) {
                val k = day(d.day)
                if (before?.let { follows(it, k) } == false) green = 0
                before = k
                if ((d.recovery ?: 0) >= 67) { if (++green == 7) { greenWeeks += k; green = 0 } } else green = 0
            }
            val bestScore = scored.groupBy({ it.first }, { it.second.score ?: 0 }).mapValues { it.value.max() }
            fun daysOf(ok: (DaySummary) -> Boolean) = days.filter(ok).map { day(it.day) }
            fun nightsOf(share: Int) = scored.filter { (it.second.score ?: 0) >= share }.map { it.first }
            val byType = activities.filter { it.id != "nap" }.groupBy { it.id }

            fun b(id: String, title: String, detail: String, c: Badge.Category, o: Badge.Outline, dates: List<Moment>, kind: Badge.Kind = Badge.Kind.MILESTONES) =
                Badge(id, title, detail, c, o, kind, dates = dates.sortedBy { it.t }, count = dates.size)
            fun h(id: String, title: String, thing: String, years: Double?) = Badge(id, title, "Earn this achievement when $thing", Badge.Category.HEALTHSPAN, Badge.Outline.PEBBLE, Badge.Kind.STATE, years = years)
            fun years(i: HealthspanInput) = age?.contributions?.firstOrNull { it.input == i }?.years
            val sleep = Badge.Category.SLEEP; val recovery = Badge.Category.RECOVERY; val strain = Badge.Category.STRAIN; val other = Badge.Category.OTHER
            val hexagon = Badge.Outline.HEXAGON; val shield = Badge.Outline.SHIELD; val diamond = Badge.Outline.DIAMOND; val each = Badge.Kind.TIMES
            val list = listOf(
                b("sleep-specialist", "Sleep Specialist", "Total nights of 85%+ Sleep Performance", sleep, hexagon, nightsOf(85)),
                b("sandman", "Sandman", "Total days with 100% Sleep Performance", sleep, hexagon, nightsOf(100)),
                b("human-metronome", "Human Metronome", "7-day streak of 90%+ Sleep Consistency and 70%+ Avg Sleep Performance", sleep, hexagon, metronome, each),
                b("green-monster", "Green Monster", "Total green Recoveries", recovery, shield, daysOf { (it.recovery ?: 0) >= 67 }),
                b("green-week", "Green Week", "7-day Green Recovery streak", recovery, shield, greenWeeks, each),
                b("peak-day", "Peak Day", "Logged 90%+ Recovery and 100% Sleep Performance", recovery, shield, daysOf { (it.recovery ?: 0) >= 90 && (bestScore[day(it.day)] ?: 0) >= 100 }, each),
                b("steady-stepper", "Steady Stepper", "Total days with 10,000+ steps", strain, diamond, daysOf { (it.steps ?: 0) >= 10_000 }),
                b("strain-seeker", "Strain Seeker", "Total days hitting 15+ Strain", strain, diamond, daysOf { (it.strain ?: 0.0) >= 15 }),
                b("all-out-day", "All Out Day", "Hit a Day Strain of 20+", strain, diamond, daysOf { (it.strain ?: 0.0) >= 20 }, each),
                h("healthspan", "Healthspan", "your Wateen Age is younger than your age.", age?.gap),
                h("cardio-crusher", "Cardio Crusher", "your Zone 1–3 training improves your Wateen Age.", years(HealthspanInput.ZONE_LOW)),
                h("circadian-slumber", "Circadian Slumber", "your Sleep Consistency improves your Wateen Age.", years(HealthspanInput.SLEEP_REGULARITY)),
                h("dream-chaser", "Dream Chaser", "your sleep duration improves your Wateen Age.", years(HealthspanInput.SLEEP_HOURS)),
                h("intensity-junkie", "Intensity Junkie", "your Zone 4–5 training improves your Wateen Age.", years(HealthspanInput.ZONE_HIGH)),
                h("lean-and-mean", "Lean and Mean", "your Lean Body Mass improves your Wateen Age.", years(HealthspanInput.LEAN_MASS)),
                h("stepping-it-up", "Stepping It Up", "your daily step count improves your Wateen Age.", years(HealthspanInput.STEPS)),
                h("strong-suit", "Strong Suit", "your Strength Activity Time improves your Wateen Age.", years(HealthspanInput.STRENGTH)),
                h("vo2-riser", "VO₂ Riser", "your VO₂ Max improves your Wateen Age.", years(HealthspanInput.VO2_MAX)),
                h("zen-seeker", "Zen Seeker", "your Resting Heart Rate improves your Wateen Age.", years(HealthspanInput.RESTING_HR)),
                b("jack-of-all-trades", "Jack of All Trades", "Total activity types logged", other, diamond, byType.values.map { all -> all.minBy { it.start.t }.start }),
                b("journal-keeper", "Journal Keeper", "Total days you filled in the journal", other, Badge.Outline.CLOVER, journal),
                Badge("deep-breather", "Deep Breather", "Total breathing sessions finished", other, diamond, count = breaths),
            ) + byType.entries.sortedWith(compareBy({ -it.value.size }, { it.key })).map { (id, all) ->
                b("activity-$id", all[0].name, "Total %@ activities logged", Badge.Category.ACTIVITIES, Badge.Outline.SEAL, all.map { it.start }).copy(detailArg = all[0].name, symbol = all[0].symbol)
            }
            return Achievements(list, nights.size, streak, maxOf(best, streak), worn, nights.firstOrNull()?.inBed)
        }
    }
}

/** Bests, streaks and notable numbers over a span (ProfileHighlights.swift). */
class Bests(
    val sleep: Double?, val recovery: Double?, val strain: Double?, val sleepStreak: Int, val greenStreak: Int, val strainStreak: Int,
    val lowestRHR: Double?, val highestRHR: Double?, val lowestHRV: Double?, val highestHRV: Double?, val maxHR: Double?, val longestSleep: Double?, val lowestRecovery: Double?,
) {
    val empty get() = sleep == null && recovery == null && strain == null

    companion object {
        val metrics = listOf(TrendMetric.SLEEP_SCORE, TrendMetric.RECOVERY, TrendMetric.STRAIN, TrendMetric.RESTING_HR, TrendMetric.HRV, TrendMetric.SLEEP_HOURS)
        fun of(maxHR: Double?, cal: Cal, series: (TrendMetric) -> List<TrendPoint>): Bests {
            val points = metrics.associateWith(series)
            fun top(m: TrendMetric) = points.getValue(m).maxOfOrNull { it.value }
            fun low(m: TrendMetric) = points.getValue(m).minOfOrNull { it.value }
            fun run(m: TrendMetric, least: Double) = longest(points.getValue(m).filter { it.value >= least }.map { it.day }, cal)
            return Bests(top(TrendMetric.SLEEP_SCORE), top(TrendMetric.RECOVERY), top(TrendMetric.STRAIN), run(TrendMetric.SLEEP_SCORE, 70.0), run(TrendMetric.RECOVERY, 67.0), run(TrendMetric.STRAIN, 10.0),
                low(TrendMetric.RESTING_HR), top(TrendMetric.RESTING_HR), low(TrendMetric.HRV), top(TrendMetric.HRV), maxHR, top(TrendMetric.SLEEP_HOURS), low(TrendMetric.RECOVERY))
        }
        /** The longest run of calendar days in a row. */
        fun longest(days: List<Moment>, cal: Cal): Int {
            var best = 0; var run = 0; var last: Moment? = null
            for (d in days.map { cal.startOfDay(it) }.distinct().sortedBy { it.t }) { run = if (last?.let { cal.daysBetween(it, d) } == 1) run + 1 else 1; best = maxOf(best, run); last = d }
            return best
        }
    }
}
