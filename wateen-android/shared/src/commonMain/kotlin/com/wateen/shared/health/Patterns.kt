package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.abs
import kotlinx.serialization.Serializable

// Lab patterns and N-of-1 experiments (Patterns.swift). The permutation test
// uses the same SplitMix generator and the same shuffle as Swift's standard
// library, so p-values match the iPhone exactly.

data class PatternPoint(val day: Moment, val value: Double, val exposed: Boolean)

data class PatternResult(
    val id: String,
    val title: String,
    val outcome: String,
    val unit: String,
    val points: List<PatternPoint>,
    val meanExposed: Double,
    val meanControl: Double,
    val pValue: Double,
    val hitRate: Double,
    val higherIsBetter: Boolean,
) {
    val delta get() = meanExposed - meanControl
    val exposedCount get() = points.count { it.exposed }
    val controlCount get() = points.count { !it.exposed }
    val strength: Int get() {
        val cuts = listOf(0.01, 0.05, 0.10, 0.20, 0.35)
        val i = cuts.indexOfFirst { pValue < it }
        return 5 - (if (i < 0) 5 else i)
    }
}

/** Swift's SplitMix64 + RandomNumberGenerator.next(upperBound:) (Lemire). */
class SplitMix(var state: Long) {
    fun next(): Long {
        state += -0x61c8864680b583ebL // 0x9E3779B97F4A7C15
        var z = state
        z = (z xor (z ushr 30)) * -0x40a7b892e31b1a47L // 0xBF58476D1CE4E5B9
        z = (z xor (z ushr 27)) * -0x6b2fb644ecceee15L // 0x94D049BB133111EB
        return z xor (z ushr 31)
    }

    private fun mulHighUnsigned(a: Long, b: Long): Long =
        run {
        val al = a and 0xFFFFFFFFL; val ah = a ushr 32; val bl = b and 0xFFFFFFFFL; val bh = b ushr 32
        val mid = ah * bl + ((al * bl) ushr 32)
        val mid2 = al * bh + (mid and 0xFFFFFFFFL)
        ah * bh + (mid ushr 32) + (mid2 ushr 32)
    }

    fun next(upperBound: Long): Long {
        var random = next()
        var low = random * upperBound
        if (low.toULong() < upperBound.toULong()) {
            val t = ((-upperBound).toULong() % upperBound.toULong()).toLong()
            while (low.toULong() < t.toULong()) {
                random = next()
                low = random * upperBound
            }
        }
        return mulHighUnsigned(random, upperBound)
    }

    /** MutableCollection.shuffle(using:) from the Swift standard library. */
    fun <T> shuffle(list: MutableList<T>) {
        if (list.size <= 1) return
        var amount = list.size
        var current = 0
        while (amount > 1) {
            val random = next(amount.toLong()).toInt()
            amount -= 1
            val j = current + random
            val tmp = list[current]; list[current] = list[j]; list[j] = tmp
            current += 1
        }
    }
}

object PatternEngine {
    const val MINIMUM_EACH = 4

    private fun mean(x: List<Double>): Double = x.sum() / maxOf(x.size, 1)

    fun permutationP(a: List<Double>, b: List<Double>, rounds: Int = 2000, seed: Long = 42): Double {
        if (a.isEmpty() || b.isEmpty()) return 1.0
        val observed = abs(mean(a) - mean(b))
        val pool = (a + b).toMutableList()
        val rng = SplitMix(seed)
        var extreme = 0
        repeat(rounds) {
            rng.shuffle(pool)
            val d = abs(mean(pool.subList(0, a.size)) - mean(pool.subList(a.size, pool.size)))
            if (d >= observed - 1e-12) extreme += 1
        }
        return (extreme + 1).toDouble() / (rounds + 1)
    }

    fun evaluate(id: String, title: String, outcome: String, unit: String, higherIsBetter: Boolean, points: List<PatternPoint>): PatternResult? {
        val e = points.filter { it.exposed }.map { it.value }
        val c = points.filter { !it.exposed }.map { it.value }
        if (e.size < MINIMUM_EACH || c.size < MINIMUM_EACH) return null
        val median = Stats.percentile(c, 50.0) ?: return null
        val me = mean(e)
        val mc = mean(c)
        val worse = if (higherIsBetter) me < mc else me > mc
        val hits = e.count { worse == (if (higherIsBetter) it < median else it > median) }
        return PatternResult(id, title, outcome, unit, points.sortedBy { it.day.t }, me, mc, permutationP(e, c),
            hits.toDouble() / e.size, higherIsBetter)
    }

    data class Event(val kind: Kind, val time: Moment) { enum class Kind { MEAL, CAFFEINE } }

