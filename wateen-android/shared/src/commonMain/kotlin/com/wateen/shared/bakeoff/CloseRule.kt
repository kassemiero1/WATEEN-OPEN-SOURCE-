package com.wateen.shared.bakeoff

import com.wateen.shared.health.DaySummary
import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.SleepStage
import com.wateen.shared.imports.WhoopDay
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.abs

/** How near one of Wateen's numbers is to WHOOP's. */
enum class Closeness(val title: String) { VERY("Very close"), NEAR("Quite close"), APART("Not close"), WAITING("Not enough nights yet") }

/** One day with both numbers. */
data class CloseDay(val day: Moment, val whoop: Double, val wateen: Double)

/** One number, on every day both have it, oldest first. */
data class CloseNumber(val metric: BakeoffMetric, val days: List<CloseDay>) {
    /** How far off Wateen usually is: the average over every one of those days. null: too few days to say. */
    val miss: Double? get() = if (days.size < CloseRule.MIN_DAYS) null else days.sumOf { abs(it.wateen - it.whoop) } / days.size
    val closeness get() = CloseRule.of(metric, miss)
    val distance get() = miss?.let { CloseRule.distance(metric, it) }
}

/**
 * What the Lab calls "close" (CloseRule.swift). Fixed limits, the same for everyone. It compares
 * the numbers the app showed, not the Lab's test methods.
 */
object CloseRule {
    data class Limit(val metric: BakeoffMetric, val very: Double, val near: Double, /** On the Lab's target. */ val target: Boolean = true)

    /** In the order they are listed. */
    val limits = listOf(
        Limit(BakeoffMetric.recovery, 5.0, 10.0), Limit(BakeoffMetric.hrv, 3.0, 6.0), Limit(BakeoffMetric.restingHR, 1.0, 3.0),
        Limit(BakeoffMetric.respiratoryRate, 0.3, 0.7), Limit(BakeoffMetric.skinTemp, 0.2, 0.4),
        Limit(BakeoffMetric.sleepTime, 15.0, 30.0), Limit(BakeoffMetric.deepMin, 10.0, 20.0), Limit(BakeoffMetric.remMin, 10.0, 20.0, false),
        Limit(BakeoffMetric.lightMin, 10.0, 20.0, false), Limit(BakeoffMetric.strain, 0.7, 1.5), Limit(BakeoffMetric.calories, 75.0, 150.0),
    )
    fun limit(m: BakeoffMetric) = limits.firstOrNull { it.metric == m }

    /** Fewer days than this with both say nothing yet. */
    const val MIN_DAYS = 5

    fun of(m: BakeoffMetric, miss: Double?): Closeness {
        val l = limit(m); if (l == null || miss == null) return Closeness.WAITING
        return if (miss <= l.very) Closeness.VERY else if (miss <= l.near) Closeness.NEAR else Closeness.APART
    }

    /** Where it sits on the target: 0 the middle, 1 the "very close" ring, 2 the "quite close" ring, 3 the edge (twice that limit and beyond). */
    fun distance(m: BakeoffMetric, miss: Double): Double {
        val l = limit(m) ?: return 3.0
        return if (miss <= l.very) miss / l.very else if (miss <= l.near) 1 + (miss - l.very) / (l.near - l.very) else minOf(3.0, 1 + miss / l.near)
    }

    /** [nights] with their breathing rate as shown. A day still going ([today]) has no strain or calories to compare. */
    fun compare(whoop: List<WhoopDay>, nights: List<SleepNight>, days: List<DaySummary>, today: Moment, cal: Cal = Cal()): List<CloseNumber> {
        val theirs = HashMap<Moment, WhoopDay>()
        for (w in whoop) theirs[cal.startOfDay(w.wakeOnset ?: (w.cycleStart + 86400.0))] = w
        val found = HashMap<BakeoffMetric, HashMap<Moment, CloseDay>>()
        fun put(m: BakeoffMetric, day: Moment, a: Double?, b: Double?) { if (a != null && b != null) found.getOrPut(m) { HashMap() }[day] = CloseDay(day, a, b) }
        for (n in nights) if (n.source == null && !n.lowQuality) {
            val d = cal.startOfDay(n.outOfBed); val w = theirs[d] ?: continue
            put(BakeoffMetric.hrv, d, w.hrv, n.rmssd); put(BakeoffMetric.restingHR, d, w.restingHR, n.restingHR)
            put(BakeoffMetric.respiratoryRate, d, w.respiratoryRate, n.respiratoryRate); put(BakeoffMetric.skinTemp, d, w.skinTemp, n.skinTemp)
            put(BakeoffMetric.sleepTime, d, w.asleepMin, n.asleepMinutes); put(BakeoffMetric.deepMin, d, w.deepMin, n.minutes[SleepStage.DEEP] ?: 0.0)
            put(BakeoffMetric.remMin, d, w.remMin, n.minutes[SleepStage.REM] ?: 0.0); put(BakeoffMetric.lightMin, d, w.lightMin, n.minutes[SleepStage.LIGHT] ?: 0.0)
        }
        val now = cal.startOfDay(today)
        for (s in days) if (s.source == null) {
            val d = cal.startOfDay(s.day); val w = theirs[d] ?: continue
            put(BakeoffMetric.recovery, d, w.recovery, s.recovery?.toDouble())
            if (d < now) { put(BakeoffMetric.strain, d, w.strain, s.strain); put(BakeoffMetric.calories, d, w.kcal, s.kcal) }
        }
        return limits.map { l -> CloseNumber(l.metric, found[l.metric]?.values.orEmpty().sortedBy { it.day.t }) }
    }
}
