package com.wateen.shared.imports

import com.wateen.shared.health.DaySummary
import com.wateen.shared.health.SleepNight
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.abs
import kotlin.math.sqrt

// Port of Comparison.swift: WHOOP's and Wateen's numbers for the same wake-up days.

data class CompareValues(val recovery: Double? = null, val hrv: Double? = null, val restingHR: Double? = null, val sleepHours: Double? = null, val strain: Double? = null)
data class CompareRow(val day: Moment, val whoop: CompareValues, val wateen: CompareValues)
/** [meanDiff] is Wateen less WHOOP; the correlation needs 5 pairs. */
data class MetricAgreement(val metric: String, val unit: String, val pairs: Int, val meanDiff: Double, val meanAbsDiff: Double, val correlation: Double?)

object WhoopComparison {
    fun rows(whoop: List<WhoopDay>, nights: List<SleepNight>, recoveries: List<Pair<Moment, Int>>, days: List<DaySummary>, cal: Cal = Cal()): List<CompareRow> {
        val out = HashMap<Moment, CompareRow>()
        for (w in whoop) {
            val d = cal.startOfDay(w.wakeOnset ?: (w.cycleStart + 86400.0))
            out[d] = CompareRow(d, CompareValues(w.recovery, w.hrv, w.restingHR, w.asleepMin?.let { it / 60 }, w.strain), CompareValues())
        }
        fun own(at: Moment, change: (CompareValues) -> CompareValues) { val d = cal.startOfDay(at); out[d]?.let { out[d] = it.copy(wateen = change(it.wateen)) } }
        for (n in nights) if (n.source == null && !n.lowQuality) own(n.outOfBed) { it.copy(hrv = n.rmssd, restingHR = n.restingHR, sleepHours = n.asleepMinutes / 60) }
        for ((day, score) in recoveries) own(day) { it.copy(recovery = score.toDouble()) }
        for (s in days) if (s.source == null && s.strain != null) own(s.day) { it.copy(strain = s.strain) }
        return out.values.filter { it.wateen != CompareValues() }.sortedByDescending { it.day.t }
    }

    fun agreement(rows: List<CompareRow>): List<MetricAgreement> = listOf<Triple<String, String, (CompareValues) -> Double?>>(
        Triple("Recovery", "%") { it.recovery }, Triple("HRV", "ms") { it.hrv }, Triple("Resting HR", "bpm") { it.restingHR }, Triple("Sleep", "h") { it.sleepHours }, Triple("Strain", "") { it.strain },
    ).mapNotNull { (name, unit, get) ->
        val pairs = rows.mapNotNull { r -> val a = get(r.whoop); val b = get(r.wateen); if (a == null || b == null) null else a to b }
        if (pairs.isEmpty()) return@mapNotNull null
        val diffs = pairs.map { it.second - it.first }
        MetricAgreement(name, unit, pairs.size, diffs.sum() / diffs.size, diffs.sumOf { abs(it) } / diffs.size, if (pairs.size >= 5) pearson(pairs) else null)
    }

    private fun pearson(p: List<Pair<Double, Double>>): Double? {
        val mx = p.sumOf { it.first } / p.size; val my = p.sumOf { it.second } / p.size
        val sxx = p.sumOf { (it.first - mx) * (it.first - mx) }; val syy = p.sumOf { (it.second - my) * (it.second - my) }
        return if (sxx <= 0 || syy <= 0) null else p.sumOf { (it.first - mx) * (it.second - my) } / sqrt(sxx * syy)
    }
}
