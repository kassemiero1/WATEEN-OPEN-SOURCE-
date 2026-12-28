package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.floor

// What the Sleep, Recovery and Strain pages read from the band's records (SleepPage.swift, RecoveryView.swift, StrainPage.swift).

data class HeartPoint(val time: Moment, val bpm: Double)

/** Minutes asleep in each stress level. */
data class StressShares(val high: Double, val medium: Double, val low: Double) {
    val total get() = high + medium + low
    val highPercent get() = high / maxOf(1.0, total) * 100

    companion object {
        fun of(points: List<StressPoint>, from: Moment, to: Moment): StressShares? {
            val v = points.filter { it.time >= from && it.time < to }.mapNotNull { it.value }
            val step = StressMonitor.STEP / 60
            return StressShares(v.count { it >= 2 } * step, v.count { it >= 1 && it < 2 } * step, v.count { it < 1 } * step).takeIf { it.total > 0 }
        }
    }
}

data class SleepWeekDay(val day: Moment, val night: SleepNight? = null, val score: Int? = null, val hoursPercent: Double? = null, val need: Double? = null,
                        val consistency: Double? = null, val debt: Double? = null, val stress: StressShares? = null)

data class SleepDetail(val heart: List<HeartPoint> = emptyList(), val stress: List<StressPoint> = emptyList(), val week: List<SleepWeekDay> = emptyList()) {
    companion object {
        /** [night]'s heart rate and stress, and the week that ends on the day of [now]. Slow: it reads up to 7 nights of records. */
        fun load(store: DayStore, naps: NapFinder, night: SleepNight?, baseNeed: Double, need: Double, restingHR: Double?, lnRMSSD: Double?, now: Moment, cal: Cal): SleepDetail {
            val today = cal.startOfDay(now)
            val all = store.nights().filter { it.outOfBed > cal.startOfDay(now, -31) && it.outOfBed < cal.startOfDay(now, 1) }.sortedBy { it.outOfBed.t }
            fun epochs(from: Moment, to: Moment) = Epoch.build(store.records(from, to))
            fun stressOf(e: List<Epoch>, n: SleepNight) = lnRMSSD?.let { StressMonitor.day(e, restingHR ?: n.restingHR ?: 60.0, it).points }.orEmpty()

            var heart = emptyList<HeartPoint>()
            var stress = emptyList<StressPoint>()
            // Heart rate in 2-minute steps, from an hour either side.
            if (night != null && !night.isImported) {
                val e = epochs(night.inBed - 3600.0, night.outOfBed + 3600.0)
                heart = e.filter { it.bpm != null }.groupBy { floor(it.start.t / 120) * 120 }.toList().sortedBy { it.first }
                    .map { (t, g) -> HeartPoint(Moment(t), Stats.mean(g.mapNotNull { it.bpm })!!) }
                stress = stressOf(e, night)
            }
            val strain = store.strainOf(cal)
            val week = (6 downTo 0).map { back ->
                val day = cal.startOfDay(today, -back)
                val n = all.lastOrNull { cal.sameDay(it.outOfBed, day) } ?: return@map SleepWeekDay(day)
                val own = if (back == 0) need else NightNeed.of(n, all, baseNeed, strain, naps, cal).total
                val s = SleepScore(n, all.filter { it.outOfBed < n.outOfBed }.takeLast(8), own, naps.recent(n, all), cal)
                val points = when {
                    n.isImported || lnRMSSD == null -> emptyList()
                    back == 0 && stress.isNotEmpty() -> stress
                    else -> stressOf(epochs(n.inBed, n.outOfBed), n)
                }
                SleepWeekDay(day, n, s.score, s.hours, own, s.regularity, SleepDebt.hours(listOf(n), baseNeed, cal = cal), StressShares.of(points, n.inBed, n.outOfBed))
            }
            return SleepDetail(heart, stress, week)
        }
    }
}

/** One day's zones and workouts. No zones: the band wasn't worn. */
data class StrainDay(val day: Moment, val zones: List<Double>? = null, val workouts: List<DetectedWorkout> = emptyList()) {
    companion object {
        /** The [count] calendar days before the day of [now], oldest first. Slow. */
        fun before(now: Moment, count: Int, store: DayStore, restingHR: Double, person: Person, zones: HeartZones, cal: Cal): List<StrainDay> = (count downTo 1).map { back ->
            val d = cal.startOfDay(now, -back)
            val e = Epoch.build(store.records(d, cal.startOfDay(d, 1)))
            if (e.none { it.bpm != null }) StrainDay(d)
            else StrainDay(d, StrainScore.of(e, restingHR, person.age, person.female, zones).zoneMinutes, WorkoutDetector.detect(e, restingHR, person.age, person.female, zones = zones))
        }
    }
}

/** The last 7 days and the averages of the 30 before, for one page. */
data class Week(val days: List<Moment>, val values: Map<TrendMetric, List<Double?>>, val usual: Map<TrendMetric, Double?>) {
    fun of(m: TrendMetric): List<Double?> = values[m] ?: List(7) { null }

    companion object {
        fun load(metrics: List<TrendMetric>, store: DayStore, need: Double, now: Moment, cal: Cal, naps: NapFinder? = null): Week {
            val today = cal.startOfDay(now)
            val days = (6 downTo 0).map { cal.startOfDay(today, -it) }
            val series = metrics.associateWith { Trends.series(it, store, need, 31, now, cal, naps) }
            return Week(days, series.mapValues { (_, p) -> days.map { d -> p.firstOrNull { it.day == d && it.day <= today }?.value } },
                series.mapValues { (_, p) -> Stats.mean(p.filter { it.day < today }.map { it.value }) })
        }
    }
}
