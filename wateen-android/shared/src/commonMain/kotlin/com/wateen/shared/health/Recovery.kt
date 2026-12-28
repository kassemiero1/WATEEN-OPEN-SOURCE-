package com.wateen.shared.health

import com.wateen.shared.cycle.CycleModel
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.ln
import kotlinx.serialization.Serializable

// Port of the baseline and recovery parts of Recovery.swift.

@Serializable
data class MeanSD(val mean: Double, val sd: Double) { fun z(v: Double) = (v - mean) / sd }

/** Your usual values over the last 30 good nights (each needs 3). */
@Serializable
class Baseline private constructor(
    val nights: Int, val hrvNights: Int, val rhrNights: Int,
    val lnRMSSD: MeanSD?, val restingHR: MeanSD?, val respiratoryRate: MeanSD?,
    val effortRestingHR: Double?, val skinTemp: Double?,
) {
    val isReady: Boolean get() = lnRMSSD != null && restingHR != null

    companion object {
        operator fun invoke(history: List<SleepNight>): Baseline {
            val recent = history.filter { !it.lowQuality }.takeLast(30)
            fun pair(x: List<Double>, floor: Double): MeanSD? =
                if (x.size < 3) null else MeanSD(Stats.mean(x)!!, maxOf(Stats.sd(x)!!, 0.01, floor))
            fun usual(x: List<Double>) = if (x.size >= 3) Stats.mean(x) else null
            val hrv = recent.mapNotNull { it.rmssd }.filter { it > 0 }.map { ln(it) }
            val rhr = recent.mapNotNull { it.restingHR }
            return Baseline(
                recent.size, hrv.size, rhr.size,
                lnRMSSD = pair(hrv, RecoveryScore.FLOOR_LN_RMSSD), restingHR = pair(rhr, RecoveryScore.FLOOR_RHR),
                respiratoryRate = pair(recent.mapNotNull { it.respiratoryRate }, RecoveryScore.FLOOR_BREATHING),
                effortRestingHR = usual(recent.mapNotNull { it.effortRestHR }),
                skinTemp = usual(recent.filter { it.liveOnly != true }.mapNotNull { it.skinTemp }),
            )
        }

        /** Compares tonight with nights from the same half of the cycle once there are 3. */
        fun cycleAware(history: List<SleepNight>, cycle: CycleModel, tonight: Moment): Pair<Baseline, Boolean> {
            val phase = cycle.phase(tonight) ?: return Baseline(history) to false
            fun luteal(p: CycleModel.Phase) = p == CycleModel.Phase.LUTEAL
            val b = Baseline(history.filter { n -> cycle.phase(n.inBed)?.let { luteal(it) == luteal(phase) } ?: false })
            return if (b.isReady) b to true else Baseline(history) to false
        }
    }
}

