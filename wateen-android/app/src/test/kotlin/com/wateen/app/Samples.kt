package com.wateen.app

import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.cos
import kotlin.math.sin

/** Made-up days for the pictures. Nobody's real numbers. */
object Samples {
    val now = Moment(1_797_930_000.0)
    val cal = Cal()
    val day = cal.startOfDay(now)

    fun night(back: Int, bed: Double = 0.4, hours: Double = 7.0): SleepNight {
        val inBed = cal.startOfDay(day, -back) + bed * 3600
        val n = (hours * 120).toInt()
        val stages = (0 until n).map { i ->
            val c = i % 180
            when { i < 14 || i in n * 6 / 10..n * 6 / 10 + 9 || i in n / 3..n / 3 + 4 -> SleepStage.AWAKE; c < 60 -> SleepStage.LIGHT; c < 110 && i < n * 2 / 3 -> SleepStage.DEEP; c < 130 -> SleepStage.LIGHT; c > 150 - i / 20 -> SleepStage.REM; else -> SleepStage.LIGHT }
        }
        val asleep = stages.count { it != SleepStage.AWAKE } / 2.0
        return SleepNight(inBed, inBed + n * 30.0, stages, asleep, asleep / (n / 2.0), 7.0, 3, SleepStage.entries.associateWith { s -> stages.count { it == s } / 2.0 },
            44.0 + 6 * sin(back * 1.3), 56.0 + 2 * cos(back * 1.1), 34.6 + 0.2 * sin(back.toDouble()), coverage = 1.0, hrvCoverage = 1.0, respiratoryRate = 15.2 + 0.3 * cos(back.toDouble()))
    }
    val nights = (30 downTo 1).map { night(it, 0.3 + 0.9 * sin(it * 0.8), 7.0 + sin(it * 1.7)) } + night(0, 2.8, 4.0)

    val sleep: SleepDetail get() {
        val n = nights.last()
        val from = n.inBed - 3600.0; val to = n.outOfBed + 3600.0
        val heart = generateSequence(from) { it + 120.0 }.takeWhile { it < to }.toList().mapIndexed { i, t -> HeartPoint(t, (if (t < n.inBed || t > n.outOfBed) 78.0 else 58.0) + 6 * sin(i / 5.0) + (if (i % 37 < 2) 14 else 0)) }
        val stress = generateSequence(from) { it + StressMonitor.STEP }.takeWhile { it < to }.toList().mapIndexed { i, t -> StressPoint(t, if (i % 97 in 40..44) null else if (t < n.inBed) 1.6 else 0.6 + 0.5 * sin(i / 9.0) + (if (i % 61 == 0) 1.3 else 0.0), false) }
        val week = (6 downTo 0).map { back ->
            val m = nights[nights.size - 1 - back]
            val s = SleepScore(m, nights.filter { it.outOfBed < m.outOfBed }.takeLast(4), 7.9, cal = cal)
            SleepWeekDay(cal.startOfDay(day, -back), m, s.score, s.hours, 7.9 + 0.2 * back % 3, s.regularity, maxOf(0.0, 8 - m.asleepMinutes / 60), StressShares(4.0 + back, 40.0 + 6 * back, 300.0))
        }
        return SleepDetail(heart, stress, week)
    }
    val need = NightNeed(8.0, 0.12, 0.35, 0.0, 8.47)

    val person = Person(31)
    val zones = person.zones(56.0, null)
    val baseline = Baseline(nights.dropLast(1))
    private fun strain(back: Int) = (10 + 4 * sin(back * 1.9)).let { (it * 10).toInt() / 10.0 }
    val days = (30 downTo 0).map { DaySummary(cal.startOfDay(day, -it), strain(it), (62 + 25 * sin(it * 0.9)).toInt(), steps = (8000 + 3000 * sin(it * 1.1)).toInt(), kcal = 2300 + 300 * cos(it.toDouble())) }
    fun workout(hour: Double = 17.9, minutes: Double = 42.0, pace: Double = 105.0) = (day + hour * 3600).let { DetectedWorkout(it, it + minutes * 60, 132.0, 158.0, 9.4, pace) }
    val workouts = listOf(workout(9.2, 31.0), workout(17.9, 42.0, 160.0), workout(20.0, 55.0, 20.0))
    val history = (30 downTo 1).map { StrainDay(cal.startOfDay(day, -it), if (it == 4) null else listOf(40.0 + it, 22.0, 14.0, 6.0 + it % 5, it % 3.0), if (it % 4 == 0) listOf(workout()) else emptyList()) }

