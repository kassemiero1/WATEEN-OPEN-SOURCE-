package com.wateen.shared.bakeoff

import com.wateen.shared.health.Epoch
import com.wateen.shared.health.SleepStage
import com.wateen.shared.health.Stats
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.sqrt

// Port of Sweep.swift: the big batch of published settings, scored with the rest. Ids stay stable.

private fun String.capitalizedFirst() = replaceFirstChar { it.uppercaseChar() }

internal fun hrvSweep(): List<Method<NightFn>> = buildList {
    fun combine(v: List<Double>, c: HRVMethods.Combine): Double? = if (v.isEmpty()) null else when (c) {
        HRVMethods.Combine.MEAN -> Stats.mean(v)
        HRVMethods.Combine.MEDIAN -> BK.median(v)
        HRVMethods.Combine.LN -> Stats.mean(v.filter { it > 0 }.map { ln(it) })?.let { exp(it) }
        HRVMethods.Combine.TRIMMED -> v.sorted().let { s -> val k = (s.size * 0.1).toInt(); Stats.mean(s.subList(k, s.size - k)) }
    }
    for (s in HRVMethods.Scope.entries) {
        for (w in listOf(60, 180, 300)) for (c in HRVMethods.Combine.entries) add(Method("hrv.sweep.${s.key}.$w.${c.key}",
            "${s.title.capitalizedFirst()}, ${w / 60}-min ${c.title}", "1",
            "RMSSD per ${w / 60}-minute window over ${s.title}, Malik 20 % filter, windows combined by ${c.note}.") { n ->
            combine(BK.windows(n.scoped(s), w.toDouble()).mapNotNull { BK.rmssd(BK.malik(BK.beats(it)), maxOf(5, w / 12)) }, c)
        })
        add(Method("hrv.sweep.${s.key}.pooled", "${s.title.capitalizedFirst()}, pooled", "1", "One RMSSD over every clean beat in ${s.title}, Malik 20 % filter.") { BK.rmssd(BK.malik(BK.beats(it.scoped(s))), 50) })
    }
    fun steps(rr: List<Double>, pct: Double): List<Double> {
        val out = ArrayList<Double>(rr.size)
        for (x in rr) { if (x !in 300.0..2000.0) continue; val l = out.lastOrNull(); if (l != null && abs(x - l) / l > pct) continue; out += x }
        return out
    }
    fun five(n: Slept, clean: (List<Double>) -> List<Double>) = Stats.mean(BK.windows(n.scoped(HRVMethods.Scope.SLEEP), 300.0).mapNotNull { BK.rmssd(clean(BK.beats(it)), 19) })
    for ((pct, label) in listOf(0.10 to "10", 0.15 to "15", 0.25 to "25", 0.30 to "30")) {
        add(Method("hrv.sweep.malik$label", "All sleep, 5-min, Malik $label %", "1", "Mean of 5-min RMSSDs over sleep with a $label % local-median artefact filter.") { n -> five(n) { BK.malik(it, pct) } })
        add(Method("hrv.sweep.step$label", "All sleep, 5-min, step $label %", "1", "Mean of 5-min RMSSDs over sleep, dropping beats more than $label % from the previous beat.") { n -> five(n) { steps(it, pct) } })
    }
    add(Method("hrv.sweep.lowesthr", "At lowest heart rate", "1", "RMSSD of the 5 minutes around the night's lowest heart rate.") { n ->
        val ep = n.scoped(HRVMethods.Scope.SLEEP)
        if (ep.size < 10) return@Method null
        var best = 0
        var low = Double.POSITIVE_INFINITY
        for (i in 0..ep.size - 10) Stats.mean(ep.subList(i, i + 10).mapNotNull { it.bpm })?.let { if (it < low) { low = it; best = i } }
        BK.rmssd(BK.malik(BK.beats(ep.subList(best, best + 10))), 19)
    })
    add(Method("hrv.sweep.waking", "Waking 5 minutes", "1", "RMSSD of the last 5 minutes before waking, like a morning HRV check.") { BK.rmssd(BK.malik(BK.beats(it.scoped(HRVMethods.Scope.SLEEP).takeLast(10))), 19) })
}

