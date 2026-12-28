package com.wateen.shared.health

import com.wateen.shared.imports.WhoopDay
import com.wateen.shared.imports.WhoopNap
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import kotlin.concurrent.Volatile
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.pow
import kotlinx.serialization.Serializable

// Port of WhoopTuning.swift: the standard values, and the fit to the person's own export.

@Serializable
data class WhoopTuning(
    /** The strain curve's start and rise; null: the standard ones. */
    val strainStart: Double? = null,
    val strainRise: Double? = null,
    val strainK: Double = 3.1,
    val strainC: Double = 3.0,
    val wHRV: Double = RecoveryScore.W_HRV,
    val wRHR: Double = RecoveryScore.W_RHR,
    val wSleep: Double = RecoveryScore.W_SLEEP,
    val wBreathing: Double = RecoveryScore.W_BREATHING,
    /** The recovery curve's middle, a normal day's score; null: the standard one. */
    val recoveryMiddle: Double? = null,
    // Written by older versions and kept so their files still open; nothing reads them.
    val wHours: Double = 0.78,
    val wRegularity: Double = 0.0,
    val wEfficiency: Double = 0.0,
    val hoursFull: Double? = 0.76,
    val sleepBaseHours: Double? = null,
    val breathingFit: Double? = null,
    val breathingPairs: Int? = null,
    val strainPoints: Int = 0,
    val recoveryPoints: Int = 0,
    val sleepPoints: Int = 0,
    val needPoints: Int = 0,
    /** Average miss before and after the fit. */
    val strainErr: List<Double> = emptyList(),
    val recoveryErr: List<Double> = emptyList(),
    val sleepErr: List<Double> = emptyList(),
    val fittedAt: Moment? = null,
) {
    val breathingOffset: Double get() = breathingFit ?: 0.0

    val curveStart: Double get() = strainStart ?: STANDARD_START
    val curveRise: Double get() = strainRise ?: STANDARD_RISE
    private fun curve(load: Double) = curveStart + curveRise * ln(1 + STRAIN_GRAIN * load)
    /** The strain at the lightest load, and the power that leads up to it from 0 with the same slope. */
    private fun foot(): Pair<Double, Double> {
        val s = curve(LIGHTEST_LOAD)
        return s to LIGHTEST_LOAD * curveRise * STRAIN_GRAIN / (1 + STRAIN_GRAIN * LIGHTEST_LOAD) / s
    }

    fun strain(load: Double): Double {
        if (load <= 0) return 0.0
        if (load >= LIGHTEST_LOAD) return curve(load)
        val (s, power) = foot()
        return s * (load / LIGHTEST_LOAD).pow(power)
    }
    fun load(forStrain: Double): Double {
        if (forStrain <= 0) return 0.0
        val (s, power) = foot()
        return if (forStrain >= s) (exp((forStrain - curveStart) / curveRise) - 1) / STRAIN_GRAIN
        else LIGHTEST_LOAD * (forStrain / s).pow(1 / power)
    }
    val middle: Double get() = recoveryMiddle ?: RecoveryScore.CURVE_MIDDLE
    fun recovery(hrvZ: Double, rhrZ: Double, sleepPerformance: Double, breathingZ: Double?): Double =
        RecoveryScore.curve(wHRV * hrvZ - wRHR * rhrZ + wSleep * (sleepPerformance - 70) / 15 - wBreathing * (breathingZ ?: 0.0), middle)
    fun sleepScore(hours: Double, regularity: Double?, efficiency: Double): Double {
        val curve = 71 / (1 + exp(-8.35 * ((hours / 100).coerceIn(0.0, 1.0) - 0.449)))
        return (curve + 0.19 * (regularity ?: 45.0) + 0.37 * efficiency.coerceIn(0.0, 100.0) - 33.8).coerceIn(0.0, 100.0)
    }

    companion object {
        const val STANDARD_START = 3.39
        const val STANDARD_RISE = 5.46
        const val STRAIN_GRAIN = 0.027
        /** The lightest load WHOOP gave a strain for; under it the curve is an assumption. */
        const val LIGHTEST_LOAD = 5.42
        val STANDARD = WhoopTuning()
        /** The tuning every score uses. Set once at launch and after an import. */
        @Volatile var current: WhoopTuning = STANDARD
    }
}

/** Fits kept only when they read closer to WHOOP than the standard values. */
object WhoopTuningFit {
    data class StrainPoint(val load: Double, val whoop: Double)

