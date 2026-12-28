package com.wateen.shared.health

import com.wateen.shared.band.MotionState
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.exp
import kotlin.math.ln
import kotlinx.serialization.Serializable

// Port of Sleep.swift (which explains every constant).

enum class SleepStage(val raw: Int) {
    AWAKE(0), LIGHT(1), DEEP(2), REM(3);
    companion object { fun of(raw: Int): SleepStage? = entries.firstOrNull { it.raw == raw } }
}

@Serializable
data class SleepNight(
    val inBed: Moment,
    val outOfBed: Moment,
    /** One per 30 seconds from [inBed]. */
    val stages: List<SleepStage>,
    val asleepMinutes: Double,
    val efficiency: Double,
    val latencyMinutes: Double,
    val wakeups: Int,
    val minutes: Map<SleepStage, Double>,
    val rmssd: Double?,
    val restingHR: Double?,
    /** The middle value of the night (see [SleepAnalyzer.skinTemp]). */
    val skinTemp: Double?,
    /** null when Wateen measured it, "whoop" from an export. */
    val source: String? = null,
    val liveOnly: Boolean? = null,
    val coverage: Double? = null,
    val hrvCoverage: Double? = null,
    val respiratoryRate: Double? = null,
    val effortHR: Double? = null,
    /** The night's average, which [skinTemp] was before: kept, and the mark that it is now the middle value. */
    val skinTempMean: Double? = null,
) {
    val fellAsleep: Moment get() = inBed + latencyMinutes * 60
    val isImported: Boolean get() = source != null
    val effortRestHR: Double? get() = restingHR
    /** Too little data to score. */
    val lowQuality: Boolean get() = (coverage ?: 1.0) < 0.7 || (hrvCoverage ?: 1.0) < 0.25
    val asNap: Nap get() = Nap(fellAsleep, fellAsleep + asleepMinutes * 60)
}

object SleepAnalyzer {
    const val MOVEMENT_THRESHOLD = 0.03
    const val BREATHING_LEVEL = 0.5
    private const val EPOCHS_PER_MINUTE = 2.0