internal fun rhrSweep(): List<Method<NightFn>> = buildList {
    for (m in listOf(1, 2, 3, 10, 15, 20, 60)) add(Method("rhr.sweep.low$m", "Lowest $m-min mean", "1", "Lowest rolling $m-minute mean heart rate while asleep.") { n ->
        RHRMethods.lowestRolling(n.pairs.map { (e, s) -> if (s == SleepStage.AWAKE) null else e.bpm }, 2 * m, maxOf(1, 2 * m * 8 / 10)) })
    for (p in listOf(1, 5, 10, 20)) add(Method("rhr.sweep.p$p", "${p}th percentile", "1", "The ${p}th percentile of sleep heart rate, a floor that ignores single dips.") { n -> Stats.percentile(n.asleep.mapNotNull { it.bpm }, p.toDouble()) })
    fun hr(n: Slept, keep: (SleepStage) -> Boolean) = n.pairs.filter { keep(it.second) }.mapNotNull { it.first.bpm }
    add(Method("rhr.sweep.deep", "Deep sleep mean", "1", "Deep sleep mean of heart rate.") { n -> Stats.mean(hr(n) { it == SleepStage.DEEP }) })
    add(Method("rhr.sweep.nonrem", "Light + deep mean", "1", "Light + deep mean of heart rate.") { n -> Stats.mean(hr(n) { it == SleepStage.LIGHT || it == SleepStage.DEEP }) })
    add(Method("rhr.sweep.sleepmedian", "Sleep median", "1", "Sleep median of heart rate.") { n -> BK.median(hr(n) { it != SleepStage.AWAKE }) })
    add(Method("rhr.sweep.last3h", "Last 3 h mean", "1", "Mean sleep heart rate over the last 3 hours before waking.") { n -> Stats.mean(n.asleep.filter { it.start >= n.night.outOfBed - 3 * 3600.0 }.mapNotNull { it.bpm }) })
    add(Method("rhr.sweep.lastdeep", "Last deep sleep mean", "1", "Mean heart rate in the night's last deep-sleep stretch.") { n ->
        val j = n.pairs.indexOfLast { it.second == SleepStage.DEEP }
        if (j < 0) return@Method null
        var i = j
        while (i > 0 && n.pairs[i - 1].second == SleepStage.DEEP) i--
        Stats.mean(n.pairs.subList(i, j + 1).mapNotNull { it.first.bpm })
    })
}

/** Cole-Kripke (1992) style: movement weighted over four minutes before and two after. */
internal fun coleKripke(e: List<Epoch>, scale: Double): IntRange? {
    val mins = e.indices.groupBy { floor(e[it].start.t / 60).toLong() }.entries.sortedBy { it.key }.map { it.value }
    val act = mins.map { m -> m.sumOf { e[it].movement ?: if (SleepMethods.still(e[it])) 0.0 else 0.05 } * scale }
    val w = listOf(106.0, 54.0, 58.0, 76.0, 230.0, 74.0, 67.0)
    val sleep = mins.indices.map { i -> var d = 0.0; w.forEachIndexed { j, x -> act.getOrNull(i + j - 4)?.let { d += x * it } }; 0.001 * d < 1 }
    // Joined across wake gaps of 10 minutes or less; the longest counts.
    val runs = mutableListOf<IntRange>()
    var i = 0
    while (i < sleep.size) {
        if (!sleep[i]) { i++; continue }
        var j = i
        while (j < sleep.size && sleep[j]) j++
        val last = runs.lastOrNull()
        if (last != null && i - (last.last + 1) <= 10) runs[runs.size - 1] = last.first until j else runs += i until j
        i = j
    }
    val b = runs.maxByOrNull { it.last - it.first } ?: return null
    return if (b.last - b.first + 1 < 60) null else mins[b.first].min()..mins[b.last].max()
}