    fun fit(days: List<WhoopDay>, naps: List<WhoopNap>, strain: List<StrainPoint>, from: WhoopTuning = WhoopTuning.STANDARD): WhoopTuning =
        fitNeed(days, naps, sleepError(days, fitRecovery(days, fitStrain(strain, from))))

    private fun mean(x: List<Double>) = Stats.mean(x) ?: 0.0

    fun breathingOffset(band: List<Double>, whoop: List<Double>): Double? {
        val gaps = band.zip(whoop) { a, b -> b - a }.filter { it.isFinite() }
        return if (gaps.size < 3) null else ((Stats.median(gaps)!! * 20).rounded() / 20).coerceIn(-1.5, 1.5)
    }

    /** The curve's start and rise by least squares, pulled toward the standard ones. */
    private fun fitStrain(points: List<StrainPoint>, c: WhoopTuning): WhoopTuning {
        val pts = points.filter { it.load >= WhoopTuning.LIGHTEST_LOAD && it.whoop > 0 }
        if (pts.size < 6) return c
        fun err(m: WhoopTuning) = mean(pts.map { abs(minOf(21.0, m.strain(it.load)) - it.whoop) })
        val before = err(c)
        val lambda = 1.0
        val ata = arrayOf(doubleArrayOf(lambda, 0.0), doubleArrayOf(0.0, lambda))
        val atb = doubleArrayOf(lambda * WhoopTuning.STANDARD_START, lambda * WhoopTuning.STANDARD_RISE)
        for (p in pts) {
            val v = doubleArrayOf(1.0, ln(1 + WhoopTuning.STRAIN_GRAIN * p.load))
            for (i in 0..1) { atb[i] += v[i] * p.whoop; for (j in 0..1) ata[i][j] += v[i] * v[j] }
        }
        val th = solve(ata, atb) ?: return c
        val m = c.copy(strainStart = th[0].coerceIn(1.0, 7.0), strainRise = th[1].coerceIn(3.0, 9.0))
        val after = err(m)
        return if (after < before - 0.05) m.copy(strainPoints = pts.size, strainErr = listOf(before, after))
        else c.copy(strainErr = listOf(before, before))
    }

    private class Row(val hrvZ: Double, val rhrZ: Double, val perf: Double, val breathingZ: Double?, val y: Double)

    private fun recoveryRows(days: List<WhoopDay>): List<Row> {
        val d = days.sortedBy { it.cycleStart.t }
        fun z(v: Double, prior: List<Double>, floor: Double): Double? =
            if (prior.size < 3) null else (v - mean(prior)) / maxOf(Stats.sd(prior)!!, floor)
        return d.indices.mapNotNull { i ->
            val y = d[i].recovery ?: return@mapNotNull null
            val hrv = d[i].hrv?.takeIf { it > 0 } ?: return@mapNotNull null
            val rhr = d[i].restingHR ?: return@mapNotNull null
            val perf = d[i].sleepPerformance ?: return@mapNotNull null
            val prior = d.subList(maxOf(0, i - 30), i)
            val hz = z(ln(hrv), prior.mapNotNull { it.hrv }.filter { it > 0 }.map { ln(it) }, RecoveryScore.FLOOR_LN_RMSSD) ?: return@mapNotNull null
            val rz = z(rhr, prior.mapNotNull { it.restingHR }, RecoveryScore.FLOOR_RHR) ?: return@mapNotNull null
            Row(hz, rz, perf, d[i].respiratoryRate?.let { z(it, prior.mapNotNull { p -> p.respiratoryRate }, RecoveryScore.FLOOR_BREATHING) }, y)
        }
    }