    fun analyze(epochs: List<Epoch>, minHours: Double = 3.0): SleepNight? {
        val e = epochs.sortedBy { it.start.t }
        if (e.size < (minHours * 120).toInt()) return null
        val hrs = e.mapNotNull { it.bpm }
        val medianHR = Stats.percentile(hrs, 50.0) ?: return null

        fun still(x: Epoch): Boolean = when {
            x.motion != null -> x.motion == MotionState.SLEEP || x.motion == MotionState.STILL
            x.movement != null -> x.movement < MOVEMENT_THRESHOLD
            else -> x.steps == 0
        }
        val liveOnly = e.none { it.motion != null || it.movement != null }
        val threshold = if (liveOnly) Stats.percentile(hrs, 60.0) ?: medianHR else medianHR + 2
        fun sleepy(x: Epoch) = still(x) && (x.bpm ?: medianHR) <= threshold
        // The band's "up" flag with a still wrist and a sleeping heart rate keeps a run going.
        fun bridges(x: Epoch) = x.motion == MotionState.UP && x.movement != null && x.movement < MOVEMENT_THRESHOLD &&
            (x.bpm ?: medianHR) <= threshold

        // Longest run of sleepy epochs, bridging gaps up to 20 minutes.
        var best: IntRange? = null
        var runStart = -1
        var gap = 0
        var lastSleepy = -1
        var bridged = false
        var sleepyAfter = 0
        fun close() {
            val b = best
            if (b == null || lastSleepy - runStart > b.last - b.first) best = runStart..lastSleepy
        }
        for (i in e.indices) {
            if (i > 0 && e[i].start.since(e[i - 1].start) > 20 * 60 && runStart >= 0 && lastSleepy >= runStart) {
                close(); runStart = -1; gap = 0; bridged = false
            }
            if (sleepy(e[i])) {
                if (runStart < 0) runStart = i
                gap = 0
                if (bridged) {
                    sleepyAfter += 1
                    if (sleepyAfter >= 20) { bridged = false; lastSleepy = i }
                } else lastSleepy = i
            } else if (runStart >= 0 && bridges(e[i])) {
                gap = 0
                if (!bridged) { bridged = true; sleepyAfter = 0 }
            } else if (runStart >= 0) {
                gap += 1
                if (gap > 40) { close(); runStart = -1; gap = 0; bridged = false }
            }
        }
        if (runStart >= 0 && lastSleepy >= runStart) close()
        val period = best ?: return null
        if ((period.last - period.first + 1) / 120.0 < minHours) return null
        // A night's first sleep, cut off from the rest by a short wake-up, belongs to it. Not from
        // heart rate alone: a quiet evening reads as sleep there.
        val early = if (minHours >= 3 && !liveOnly) firstSleep(e, period.first)?.let { period.first - it } ?: 0 else 0
        var night = e.subList(period.first - early, period.last + 1)
        val earlyMedian = Stats.percentile(night.take(early).mapNotNull { it.bpm }, 50.0)

        val nightHR = night.mapNotNull { it.bpm }
        val p30 = Stats.percentile(nightHR, 30.0) ?: medianHR
        val nightMedian = Stats.percentile(nightHR, 50.0) ?: medianHR
        val epochRMSSD = night.map { HRV.rmssd(it.rr) }
        val rmssdMedian = Stats.percentile(epochRMSSD.filterNotNull(), 50.0)
        val smoothHR = around(night) { w -> Stats.mean(w.mapNotNull { it.bpm }) ?: nightMedian }
        val deepEarly = Stats.percentile(smoothHR, 40.0) ?: p30
        val deepLate = Stats.percentile(smoothHR, 30.0) ?: p30
        val smoothLn = around(epochRMSSD, ::meanLn)
        val vagalCut = Stats.percentile(smoothLn.filterNotNull(), 60.0)
        val calmCut = Stats.percentile(smoothHR, 50.0) ?: nightMedian

        var stages: MutableList<SleepStage> = night.indices.mapTo(ArrayList(night.size)) { i ->
            val x = night[i]
            val hr = x.bpm ?: nightMedian
            if (!(still(x) || bridges(x)) || hr > ((if (i < early) earlyMedian else null) ?: nightMedian) + 10) return@mapTo SleepStage.AWAKE
            val swing = Stats.sd(window(night, i).mapNotNull { it.bpm }) ?: 0.0
            val v = smoothLn[i]
            if (v != null && vagalCut != null) {
                if (v >= vagalCut && smoothHR[i] < calmCut) return@mapTo SleepStage.DEEP
            } else {
                val r = epochRMSSD[i]
                val lowHRV = r != null && rmssdMedian != null && r < 0.6 * rmssdMedian
                val cut = if (i.toDouble() / night.size < 0.6) deepEarly else deepLate
                if (smoothHR[i] < cut && swing < 6 && !lowHRV) return@mapTo SleepStage.DEEP
            }
            if (hr > nightMedian && swing >= 1.5 && i > 120) SleepStage.REM else SleepStage.LIGHT
        }
        for (i in 1 until maxOf(1, stages.size - 1)) {
            if (stages[i - 1] == stages[i + 1] && stages[i] != stages[i - 1]) stages[i] = stages[i - 1]
        }
        // The night ends at the last real wake-up and starts 5 minutes before the first 10 minutes of sleep.
        val end = lastWakeUp(stages)
        if (end < stages.size) { stages = stages.subList(0, end); night = night.subList(0, end) }
        val first = stages.indices.firstOrNull { i -> i + 20 <= stages.size && (i until i + 20).all { stages[it] != SleepStage.AWAKE } }
        if (first != null && first > 10) {
            stages = stages.subList(first - 10, stages.size); night = night.subList(first - 10, night.size)
        }

        val asleep = stages.count { it != SleepStage.AWAKE }
        val onset = stages.indices.firstOrNull { i -> (i until minOf(stages.size, i + 20)).all { stages[it] != SleepStage.AWAKE } } ?: 0
        var wakeups = 0
        var run = 0
        for (k in onset until stages.size) {
            if (stages[k] == SleepStage.AWAKE) run += 1 else { if (run >= 1) wakeups += 1; run = 0 }
        }
        val shown = whoopSplit(night, stages)

        fun calmSleep(i: Int) = stages[i] == SleepStage.LIGHT || stages[i] == SleepStage.DEEP
        // The night's HRV: RMSSD of each 5-minute stretch of light or deep sleep, averaged on the log scale.
        val windowLn = mutableListOf<Double>()
        var w = 0
        while (w + 10 <= night.size) {
            val idx = (w until w + 10).filter(::calmSleep)
            if (idx.size >= 8) HRV.rmssd(idx.flatMap { night[it].rr })?.let { if (it > 0) windowLn += ln(it) }
            w += 10
        }
        val rmssd = if (windowLn.size >= 3) exp(Stats.mean(windowLn)!!)
        else HRV.rmssd(night.indices.filter(::calmSleep).flatMap { night[it].rr })

        val inBed = night.first().start
        val outOfBed = night.last().start + Epoch.LENGTH
        val expected = maxOf(1.0, outOfBed.since(inBed) / Epoch.LENGTH)
        val sleepEpochs = night.indices.filter { stages[it] != SleepStage.AWAKE }
        val rrShare = if (sleepEpochs.isEmpty() || night.none { it.rr.isNotEmpty() }) null
        else sleepEpochs.count { night[it].rr.size >= 10 }.toDouble() / sleepEpochs.size

        return SleepNight(
            inBed = inBed, outOfBed = outOfBed, stages = shown, asleepMinutes = asleep / EPOCHS_PER_MINUTE,
            efficiency = asleep.toDouble() / stages.size, latencyMinutes = onset / EPOCHS_PER_MINUTE, wakeups = wakeups,
            minutes = SleepStage.entries.associateWith { s -> shown.count { it == s } / EPOCHS_PER_MINUTE },
            rmssd = rmssd, restingHR = restingInSleep(night, stages), skinTemp = skinTemp(night), skinTempMean = Stats.mean(night.mapNotNull { it.skinTemp }),
            liveOnly = if (liveOnly) true else null,
            coverage = minOf(1.0, night.count { Wear.onWrist(it) } / expected), hrvCoverage = rrShare,
            respiratoryRate = respiratoryRate(night, stages),
        )
    }