internal fun recoverySweep(): List<Method<RecoveryFn>> = buildList {
    class W(val id: String, val name: String, val h: Double, val r: Double, val s: Double, val t: Double)
    for (w in listOf(W("hrv", "HRV only", 1.0, 0.0, 0.0, 0.0), W("hrvrhr", "HRV + resting HR", 0.7, 0.3, 0.0, 0.0), W("full", "HRV, resting HR, sleep", 0.55, 0.25, 0.20, 0.0),
        W("temp", "HRV, resting HR, sleep, temp", 0.5, 0.2, 0.2, 0.1), W("hrvheavy", "HRV-heavy blend", 0.75, 0.15, 0.10, 0.0)))
        for (days in listOf(7, 14, 30, 60)) for (robust in listOf(false, true)) for (cdf in listOf(false, true)) add(Method(
            "rec.sweep.${w.id}.${days}d.${if (robust) "robust" else "sd"}.${if (cdf) "cdf" else "linear"}", "${w.name}, $days d, ${if (robust) "robust" else "SD"}, ${if (cdf) "cdf" else "linear"}", "1",
            "${w.name}; last $days nights as baseline; z from ${if (robust) "median and MAD" else "mean and SD"} on ln HRV; mapped ${if (cdf) "by the normal curve (100 × Φ(z))" else "linearly (55 + 20 z)"}.") { t, h, need ->
            val hist = h.takeLast(days)
            if (hist.size < minOf(days, 4)) return@Method null
            fun z(x: Double, v: List<Double>, floor: Double): Double =
                if (robust) (x - BK.median(v)!!) / maxOf(BK.mad(v)!!, floor) else (x - Stats.mean(v)!!) / maxOf(Stats.sd(v)!!, floor)
            val sleep = ((t.asleepHours / need - 0.85) / 0.15).coerceIn(-2.0, 1.0)
            val temps = hist.mapNotNull { it.skinTemp }
            val tz = if (w.t > 0 && t.skinTemp != null && temps.size >= 4) -abs(t.skinTemp - Stats.mean(temps)!!) / 0.3 else 0.0
            val s = w.h * z(ln(t.hrv), hist.map { ln(it.hrv) }, 0.05) - w.r * z(t.restingHR, hist.map { it.restingHR }, 1.0) + w.s * sleep + w.t * tz
            (if (cdf) 100 * phi(s) else 55 + 20 * s).coerceIn(1.0, 99.0)
        })
}

/** The normal curve's share below [z]. */
internal fun phi(z: Double): Double = 0.5 * (1 + erf(z / sqrt(2.0)))
/** erf by its series near zero and a continued fraction further out, to about 1e-14. */
internal fun erf(x: Double): Double {
    val a = abs(x)
    if (a > 6) return if (x > 0) 1.0 else -1.0
    val v = if (a < 2.5) {
        var term = a
        var sum = a
        var n = 0
        while (abs(term) > 1e-17 * sum && n < 200) { n++; term *= -a * a / n; sum += term / (2 * n + 1) }
        2 / sqrt(kotlin.math.PI) * sum
    } else {
        var f = a
        for (k in 80 downTo 1) f = a + k / 2.0 / f
        1 - exp(-a * a) / (sqrt(kotlin.math.PI) * f)
    }
    return if (x < 0) -v else v
}

internal fun strainSweep(): List<Method<StrainFn>> = buildList {
    fun trimp(e: Worn, rest: Double, max: Double, female: Boolean): Double? {
        val x = e.reserve(rest, max)
        val (a, b) = if (female) 0.86 to 1.67 else 0.64 to 1.92
        return if (x.size < 10) null else x.sumOf { it * a * exp(b * it) }
    }
    for ((id, name, max) in listOf<Triple<String, String, (Int) -> Double>>(Triple("tanaka", "Tanaka") { 208 - 0.7 * it }, Triple("fox", "Fox 220 − age") { 220.0 - it },
        Triple("gellish", "Gellish") { 207 - 0.7 * it }, Triple("nes", "Nes") { 211 - 0.64 * it })) {
        for (k in listOf(150, 200, 300, 400)) add(Method("strain.sweep.banister.$id.$k", "Banister, $name, scale $k", "1", "Banister TRIMP per minute with HR max by $name; 21 × (1 − e^(−TRIMP/$k)).") { e, r, a, f ->
            trimp(e, r, max(a), f)?.let { 21 * (1 - exp(-it / k)) } })
        for (big in listOf(1000, 3000)) add(Method("strain.sweep.banisterlog.$id.$big", "Banister log, $name, $big", "1", "Banister TRIMP with HR max by $name; 21 × ln(TRIMP + 1) / ln($big).") { e, r, a, f ->
            trimp(e, r, max(a), f)?.let { minOf(21.0, 21 * ln(it + 1) / ln(big.toDouble())) } })
    }
    fun zoned(e: Worn, age: Int, top: Double, weight: (Double) -> Double): Double? {
        val pct = e.minuteHR.map { it / BK.tanaka(age) }
        return if (pct.size < 10) null else minOf(21.0, 21 * ln(pct.sumOf(weight) + 1) / ln(top))
    }
    add(Method("strain.sweep.edwardsmax", "Edwards on % HR max", "1", "Edwards 1993 zones (50-60 … 90-100 % of HR max weigh 1-5) × minutes; 21 × ln(TRIMP+1)/ln 7201.") { e, _, a, _ ->
        zoned(e, a, 7201.0) { if (it < 0.5) 0.0 else minOf(5.0, floor((it - 0.5) / 0.1) + 1) } })
    add(Method("strain.sweep.lucia", "Lucia 3-zone", "1", "Lucia 2003 TRIMP: minutes below / between / above about 70 % and 85 % of HR max weigh 1, 2, 3 (only minutes above 50 %); 21 × ln(TRIMP+1)/ln 4321.") { e, _, a, _ ->
        zoned(e, a, 4321.0) { if (it < 0.5) 0.0 else if (it < 0.7) 1.0 else if (it < 0.85) 2.0 else 3.0 } })
}

