package com.wateen.shared.health

import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import kotlin.math.exp
import kotlinx.serialization.Serializable

// Port of HeartZones.swift, StrainScore (Recovery.swift), StrainPlanner.swift and Workouts.swift.

/** Five zones from heart-rate reserve (Karvonen), or the user's own. */
@Serializable
class HeartZones private constructor(
    val restingHR: Double, val maxHR: Double, val manual: Boolean,
    /** Lowest bpm of zones 1-5. */
    val lowerBounds: List<Double>,
) {
    val upperBounds: List<Double> get() = List(5) { if (it < 4) lowerBounds[it + 1] - 1 else maxHR }

    /** 0-4, or null below zone 1. */
    fun zone(bpm: Double): Int? = lowerBounds.indexOfLast { bpm >= it }.takeIf { bpm >= lowerBounds[0] }
    fun reserve(bpm: Double): Double = ((bpm - restingHR) / maxOf(1.0, maxHR - restingHR)).coerceIn(0.0, 1.0)

    companion object {
        val SHARES = listOf(0.4, 0.6, 0.7, 0.8, 0.9)
        operator fun invoke(restingHR: Double, maxHR: Double, manualLowerBounds: List<Double>? = null): HeartZones {
            val rest = maxOf(30.0, restingHR); val top = maxOf(rest + 20, maxHR)
            val own = manualLowerBounds?.takeIf { b -> b.size == 5 && b.zipWithNext().all { it.first < it.second } && b[0] > rest && b[4] < top }
            return HeartZones(rest, top, own != null, own ?: SHARES.map { (rest + it * (top - rest)).rounded() })
        }
        /** Tanaka 2001. */
        fun ageMax(age: Int): Double = (208 - 0.7 * age).rounded()
        fun maxHR(age: Int, userSet: Double?, highestSeen: Double?): Double {
            if (userSet != null && userSet in 120.0..230.0) return userSet
            val formula = ageMax(age)
            return if (highestSeen != null && highestSeen > formula && highestSeen <= 230) minOf(highestSeen, formula + 8).rounded() else formula
        }
    }
}

@Serializable
data class StrainScore(
    val strain: Double,
    /** Banister TRIMP over 25 % of reserve: what an activity needs to count. */
    val trimp: Double,
    val zoneMinutes: List<Double>, val zones: HeartZones,
    /** What strain is worked out from ([loadPerMinute]). */
    val load: Double = 0.0,
) {
    val maxHR: Double get() = zones.maxHR
    fun overriding(strain: Double) = copy(strain = (strain.coerceIn(0.0, 21.0) * 10).rounded() / 10)

    companion object {
        const val REST_FLOOR = 0.25

        const val LOAD_FLOOR = 0.31

        fun fromLoad(l: Double): Double = (minOf(21.0, WhoopTuning.current.strain(l)) * 10).rounded() / 10
        fun load(forStrain: Double): Double = WhoopTuning.current.load(forStrain.coerceIn(0.0, 21.0))
        /** The load of a minute at a share of heart-rate reserve, which starts at the usual resting heart rate, not last night's. */
        fun loadPerMinute(share: Double): Double = if (share >= LOAD_FLOOR) exp(4 * (share - 0.5)) else 0.0
        /** Banister TRIMP for a minute at a share of heart-rate reserve. */
        fun trimpPerMinute(share: Double, female: Boolean): Double = when {
            share < REST_FLOOR -> 0.0
            female -> share * 0.86 * exp(1.67 * share)
            else -> share * 0.64 * exp(1.92 * share)
        }

        fun of(epochs: List<Epoch>, restingHR: Double, age: Int, female: Boolean, zones: HeartZones? = null): StrainScore {
            val z = zones ?: HeartZones(restingHR, HeartZones.ageMax(age))
            val minutes = Epoch.LENGTH / 60
            val inZone = MutableList(5) { 0.0 }
            var t = 0.0
            var l = 0.0
            for (e in epochs) {
                val hr = e.bpm ?: continue
                val share = ((hr - restingHR) / maxOf(1.0, z.maxHR - restingHR)).coerceIn(0.0, 1.0)
                t += minutes * trimpPerMinute(share, female)
                l += minutes * loadPerMinute(share)
                z.zone(hr)?.let { inZone[it] += minutes }
            }
            return StrainScore(fromLoad(l), t, inZone, z, l)
        }
    }
}

object StrainPlanner {
    private val MIDDLE = listOf(0.55, 0.65, 0.75, 0.85, 0.95)
    private fun perMinute(zone: Int) = StrainScore.loadPerMinute(MIDDLE[zone.coerceIn(0, 4)])

    /** Today's target range from recovery. */
    fun target(recovery: Int): ClosedFloatingPointRange<Double> {
        val c = 6 + 12 * recovery.coerceIn(0, 100).toDouble() / 100
        return maxOf(0.0, c - 1.5)..minOf(21.0, c + 1.5)
    }
    fun projected(currentLoad: Double, minutes: Double, zone: Int): Double =
        StrainScore.fromLoad(currentLoad + minutes * perMinute(zone))
    /** Minutes in [zone] to reach [goal]; null when already there or over 4 hours away. */
    fun minutesToReach(goal: Double, currentLoad: Double, zone: Int): Double? {
        if (goal >= 21 || StrainScore.fromLoad(currentLoad) >= goal) return null
        return ((StrainScore.load(goal) - currentLoad) / perMinute(zone)).takeIf { it <= 240 }
    }
}