    /** WHOOP's skin temperature: the middle value of the night. */
    fun skinTemp(night: List<Epoch>): Double? = Stats.percentile(night.mapNotNull { it.skinTemp }, 50.0)

    /**
     * A night saved with the average, moved to the middle value from its own records. null when it
     * is already done, isn't the band's, or less than half of its records are there.
     */
    fun middleSkinTemp(n: SleepNight, epochs: List<Epoch>): SleepNight? {
        if (n.isImported || n.skinTempMean != null || n.skinTemp == null) return null
        val night = epochs.filter { it.start >= n.inBed && it.start < n.outOfBed && it.skinTemp != null }
        if (night.size < n.outOfBed.since(n.inBed) / Epoch.LENGTH / 2) return null
        return n.copy(skinTemp = skinTemp(night), skinTempMean = n.skinTemp)
    }

    /** Median heart rate asleep; short nights fall back to deep sleep, then the calmest third of 5-minute stretches. */
    private fun restingInSleep(night: List<Epoch>, stages: List<SleepStage>): Double? {
        val asleepHR = night.indices.map { if (stages[it] == SleepStage.AWAKE) null else night[it].bpm }
        val known = asleepHR.filterNotNull()
        if (known.size >= 120) return Stats.percentile(known, 50.0)
        val deepHR = night.indices.mapNotNull { if (stages[it] == SleepStage.DEEP) night[it].bpm else null }
        if (deepHR.size >= 20) {
            val end = stages.lastIndexOf(SleepStage.DEEP)
            var i = end
            while (i > 0 && stages[i - 1] == SleepStage.DEEP) i -= 1
            val lastDeep = if (end - i + 1 >= 10) night.subList(i, end + 1).mapNotNull { it.bpm } else emptyList()
            return Stats.mean(deepHR + lastDeep)
        }
        val windows = asleepHR.windowed(10).map { it.filterNotNull() }.filter { it.size >= 8 }.map { Stats.mean(it)!! }
        return if (windows.isEmpty()) null else Stats.mean(windows.sorted().take(maxOf(1, windows.size / 3)))
    }