    /** The weights and the curve's middle by least squares, pulled toward the standard ones. */
    private fun fitRecovery(days: List<WhoopDay>, c: WhoopTuning): WhoopTuning {
        val rows = recoveryRows(days)
        if (rows.size < 8) return c
        fun err(m: WhoopTuning) = mean(rows.map { abs(m.recovery(it.hrvZ, it.rhrZ, it.perf, it.breathingZ).coerceIn(1.0, 99.0) - it.y) })
        val before = err(c)
        val s0 = WhoopTuning.STANDARD
        val slope = RecoveryScore.CURVE_SLOPE
        val prior = doubleArrayOf(RecoveryScore.CURVE_MIDDLE, slope * s0.wHRV, slope * s0.wRHR, slope * s0.wSleep, slope * s0.wBreathing)
        val hold = doubleArrayOf(2.0, 10.0, 10.0, 10.0, 10.0)
        val ata = Array(5) { DoubleArray(5) }
        val atb = DoubleArray(5)
        for (r in rows) {
            // log(y / (100 - y)) = middle + slope x blend.
            val v = doubleArrayOf(1.0, r.hrvZ, -r.rhrZ, (r.perf - 70) / 15, -(r.breathingZ ?: 0.0))
            val t = RecoveryScore.CURVE_MIDDLE + slope * RecoveryScore.blend(forScore = r.y)
            for (i in 0..4) { atb[i] += v[i] * t; for (j in 0..4) ata[i][j] += v[i] * v[j] }
        }
        for (i in 0..4) { ata[i][i] += hold[i]; atb[i] += hold[i] * prior[i] }
        val th = solve(ata, atb) ?: return c
        val m = c.copy(recoveryMiddle = th[0].coerceIn(-0.8, 1.5), wHRV = (th[1] / slope).coerceIn(0.05, 1.0), wRHR = (th[2] / slope).coerceIn(0.0, 1.0),
            wSleep = (th[3] / slope).coerceIn(0.1, 1.2), wBreathing = (th[4] / slope).coerceIn(0.0, 1.0))
        val after = err(m)
        return if (after < before - 0.1) m.copy(recoveryPoints = rows.size, recoveryErr = listOf(before, after))
        else c.copy(recoveryErr = listOf(before, before))
    }

    /** The sleep score isn't fitted; this only records how close it reads. */
    private fun sleepError(days: List<WhoopDay>, c: WhoopTuning): WhoopTuning {
        val miss = days.mapNotNull { d ->
            val y = d.sleepPerformance ?: return@mapNotNull null
            val asleep = d.asleepMin ?: return@mapNotNull null
            val need = d.sleepNeedMin?.takeIf { it > 0 } ?: return@mapNotNull null
            val eff = d.efficiency ?: return@mapNotNull null
            val r = d.sleepConsistency ?: return@mapNotNull null
            abs(c.sleepScore(minOf(100.0, asleep / need * 100), r, if (eff <= 1) eff * 100 else eff) - y)
        }
        return if (miss.isEmpty()) c else mean(miss).let { c.copy(sleepPoints = miss.size, sleepErr = listOf(it, it)) }
    }

    private fun fitNeed(days: List<WhoopDay>, naps: List<WhoopNap>, c: WhoopTuning): WhoopTuning {
        val d = days.sortedBy { it.cycleStart.t }
        val bases = d.zipWithNext().mapNotNull { (before, day) ->
            val need = day.sleepNeedMin ?: return@mapNotNull null
            val debt = day.sleepDebtMin ?: return@mapNotNull null
            val onset = day.sleepOnset ?: return@mapNotNull null
            if (day.cycleStart.since(before.cycleStart) >= 36 * 3600) return@mapNotNull null
            val strainPart = before.strain?.let { SleepNeed.strainHours(it) * 60 } ?: 0.0
            val since = before.wakeOnset ?: (onset - 16 * 3600.0)
            need - debt - strainPart + naps.filter { it.onset > since && it.onset < onset }.mapNotNull { it.asleepMin }.sum()
        }
        if (bases.size < 3) return c
        return c.copy(sleepBaseHours = ((Stats.median(bases.takeLast(5))!! / 60).coerceIn(6.0, 10.0) * 60).rounded() / 60, needPoints = bases.size)
    }

    /** Gaussian elimination with partial pivoting. */
    private fun solve(m: Array<DoubleArray>, v: DoubleArray): DoubleArray? {
        val n = v.size
        for (col in 0 until n) {
            val p = (col until n).maxByOrNull { abs(m[it][col]) }!!
            if (abs(m[p][col]) <= 1e-12) return null
            m[col] = m[p].also { m[p] = m[col] }
            v[col] = v[p].also { v[p] = v[col] }
            for (r in col + 1 until n) {
                val f = m[r][col] / m[col][col]
                for (k in col until n) m[r][k] -= f * m[col][k]
                v[r] -= f * v[col]
            }
        }
        val x = DoubleArray(n)
        for (r in n - 1 downTo 0) x[r] = (v[r] - (r + 1 until n).sumOf { m[r][it] * x[it] }) / m[r][r]
        return x
    }
}
