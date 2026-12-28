package com.wateen.shared.health

import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import kotlin.math.floor
import kotlin.math.ln
import kotlinx.serialization.Serializable

// Port of Stress.swift: 0-3, each minute, from the last 5 minutes.

@Serializable
data class StressPoint(val time: Moment, val value: Double?, val active: Boolean)

@Serializable
data class StressDay(val points: List<StressPoint>) {
    private fun minutes(test: (Double) -> Boolean) = points.count { it.value != null && test(it.value) } * StressMonitor.STEP / 60
    val latest: StressPoint? get() = points.lastOrNull { it.value != null }
    val highMinutes: Double get() = minutes { it >= 2 }
    val mediumMinutes: Double get() = minutes { it >= 1 && it < 2 }
    val lowMinutes: Double get() = minutes { it < 1 }
    val average: Double? get() = Stats.mean(points.mapNotNull { it.value })
}

object StressMonitor {
    const val WINDOW = 300.0
    const val STEP = 60.0
    const val HR_STEP = 30.0
    const val HR_ONLY_STEP = 33.0
    const val AT_REST = 0.5
    enum class Level { LOW, MEDIUM, HIGH }
    fun level(v: Double): Level = if (v >= 2) Level.HIGH else if (v >= 1) Level.MEDIUM else Level.LOW

    fun value(hr: Double, rmssd: Double?, restingHR: Double, baselineLnRMSSD: Double): Double {
        val v = if (rmssd != null) AT_REST + (hr - restingHR) / HR_STEP + (baselineLnRMSSD - ln(maxOf(1.0, rmssd)))
        else AT_REST + (hr - restingHR) / HR_ONLY_STEP
        return v.coerceIn(0.0, 3.0)
    }

    /** Minutes of high stress in a usual day: the mean of [days], each one's points up to the same time of day. Null until two of them have half an hour of readings. */
    fun typicalHigh(days: List<List<StressPoint>>): Double? {
        val read = days.map { d -> StressDay(d.filter { it.value != null }) }.filter { it.points.size * STEP >= 1800 }
        return if (read.size < 2) null else Stats.mean(read.map { it.highMinutes })
    }

    fun day(epochs: List<Epoch>, restingHR: Double, baselineLnRMSSD: Double): StressDay {
        val sorted = epochs.sortedBy { it.start.t }
        var lo = 0
        var hi = 0
        return StressDay(sorted.map { floor(it.start.t / STEP) * STEP }.distinct().map { m ->
            while (lo < sorted.size && sorted[lo].start.t < m + STEP - WINDOW) lo += 1
            while (hi < sorted.size && sorted[hi].start.t < m + STEP) hi += 1
            val g = sorted.subList(lo, maxOf(lo, hi))
            val moving = g.any { (it.movement ?: 0.0) > SleepAnalyzer.MOVEMENT_THRESHOLD * 3 } || g.sumOf { it.steps } > 30
            val hrs = g.mapNotNull { it.bpm }
            val v = if (hrs.size < 4) null
            else (value(Stats.mean(hrs)!!, HRV.rmssd(g.flatMap { it.rr }), restingHR, baselineLnRMSSD) * 10).rounded() / 10
            StressPoint(Moment(m), v, moving)
        })
    }
}