internal fun respSweep(): List<Method<NightFn>> = buildList {
    fun rsa(n: Slept, window: Int, width: Int, calmOnly: Boolean, combine: (List<Double>) -> Double?): Double? =
        combine(BK.windows(if (calmOnly) n.scoped(HRVMethods.Scope.NON_REM) else n.asleep, window.toDouble()).mapNotNull { w ->
            val rr = BK.malik(BK.beats(w))
            if (rr.size < (window / 2.5).toInt() || rr.size <= width) return@mapNotNull null
            val d = RespMethods.detrended(rr, width)
            val count = (1 until maxOf(1, d.size - 1)).count { d[it] > d[it - 1] && d[it] >= d[it + 1] && d[it] > 2 }
            (count / maxOf(0.1, rr.sum() / 60000)).takeIf { it in 6.0..30.0 }
        })
    for (w in listOf(120, 600)) for (k in listOf(5, 9)) add(Method("resp.sweep.$w.$k", "Peaks, ${w / 60}-min, $k-beat", "1", "RSA peaks per ${w / 60}-minute window with a $k-beat detrend; median of windows.") { rsa(it, w, k, false, BK::median) })
    add(Method("resp.sweep.nonrem", "Peaks, light + deep only", "1", "RSA peaks over light and deep sleep only, where breathing is steadiest.") { rsa(it, 300, 7, true, BK::median) })
    add(Method("resp.sweep.mean", "Peaks, mean of windows", "1", "RSA peaks per 5-minute window, mean instead of median.") { rsa(it, 300, 7, false, Stats::mean) })
}

internal fun tempSweep(): List<Method<NightFn>> = listOf(
    Method("temp.sweep.median", "Sleep median", "1", "Median skin temperature while asleep.") { n -> BK.median(TempMethods.temps(n) { _, s -> s != SleepStage.AWAKE }) },
    Method("temp.sweep.p90", "90th percentile", "1", "Upper skin temperature while asleep (the warm plateau).") { n -> Stats.percentile(TempMethods.temps(n) { _, s -> s != SleepStage.AWAKE }, 90.0) },
    Method("temp.sweep.last3h", "Last 3 h", "1", "Mean over the last 3 hours of sleep.") { n -> Stats.mean(TempMethods.temps(n) { e, s -> s != SleepStage.AWAKE && e.start >= n.night.outOfBed - 3 * 3600.0 }) },
    Method("temp.sweep.deep", "Deep sleep", "1", "Mean over deep sleep.") { n -> Stats.mean(TempMethods.temps(n) { _, s -> s == SleepStage.DEEP }) },
)

internal fun calorieSweep(): List<Method<CalorieFn>> = buildList {
    /** Harris-Benedict (Roza and Shizgal 1984), kcal a day. */
    fun harris(p: BakeoffProfile): Double? {
        val w = p.weightKg ?: return null
        val h = p.heightCm ?: return null
        return if (p.female) 447.593 + 9.247 * w + 3.098 * h - 4.330 * p.age else 88.362 + 13.397 * w + 4.799 * h - 5.677 * p.age
    }
    for ((id, name) in listOf("mifflin" to "Mifflin", "harris" to "Harris-Benedict")) for (from in listOf(0.20, 0.25, 0.35, 0.50)) {
        val pct = (from * 100).toInt()
        add(Method("kcal.sweep.$id.$pct", "Keytel from $pct %, $name", "1", "Resting burn from $name; minutes at $pct %+ of heart-rate reserve use Keytel 2005.") { e, m, r, p ->
            CalorieMethods.total(e, m, r, p, if (id == "mifflin") p.bmr else harris(p), from) })
    }
    for (s in listOf(0.8, 1.2)) add(Method("kcal.sweep.scale${(s * 100).roundedInt()}", "Keytel ×$s", "1", "Keytel from 30 % with active calories scaled by $s.") { e, m, r, p -> CalorieMethods.total(e, m, r, p, p.bmr, 0.30, s) })
}