@Serializable
data class DetectedWorkout(
    val start: Moment, val end: Moment, val avgHR: Double, val maxHR: Double, val strain: Double, val stepsPerMinute: Double?,
) {
    enum class Guess { RUN, WALK, WORKOUT }
    val minutes: Double get() = end.since(start) / 60
    val guess: Guess
        get() = if (stepsPerMinute == null) Guess.WORKOUT else if (stepsPerMinute >= 140) Guess.RUN
        else if (stepsPerMinute >= 70) Guess.WALK else Guess.WORKOUT
}

object WorkoutDetector {
    const val JOIN_GAP = 8 * 60.0
    const val MIN_TRIMP = 10.0
    const val QUIET_CHECK_MINUTES = 30.0
    private const val QUIET_EPOCHS = 8
    private const val QUIET_SHARE = 0.40
    private const val QUIET_STEPS = 15.0

    /** Trims quiet ends (sitting, low heart rate) from bouts under 30 minutes; null when nothing counts. */
    private fun active(bout: List<Epoch>, restingHR: Double, maxHR: Double, counts: (List<Epoch>) -> Boolean): List<Epoch>? {
        fun whole() = bout.takeIf(counts)
        if (bout.last().start.since(bout.first().start) + Epoch.LENGTH >= QUIET_CHECK_MINUTES * 60 || bout.size < QUIET_EPOCHS) return whole()
        val limit = restingHR + QUIET_SHARE * (maxHR - restingHR)
        val quiet = BooleanArray(bout.size)
        for (i in 0..bout.size - QUIET_EPOCHS) {
            val w = bout.subList(i, i + QUIET_EPOCHS)
            val steps = w.sumOf { it.steps } / (QUIET_EPOCHS * Epoch.LENGTH / 60)
            val hr = Stats.mean(w.mapNotNull { it.bpm }) ?: continue
            if (hr < limit && steps < QUIET_STEPS) quiet.fill(true, i, i + QUIET_EPOCHS)
        }
        if (quiet.none { it }) return whole()
        val parts = mutableListOf<IntRange>()
        var start = -1
        for (i in 0..bout.size) {
            if (i == bout.size || quiet[i]) { if (start >= 0) parts += start until i; start = -1 } else if (start < 0) start = i
        }
        val good = parts.filter { counts(bout.slice(it)) }
        return if (good.isEmpty()) null else bout.subList(good.first().first, good.last().last + 1)
    }

    fun detect(epochs: List<Epoch>, restingHR: Double, age: Int, female: Boolean, minMinutes: Double = 12.0,
               zones: HeartZones? = null, /** Strain counts from here. */ usualHR: Double? = null): List<DetectedWorkout> {
        val maxHR = zones?.maxHR ?: HeartZones.ageMax(age)
        val threshold = restingHR + 0.5 * (maxHR - restingHR)
        val e = epochs.sortedBy { it.start.t }
        val bouts = mutableListOf<IntRange>()
        var i = 0
        while (i < e.size) {
            if ((e[i].bpm ?: Double.NEGATIVE_INFINITY) < threshold) { i += 1; continue }
            var j = i
            var lastHigh = i
            var dip = 0
            while (j + 1 < e.size) {
                val next = e[j + 1]
                if (next.start.since(e[j].start) > 180) break
                if ((next.bpm ?: 0.0) >= threshold) { lastHigh = j + 1; dip = 0 } else { dip += 1; if (dip > 6) break }
                j += 1
            }
            val prev = bouts.lastOrNull()
            if (prev != null && e[i].start.since(e[prev.last].start + Epoch.LENGTH) <= JOIN_GAP) bouts[bouts.size - 1] = prev.first..lastHigh
            else bouts += i..lastHigh
            i = lastHigh + 1
        }
        fun score(x: List<Epoch>) = StrainScore.of(x, restingHR, age, female, zones)
        fun counts(x: List<Epoch>) = x.isNotEmpty() &&
            x.last().start.since(x.first().start) + Epoch.LENGTH >= minMinutes * 60 && score(x).trimp >= MIN_TRIMP
        return bouts.mapNotNull { r ->
            val bout = active(e.subList(r.first, r.last + 1), restingHR, maxHR, ::counts) ?: return@mapNotNull null
            val hrs = bout.mapNotNull { it.bpm }
            if (hrs.isEmpty()) return@mapNotNull null
            val start = bout.first().start
            val end = bout.last().start + Epoch.LENGTH
            val steps = bout.sumOf { it.steps }
            DetectedWorkout(start, end, Epoch.averageHR(bout) ?: Stats.mean(hrs)!!, bout.mapNotNull { it.topBPM }.max(),
                StrainScore.of(bout, usualHR ?: restingHR, age, female, zones).strain, if (steps > 0) steps / (end.since(start) / 60) else null)
        }
    }
}