    /** Where the sleep just before [i] began: 45+ minutes of it, over no more than 20 minutes earlier. */
    private fun firstSleep(e: List<Epoch>, i: Int): Int? {
        val from = maxOf(0, i - 480)
        if (i - from < 90) return null
        val part = e.subList(from, i)
        val n = analyze(part, minHours = 0.5) ?: return null
        if (n.asleepMinutes < 45 || e[i].start.since(n.outOfBed) > 20 * 60) return null
        val end = part.indexOfFirst { it.start >= n.outOfBed }
        if (end >= 0 && part.size - end > 40) return null
        return part.indexOfFirst { it.start >= n.inBed }.takeIf { it >= 0 }?.plus(from)
    }

    /** A saved night whose first sleep was cut off, whole again from its records ([epochs] from 5 hours before it). */
    fun rejoined(n: SleepNight, epochs: List<Epoch>): SleepNight? = analyze(epochs)?.takeIf {
        !n.isImported && it.inBed <= n.inBed - 45 * 60.0 && kotlin.math.abs(it.outOfBed.since(n.outOfBed)) <= 10 * 60 && it.asleepMinutes > n.asleepMinutes
    }

    private fun <T> window(x: List<T>, i: Int): List<T> = x.subList(maxOf(0, i - 5), minOf(x.size - 1, i + 5) + 1)
    private inline fun <T, R> around(x: List<T>, f: (List<T>) -> R): List<R> = x.indices.map { f(window(x, it)) }
    private fun meanLn(x: List<Double?>): Double? = Stats.mean(x.filterNotNull().filter { it > 0 }.map { ln(it) })

    /** Deep and REM minutes in WHOOP's proportions for this length of sleep, placed on the band's signal. */
    internal fun whoopSplit(night: List<Epoch>, stages: List<SleepStage>): List<SleepStage> {
        val n = night.size
        val asleep = stages.indices.filter { stages[it] != SleepStage.AWAKE }
        if (asleep.size < 20) return stages.toList()
        val a = asleep.size / EPOCHS_PER_MINUTE
        val deepN = (EPOCHS_PER_MINUTE * minOf(a, maxOf(0.0, 47 + 0.235 * a))).roundedInt()
        val remN = (EPOCHS_PER_MINUTE * minOf(a - deepN / EPOCHS_PER_MINUTE, maxOf(0.0, -28 + 0.319 * a))).roundedInt()
        val usual = Stats.percentile(night.mapNotNull { it.bpm }, 50.0) ?: 60.0
        val windows = around(night) { w -> w.mapNotNull { it.bpm } }
        val smoothHR = windows.map { Stats.mean(it) ?: usual }
        val swing = windows.map { Stats.sd(it) ?: 0.0 }
        val smoothLn = around(night.map { HRV.rmssd(it.rr) }, ::meanLn)
        fun zScore(pop: List<Double>): (Double) -> Double {
            val m = Stats.mean(pop) ?: 0.0
            val sd = maxOf(1e-6, Stats.sd(pop) ?: 1.0)
            return { (it - m) / sd }
        }
        val zHR = zScore(asleep.map { smoothHR[it] })
        val lnPop = asleep.mapNotNull { smoothLn[it] }
        val zLn = zScore(lnPop)
        val zBeat = zScore(asleep.map { night[it].bpm ?: usual })
        val zSwing = zScore(asleep.map { swing[it] })
        fun deepScore(i: Int): Double {
            val v = -zHR(smoothHR[i]) - i.toDouble() / n
            val l = smoothLn[i]
            return if (lnPop.size > 10 && l != null) v + zLn(l) else v
        }
        fun remScore(i: Int): Double =
            zBeat(night[i].bpm ?: usual) + zSwing(swing[i]) + i.toDouble() / n - (if (i <= 120) 3 else 0)

        val out = stages.mapTo(ArrayList(n)) { if (it == SleepStage.AWAKE) SleepStage.AWAKE else SleepStage.LIGHT }
        asleep.sortedByDescending(::deepScore).take(deepN).forEach { out[it] = SleepStage.DEEP }
        asleep.filter { out[it] == SleepStage.LIGHT }.sortedByDescending(::remScore).take(remN).forEach { out[it] = SleepStage.REM }
        for (i in 1 until maxOf(1, n - 1)) {
            if (out[i - 1] == out[i + 1] && out[i] != out[i - 1] && out[i] != SleepStage.AWAKE && out[i - 1] != SleepStage.AWAKE) out[i] = out[i - 1]
        }
        return out
    }