@Serializable
data class RecoveryScore(
    val score: Int,
    val hrvZ: Double,
    val rhrZ: Double,
    val breathingZ: Double?,
    /** (performance - 70) / 15. */
    val sleepScore: Double,
    val sleepPerformance: Double,
    val tempDelta: Double?,
    val weights: Weights,
    /** Wateen's own score, before another method replaced it. */
    val ownScore: Int,
    val blend: Double,
    /** The curve's middle this score used. */
    val middle: Double = CURVE_MIDDLE,
) {
    @Serializable
    data class Weights(val hrv: Double, val rhr: Double, val sleep: Double, val breathing: Double)
    enum class Level { LOW, MEDIUM, HIGH }
    enum class Kind { HRV, RESTING_HR, SLEEP }
    data class Driver(val kind: Kind, val points: Double, val z: Double)

    fun overriding(score: Int) = copy(score = score.coerceIn(1, 99))
    val level: Level get() = if (score >= 67) Level.HIGH else if (score >= 34) Level.MEDIUM else Level.LOW
    val isOwnMethod: Boolean get() = score == ownScore

    /** A normal day's score: the curve's middle. */
    val neutral: Int get() = curve(0.0, middle).roundedInt()

    /** Points each part moved the score from [neutral]. */
    val drivers: List<Driver>
        get() = listOf(
            Driver(Kind.HRV, pointsPerUnit * weights.hrv * hrvZ, hrvZ),
            Driver(Kind.RESTING_HR, -pointsPerUnit * weights.rhr * rhrZ, rhrZ),
            Driver(Kind.SLEEP, pointsPerUnit * weights.sleep * sleepScore, sleepScore),
        )
    val breathingPoints: Double? get() = breathingZ?.let { -pointsPerUnit * weights.breathing * it }

    private val pointsPerUnit: Double
        get() {
            val mid = curve(0.0, middle) / 100
            return if (abs(blend) < 1e-6) 100 * CURVE_SLOPE * mid * (1 - mid) else curve(blend, middle) / blend - 100 * mid / blend
        }

    companion object {
        const val CURVE_MIDDLE = 0.35
        const val CURVE_SLOPE = 0.9
        const val W_HRV = 0.30
        const val W_RHR = 0.30
        const val W_SLEEP = 0.50
        const val W_BREATHING = 0.30
        const val FLOOR_LN_RMSSD = 0.15
        const val FLOOR_RHR = 2.0
        const val FLOOR_BREATHING = 0.3

        fun curve(blend: Double, middle: Double = CURVE_MIDDLE): Double = 100 / (1 + exp(-(middle + CURVE_SLOPE * blend)))
        fun blend(forScore: Double): Double {
            val p = forScore.coerceIn(2.0, 98.0) / 100
            return (ln(p / (1 - p)) - CURVE_MIDDLE) / CURVE_SLOPE
        }

        /** null when the night has too little data, or the baseline has under 3 nights. */
        fun of(night: SleepNight, baseline: Baseline, sleepNeedHours: Double, previous: List<SleepNight> = emptyList(),
               naps: List<Nap> = emptyList(), cal: Cal = Cal()): RecoveryScore? {
            if (night.lowQuality) return null
            val h = baseline.lnRMSSD ?: return null
            val r = baseline.restingHR ?: return null
            val rmssd = night.rmssd?.takeIf { it > 0 } ?: return null
            val rhr = night.restingHR ?: return null
            val hrvZ = h.z(ln(rmssd))
            val rhrZ = r.z(rhr)
            val breathingZ = night.respiratoryRate?.let { baseline.respiratoryRate?.z(it) }
            val performance = SleepScore(night, previous.filter { it.outOfBed <= night.inBed }, sleepNeedHours, naps, cal).score?.toDouble()
                ?: minOf(100.0, night.asleepMinutes / 60 / sleepNeedHours * 100)
            val sleep = (performance - 70) / 15
            val w = WhoopTuning.current.let { Weights(it.wHRV, it.wRHR, it.wSleep, it.wBreathing) }
            val z = w.hrv * hrvZ - w.rhr * rhrZ + w.sleep * sleep - w.breathing * (breathingZ ?: 0.0)
            val middle = WhoopTuning.current.middle
            val score = curve(z, middle).roundedInt().coerceIn(1, 99)
            return RecoveryScore(score, hrvZ, rhrZ, breathingZ, sleep, performance,
                night.skinTemp?.let { t -> baseline.skinTemp?.let { t - it } }, w, score, z, middle)
        }
    }
}

object RecoveryHistory {
    data class Scored(val night: SleepNight, val score: RecoveryScore)

    /** Each night against the nights before it, with its own sleep need. [naps]: those in the days up to a night, for its consistency. */
    fun scores(nights: List<SleepNight>, cal: Cal = Cal(), naps: (SleepNight) -> List<Nap> = { emptyList() }, need: (SleepNight) -> Double): List<Scored> {
        val sorted = nights.sortedBy { it.outOfBed.t }
        return sorted.indices.mapNotNull { i ->
            val before = sorted.subList(0, i)
            RecoveryScore.of(sorted[i], Baseline(before), need(sorted[i]), before.takeLast(8), naps(sorted[i]), cal)?.let { Scored(sorted[i], it) }
        }
    }
}

@Serializable
data class DaySummary(
    val day: Moment, val strain: Double?, val recovery: Int?, val source: String? = null,
    val steps: Int? = null, val kcal: Double? = null,
)