    fun run(nights: List<SleepNight>, events: List<Event>, days: List<DaySummary>, calendar: Cal = Cal()): List<PatternResult> {
        val out = mutableListOf<PatternResult>()
        val good = nights.filter { !it.lowQuality }
        val measured = good.filter { !it.isImported }

        val latePoints = good.mapNotNull { n ->
            val deep = n.minutes[SleepStage.DEEP] ?: return@mapNotNull null
            val late = events.any { it.kind == Event.Kind.MEAL && it.time <= n.inBed && n.inBed.since(it.time) <= 3 * 3600 }
            val anyMeal = events.any { it.kind == Event.Kind.MEAL && calendar.sameDay(it.time, n.inBed - 6 * 3600.0) }
            if (anyMeal) PatternPoint(n.outOfBed, deep, late) else null
        }
        evaluate("late-meal-deep", "Late meal", "deep sleep", "min", true, latePoints)?.let { out += it }

        val cafPoints = measured.mapNotNull { n ->
            val day = calendar.startOfDay(n.inBed - 6 * 3600.0)
            val afternoon = calendar.at(day, 0, 14, 0)
            val any = events.any { it.kind == Event.Kind.CAFFEINE && calendar.sameDay(it.time, day) }
            if (!any) return@mapNotNull null
            val late = events.any { it.kind == Event.Kind.CAFFEINE && it.time >= afternoon && it.time < n.inBed }
            PatternPoint(n.outOfBed, n.latencyMinutes, late)
        }
        evaluate("caffeine-pm-latency", "Caffeine after 2 PM", "time to fall asleep", "min", false, cafPoints)?.let { out += it }

        val strainByDay = HashMap<Double, Double>()
        for (d in days) { val s = d.strain ?: continue; val k = calendar.startOfDay(d.day).t; if (k !in strainByDay) strainByDay[k] = s }
        val trainPoints = good.mapNotNull { n ->
            val hrv = n.rmssd ?: return@mapNotNull null
            val day = calendar.startOfDay(n.inBed - 6 * 3600.0)
            val s = strainByDay[day.t] ?: return@mapNotNull null
            PatternPoint(n.outOfBed, hrv, s >= 10)
        }
        evaluate("training-hrv", "Hard training day", "next night's HRV", "ms", true, trainPoints)?.let { out += it }

        return out.sortedBy { it.pValue }
    }

    data class Habit(val id: String, val title: String)

    /** The night's HRV after days you answered yes to a habit, against days you answered no. [answers]: day start, then habit id. */
    fun journal(nights: List<SleepNight>, habits: List<Habit>, answers: Map<Moment, Map<String, Boolean>>, calendar: Cal = Cal()): List<PatternResult> =
        habits.mapNotNull { h ->
            evaluate("journal-" + h.id, h.title, "that night's HRV", "ms", true, nights.filter { !it.lowQuality }.mapNotNull { n ->
                val hrv = n.rmssd ?: return@mapNotNull null
                val yes = answers[calendar.startOfDay(n.inBed - 6 * 3600.0)]?.get(h.id) ?: return@mapNotNull null
                PatternPoint(n.outOfBed, hrv, yes)
            })
        }.sortedBy { it.pValue }
}

@Serializable
data class Experiment(
    val id: String,
    val name: String,
    val metric: Metric,
    val start: Moment,
    val days: Int = 14,
) {
    enum class Metric(val raw: String, val title: String) {
        HRV("hrv", "HRV"), RESTING_HR("restingHR", "Resting HR"), SLEEP("sleep", "Time asleep"), DEEP("deep", "Deep sleep");

        val unit: String get() = if (this == HRV) "ms" else if (this == RESTING_HR) "bpm" else "min"
        val higherIsBetter: Boolean get() = this != RESTING_HR
        fun value(n: SleepNight): Double? = when (this) {
            HRV -> n.rmssd
            RESTING_HR -> n.restingHR
            SLEEP -> n.asleepMinutes
            DEEP -> n.minutes[SleepStage.DEEP]
        }
        companion object { fun of(raw: String) = entries.firstOrNull { it.raw == raw } }
    }

    val end: Moment get() = start + days * 86400.0

    fun result(nights: List<SleepNight>, calendar: Cal = Cal()): PatternResult? {
        val s = calendar.startOfDay(start)
        val e = s + days * 86400.0
        val points = nights.filter { !it.lowQuality }.mapNotNull { n ->
            val v = metric.value(n) ?: return@mapNotNull null
            val t = calendar.startOfDay(n.inBed - 6 * 3600.0)
            when {
                t >= s && t < e -> PatternPoint(n.outOfBed, v, true)
                t < s && t >= s - days * 86400.0 -> PatternPoint(n.outOfBed, v, false)
                else -> null
            }
        }
        return PatternEngine.evaluate(id, name, metric.title.lowercase(), metric.unit, metric.higherIsBetter, points)
    }
}
