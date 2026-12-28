package com.wateen.shared.health

import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.MotionState
import com.wateen.shared.time.Moment
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.sqrt
import com.wateen.shared.time.roundedInt
import kotlinx.serialization.Serializable

// Port of HRV.swift, Epochs.swift and Wear.swift. The Swift files hold the
// research behind each number; constants and order of operations match them.

object HRV {
    /** Keeps 300-2000 ms and drops beats over 20 % from the previous kept one (Malik 1989). */
    fun clean(rr: List<Double>): List<Double> {
        val out = ArrayList<Double>(rr.size)
        for (v in rr) {
            if (v !in 300.0..2000.0) continue
            val last = out.lastOrNull()
            if (last != null && abs(v - last) / last > 0.2) continue
            out += v
        }
        return out
    }

    /** Root mean square of successive differences, ms. Needs 20+ clean beats. */
    fun rmssd(rr: List<Double>): Double? {
        val c = clean(rr)
        if (c.size < 20) return null
        var sum = 0.0
        for (i in 1 until c.size) sum += (c[i] - c[i - 1]) * (c[i] - c[i - 1])
        return sqrt(sum / (c.size - 1))
    }
}

object Stats {
    fun mean(x: List<Double>): Double? = if (x.isEmpty()) null else x.sum() / x.size
    fun sd(x: List<Double>): Double? {
        if (x.size < 2) return null
        val m = x.sum() / x.size
        return sqrt(x.sumOf { (it - m) * (it - m) } / (x.size - 1))
    }
    fun percentile(x: List<Double>, p: Double): Double? {
        if (x.isEmpty()) return null
        return x.sorted()[(p / 100 * (x.size - 1)).roundedInt().coerceIn(0, x.size - 1)]
    }
    /** The middle value, or the mean of the two middle ones. */
    fun median(x: List<Double>): Double? {
        if (x.isEmpty()) return null
        val s = x.sorted(); val m = s.size / 2
        return if (s.size % 2 == 1) s[m] else (s[m - 1] + s[m]) / 2
    }
}

/** 30 seconds of band data. */
@Serializable
data class Epoch(
    val start: Moment,
    val bpm: Double?,
    val rr: List<Double> = emptyList(),
    val movement: Double? = null,
    val steps: Int = 0,
    val skinTemp: Double? = null,
    val motion: MotionState? = null,
    /** Highest per-second heart rate (null in older data: use bpm). */
    val peakBPM: Double? = null,
) {
    val topBPM: Double? get() = peakBPM ?: bpm

    companion object {
        const val LENGTH = 30.0
        fun bucket(t: Moment) = Moment(floor(t.t / LENGTH) * LENGTH)

        /** Average heart rate over time (harmonic mean). */
        fun averageHR(epochs: List<Epoch>): Double? {
            val b = epochs.mapNotNull { it.bpm }.filter { it > 0 }
            return if (b.isEmpty()) null else b.size / b.sumOf { 1 / it }
        }

        fun build(records: List<BandRecord>): List<Epoch> {
            val sorted = records.sortedBy { it.time.t }
            val stepsIn = stepIncrements(sorted)
            // In order, so each 30 seconds is one run of records.
            val groups = ArrayList<Pair<Double, List<BandRecord>>>()
            var from = 0
            while (from < sorted.size) {
                val start = bucket(sorted[from].time).t
                var to = from + 1
                while (to < sorted.size && bucket(sorted[to].time).t == start) to += 1
                groups += start to sorted.subList(from, to)
                from = to
            }
            return groups.map { (start, g) ->
                val hrs = g.mapNotNull { it.bpm?.toDouble() }
                Epoch(
                    start = Moment(start), bpm = Stats.mean(hrs), rr = g.flatMap { it.rr },
                    movement = Stats.mean(g.mapNotNull { it.accel }), steps = stepsIn[start] ?: 0,
                    skinTemp = Stats.mean(g.mapNotNull { it.skinTemp }),
                    motion = g.mapNotNull { it.motion }.groupingBy { it }.eachCount().maxByOrNull { it.value }?.key,
                    peakBPM = hrs.maxOrNull(),
                )
            }
        }

        /** Rises of the band's running step counter, credited to the epoch they land in, at most 4 steps a second. */
        internal fun stepIncrements(sorted: List<BandRecord>): Map<Double, Int> {
            val out = HashMap<Double, Int>()
            var last: Int? = null
            var lastTime: Moment? = null
            var lastChange: Moment? = null
            for (r in sorted) {
                val s = r.steps ?: continue
                val l = last; val lt = lastTime
                last = s; lastTime = r.time
                if (l == null || lt == null) { lastChange = r.time; continue }
                var rise = s - l
                if (rise < 0) rise = if (l > 60_000 && s < 5_536) s + 65_536 - l else s // wrapped, or the band restarted
                if (rise <= 0) continue
                val gap = r.time.since(lt)
                val since = if (gap > 60) minOf(gap, 7_200.0) else minOf(60.0, maxOf(1.0, r.time.since(lastChange ?: lt)))
                val k = bucket(r.time).t
                out[k] = (out[k] ?: 0) + minOf(rise, (4 * since).toInt())
                lastChange = r.time
            }
            return out
        }
    }
}

data class WearGap(val start: Moment, val end: Moment) { val minutes: Double get() = end.since(start) / 60 }

object Wear {
    const val OFF_WRIST_TEMP = 28.0
    fun onWrist(e: Epoch): Boolean = e.bpm != null && (e.skinTemp == null || e.skinTemp >= OFF_WRIST_TEMP)

    fun gaps(epochs: List<Epoch>, from: Moment, to: Moment, minMinutes: Double = 10.0): List<WearGap> {
        val out = mutableListOf<WearGap>()
        var cursor = from
        for (t in epochs.filter { onWrist(it) && it.start >= from && it.start < to }.map { it.start }.sorted()) {
            if (t.since(cursor) >= minMinutes * 60) out += WearGap(cursor, t)
            cursor = t + Epoch.LENGTH
        }
        if (to.since(cursor) >= minMinutes * 60) out += WearGap(cursor, to)
        return out
    }

    fun wornMinutes(epochs: List<Epoch>, from: Moment, to: Moment): Double =
        epochs.count { onWrist(it) && it.start >= from && it.start < to } * Epoch.LENGTH / 60
}
