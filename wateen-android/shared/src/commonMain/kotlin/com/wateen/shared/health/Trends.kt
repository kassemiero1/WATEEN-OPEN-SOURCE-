package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// Port of TrendData.swift: one value a day for the Trends pages.

@kotlinx.serialization.Serializable
data class TrendPoint(val day: Moment, val value: Double, val imported: Boolean = false)

enum class TrendMetric(val title: String, val higherIsBetter: Boolean = true) {
    RECOVERY("Recovery"), HRV("HRV"), RESTING_HR("Resting HR", false), SLEEP_HOURS("Hours asleep"), SLEEP_SCORE("Sleep performance"),
    EFFICIENCY("Sleep efficiency"), STRAIN("Strain"), STEPS("Steps"), CALORIES("Calories burned"), BREATHING("Breathing rate", false),
    SKIN_TEMP("Skin temperature"), SLEEP_DEBT("Sleep debt", false), VO2("VO₂ max"),
    HOURS_NEEDED("Hours vs. needed"), CONSISTENCY("Sleep consistency"), TIME_IN_BED("Time in bed"), RESTORATIVE("Restorative sleep"), SLEEP_STRESS("Sleep stress", false);

    /** Reads a night's own need or its raw records, so its page shows that it is loading. */
    val slow get() = this == SLEEP_SCORE || this == HOURS_NEEDED || this == SLEEP_STRESS
}

/** How much of a night was spent in high stress, worked out as on the Sleep page. */
object NightStress {
    /** [wide]: read an hour either side, as the Sleep page does for last night. Slow. */
    fun highPercent(store: DayStore, n: SleepNight, restingHR: Double?, lnRMSSD: Double, wide: Boolean): Double? {
        val edge = if (wide) 3600.0 else 0.0
        val e = Epoch.build(store.records(n.inBed - edge, n.outOfBed + edge))
        return StressShares.of(StressMonitor.day(e, restingHR ?: n.restingHR ?: 60.0, lnRMSSD).points, n.inBed, n.outOfBed)?.highPercent
    }
}