    /** The baseline sentences and saved values, as the pages read them. */
    private val store = object : DayStore {
        override fun nights() = nights
        override fun days() = days
        override fun zones() = emptyList<ZoneDay>()
        override fun records(from: Moment, to: Moment) = emptyList<com.wateen.shared.band.BandRecord>()
        override fun save(night: SleepNight, cal: Cal) = true
        override fun save(day: DaySummary, cal: Cal) = true
        override fun save(zones: ZoneDay, cal: Cal) = true
        override fun stamp(from: Moment, to: Moment) = ""
    }
    val evening = now + 40_000.0
    fun week(m: List<TrendMetric>) = Week.load(m, store, 8.0, evening, cal)
    val score = StrainScore(11.8, 95.0, listOf(48.0, 26.0, 15.0, 9.0, 2.0), zones)
    val recovery = RecoveryScore.of(nights.last(), baseline, 8.47, nights.dropLast(1).takeLast(4), cal = cal)
    val trends = object : com.wateen.app.pages.TrendSource {
        override val now = evening; override val baseline = Samples.baseline; override val zones = Samples.zones
        override suspend fun series(m: TrendMetric, days: Int, end: Moment) = Trends.series(m, store, 8.0, days, end, cal, NapFinder(store)) { n, _ -> n.asleepMinutes % 9 }
        override suspend fun strainDays(count: Int, after: Moment) = (history + StrainDay(day, score.zoneMinutes, workouts)).filter { it.day < after }.takeLast(count)
    }
    /** One activity's heart rate, by the second kept every 30. */
    val epochs = workouts[1].let { w -> generateSequence(w.start) { it + 30.0 }.takeWhile { it < w.end }.toList().mapIndexed { i, t -> Epoch(t, 118 + 24 * sin(i / 13.0) + 8 * sin(i / 2.0)) } }

    private fun levels(a: Double, b: Double, c: Double) = StressLevels(a, b, c)
    fun stressDay(from: Moment, to: Moment, phase: Double) = StressDay(generateSequence(from) { it + StressMonitor.STEP }.takeWhile { it < to }.toList().mapIndexed { i, t -> StressPoint(t, if (i % 211 in 60..70) null else (1.25 + 0.9 * sin(i / 90.0 + phase) + 0.35 * sin(i / 11.0)).coerceIn(0.0, 3.0), i % 300 in 100..140) })
    fun span(back: Int): StressSpan { val from = if (back == 0) evening - 86400.0 else cal.startOfDay(evening, -back); return StressSpan(from, if (back == 0) evening else cal.startOfDay(from, 1), stressDay(from, from + 86400.0, back * 0.7).points, listOf(nights[nights.size - 1 - minOf(back, 29)].let { it.inBed..it.outOfBed }), if (back == 0) workouts.map { it.start..it.end } else emptyList()) }
    val stress = object : com.wateen.app.pages.StressSource {
        override val now = evening; override val today = stressDay(day, evening, 0.0); override val nightsLeft = 0; override val ready = true; override val dayStart = nights.last().inBed
        override suspend fun read(back: Int) = span(back) to (1..7).map { span(back + it) }
        override suspend fun high() = stressDay(dayStart, evening, 0.0).let { com.wateen.app.pages.HighStress(it.points, it.highMinutes, 300.0) }
        override suspend fun days(count: Int) = (count - 1 downTo 0).map { span(it) }
    }
    val today by lazy { Today.of(store, NapFinder(store), person, evening, cal) }

    /** Half a year of habits, better or worse than the guidelines. */
    fun healthspan(good: Boolean, days: Int): com.wateen.shared.age.Healthspan {
        val rows = (0 until days).map { i -> val d = cal.startOfDay(day, -i); val late = if (i < 30) 0.3 else 0.0
            com.wateen.shared.age.HealthspanDay(d, (if (good) 7.3 else 6.7) + 0.5 * sin(i * 1.3) - late, d + (0.2 + (if (good) 0.4 else 0.9) * sin(i * 2.1)) * 3600, d + (7.4 + 0.6 * cos(i * 1.7)) * 3600, null, (if (good) 57.0 else 60.0) + 3 * sin(i * 0.9),
                (if (good) 9400.0 else 6600.0) + 1800 * sin(i * 1.1), if (good) 22.0 + 9 * sin(i.toDouble()) else 15.0 + 9 * sin(i.toDouble()), if (good) 7.0 else 2.0, if (i % 4 == 0) (if (good) 50.0 else 8.0) else 0.0, 171.0) }
        return com.wateen.shared.age.Healthspan.of(rows, com.wateen.shared.age.HealthspanProfile(31, com.wateen.shared.age.Sex.MALE, 176.0, 76.0), evening, emptyList(), cal)
    }
}