    /** Breaths per minute asleep, from breathing's rhythm in the beat-to-beat intervals. */
    fun respiratoryRate(night: List<Epoch>, stages: List<SleepStage>): Double? {
        val asleep = night.zip(stages).filter { it.second != SleepStage.AWAKE }.map { it.first }
        val rates = mutableListOf<Double>()
        var k = 0
        while (k + 10 <= asleep.size) {
            breaths(HRV.clean(asleep.subList(k, k + 10).flatMap { it.rr }))?.let { rates += it }
            k += 10
        }
        return Stats.percentile(rates, 50.0)?.let { it - BREATHING_LEVEL }
    }

    fun breaths(rr: List<Double>): Double? {
        if (rr.size < 120) return null
        val d = (2 until rr.size - 2).map { i -> rr[i] - (rr[i - 2] + rr[i - 1] + rr[i] + rr[i + 1] + rr[i + 2]) / 5 }
        val count = (1 until d.size - 1).count { d[it] > d[it - 1] && d[it] >= d[it + 1] && d[it] > 3 }
        val r = count / maxOf(0.1, rr.sum() / 60000)
        return if (r in 6.0..30.0) r else null
    }

    /** Where the night ends: before the last long awake stretch when little sleep follows it. */
    internal fun lastWakeUp(stages: List<SleepStage>, tail: Int = 40, awake: Int = 30): Int {
        var end = stages.size
        while (end > 0) {
            var i = end
            var from = -1
            var to = -1
            while (i > 0) {
                if (stages[i - 1] != SleepStage.AWAKE) { i -= 1; continue }
                var k = i
                while (k > 0 && stages[k - 1] == SleepStage.AWAKE) k -= 1
                if (i - k >= awake) { from = k; to = i; break }
                i = k
            }
            if (from <= 0 || end - to >= tail) break
            end = from
        }
        return end
    }

    /** A saved night's epochs matched to its stages by time. */
    internal fun matched(n: SleepNight, epochs: List<Epoch>): List<Pair<Epoch, SleepStage>> {
        val byStart = HashMap<Double, Epoch>()
        for (e in epochs) if (e.start.t !in byStart) byStart[e.start.t] = e
        return n.stages.mapIndexedNotNull { i, s -> byStart[n.inBed.t + i * Epoch.LENGTH]?.let { it to s } }
    }
    fun respiratoryRate(of: SleepNight, epochs: List<Epoch>): Double? =
        matched(of, epochs).let { p -> respiratoryRate(p.map { it.first }, p.map { it.second }) }
    fun restingHR(of: SleepNight, epochs: List<Epoch>): Double? =
        matched(of, epochs).let { p -> restingHR(p.map { it.first }, p.map { it.second }) }
    fun restingHR(night: List<Epoch>, stages: List<SleepStage>): Double? {
        val hr = night.zip(stages).mapNotNull { (e, s) -> if (s == SleepStage.AWAKE) null else e.bpm }.filter { it in 30.0..220.0 }
        return if (hr.size < 20) null else Stats.median(hr)
    }
}