object Trends {
    /**
     * Daily points, oldest first, from [days] days ago to the day of [now]. [naps]: score each night against
     * its own need, as the Sleep page does. [stress]: a night's share in high stress, and whether it is the last.
     */
    fun series(metric: TrendMetric, store: DayStore, need: Double, days: Int, now: Moment, cal: Cal, naps: NapFinder? = null, stress: ((SleepNight, Boolean) -> Double?)? = null): List<TrendPoint> {
        val from = cal.startOfDay(now, -(days - 1))
        val out = HashMap<Double, TrendPoint>()
        fun put(day: Moment, v: Double?, imported: Boolean = false) { if (v != null && day >= from) out[day.t] = TrendPoint(day, v, imported) }
        // WHOOP's numbers first, so the band's own overwrite them.
        store.whoop()?.days?.forEach { d ->
            put(d.morning(cal), when (metric) {
                TrendMetric.RECOVERY -> d.recovery
                TrendMetric.HRV -> d.hrv
                TrendMetric.RESTING_HR -> d.restingHR
                TrendMetric.SLEEP_HOURS -> d.asleepMin?.let { it / 60 }
                TrendMetric.SLEEP_SCORE -> d.sleepPerformance
                TrendMetric.EFFICIENCY -> d.efficiency
                TrendMetric.STRAIN -> d.strain
                TrendMetric.CALORIES -> d.kcal
                TrendMetric.BREATHING -> d.respiratoryRate
                // As a measured night: last night's shortfall counts half.
                TrendMetric.SLEEP_DEBT -> d.asleepMin?.let { maxOf(0.0, need - it / 60) * 0.5 }
                TrendMetric.HOURS_NEEDED -> d.sleepNeedMin?.takeIf { it > 0 }?.let { n -> d.asleepMin?.let { minOf(100.0, it / n * 100) } }
                TrendMetric.CONSISTENCY -> d.sleepConsistency
                TrendMetric.TIME_IN_BED -> d.inBedMin?.let { it / 60 }
                TrendMetric.RESTORATIVE -> d.deepMin?.let { deep -> d.remMin?.let { (deep + it) / 60 } }
                else -> null
            }, true)
        }
        val all = store.shownNights(cal)
        val measured = all.filter { !it.isImported && !it.lowQuality }
        val tempMean = Stats.mean(measured.mapNotNull { it.skinTemp })
        val whole = store.nights(); val strain = store.strainOf(cal)
        fun score(n: SleepNight) = SleepScore(n, whole.filter { it.outOfBed <= n.inBed }.takeLast(8), if (naps == null || n.isImported) need else NightNeed.of(n, whole, need, strain, naps, cal).total, naps?.recent(n, whole).orEmpty(), cal)
        fun of(n: SleepNight): Double? = when (metric) {
            TrendMetric.HRV -> n.rmssd
            TrendMetric.RESTING_HR -> n.restingHR
            TrendMetric.SLEEP_HOURS -> n.asleepMinutes / 60
            TrendMetric.EFFICIENCY -> n.efficiency * 100
            TrendMetric.SLEEP_SCORE -> score(n).score?.toDouble()
            TrendMetric.BREATHING -> n.respiratoryRate
            TrendMetric.SKIN_TEMP -> if (tempMean == null) null else n.skinTemp?.let { it - tempMean }
            // One night at a time, as on Home.
            TrendMetric.SLEEP_DEBT -> SleepDebt.hours(listOf(n), need, cal = cal)
            TrendMetric.HOURS_NEEDED -> score(n).hours
            TrendMetric.CONSISTENCY -> score(n).regularity
            TrendMetric.TIME_IN_BED -> n.outOfBed.since(n.inBed) / 3600
            TrendMetric.RESTORATIVE -> ((n.minutes[SleepStage.DEEP] ?: 0.0) + (n.minutes[SleepStage.REM] ?: 0.0)) / 60
            TrendMetric.SLEEP_STRESS -> if (n.isImported) null else stress?.invoke(n, n == measured.lastOrNull())
            else -> null
        }
        // Nights from Apple Health or Health Connect fill what's left.
        for (n in all) if (n.isImported && cal.startOfDay(n.outOfBed).t !in out) put(cal.startOfDay(n.outOfBed), of(n), true)
        for (n in measured) if (n.outOfBed >= from) put(cal.startOfDay(n.outOfBed), of(n))
        for (d in store.days()) put(cal.startOfDay(d.day), when (metric) {
            TrendMetric.RECOVERY -> d.recovery?.toDouble()
            TrendMetric.STRAIN -> d.strain
            TrendMetric.STEPS -> d.steps?.toDouble()
            TrendMetric.CALORIES -> d.kcal
            else -> null
        })
        return out.values.sortedBy { it.day.t }
    }
}

/** Bests, lows and counts over a period (Trends > Highlights, Profile). */
class Highlights(series: (TrendMetric) -> List<TrendPoint>) {
    private val recovery = series(TrendMetric.RECOVERY)
    private val sleep = series(TrendMetric.SLEEP_HOURS)
    private val strain = series(TrendMetric.STRAIN)
    private val hrv = series(TrendMetric.HRV)
    private val resting = series(TrendMetric.RESTING_HR)
    val bestRecovery = recovery.maxByOrNull { it.value }
    val lowestRecovery = recovery.minByOrNull { it.value }
    val longestSleep = sleep.maxByOrNull { it.value }
    val maxStrain = strain.maxByOrNull { it.value }
    val highestHRV = hrv.maxByOrNull { it.value }
    val lowestHRV = hrv.minByOrNull { it.value }
    val lowestResting = resting.minByOrNull { it.value }
    val highestResting = resting.maxByOrNull { it.value }
    val sevenHourNights = sleep.count { it.value >= 7 }
    val highRecoveryDays = recovery.count { it.value >= 67 }
    val hardDays = strain.count { it.value >= 14 }
    val isEmpty get() = bestRecovery == null && longestSleep == null && maxStrain == null && highestHRV == null
}
