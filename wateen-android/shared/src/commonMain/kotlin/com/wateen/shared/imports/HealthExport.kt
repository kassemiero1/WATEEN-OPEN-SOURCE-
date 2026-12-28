package com.wateen.shared.imports

import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.SleepStage
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.floor
import kotlinx.serialization.Serializable

// The iPhone Health app's own export, export.xml (AppleHealthExport.swift). Read piece by piece: it can be over a gigabyte.
// Apple's HRV is SDNN, not RMSSD, so it is kept apart and never sets Wateen's baseline.

@Serializable
data class HealthExportDay(val day: Moment, val steps: Double? = null, val activeKcal: Double? = null, val restingHR: Double? = null, val sdnn: Double? = null, val weightKg: Double? = null)

@Serializable
data class HealthExport(val nights: List<SleepNight>, val days: List<HealthExportDay>, val recordsRead: Int) {
    val first get() = days.minOfOrNull { it.day.t }?.let(::Moment)
    val last get() = days.maxOfOrNull { it.day.t }?.let(::Moment)

    class NotHealthExport : Exception()
    internal class Sample(val start: Double, val end: Double, val value: String, val source: String)

    /** One night's samples from each source; the one that saw the most sleep is used. */
    private class Reader(private val cal: Cal) {
        var seen = false; var count = 0
        private val sleep = ArrayList<Sample>()
        private val steps = HashMap<Double, HashMap<String, Double>>(); private val kcal = HashMap<Double, HashMap<String, Double>>()
        private val resting = HashMap<Double, MutableList<Double>>(); private val sdnn = HashMap<Double, MutableList<Double>>(); private val weight = HashMap<Double, Double>()
        // Clocks only change on a quarter of an hour, so each quarter is looked up once.
        private val quarters = HashMap<Long, Double>()
        private fun day(t: Double) = quarters.getOrPut(floor(t / 900).toLong()) { cal.startOfDay(Moment(t)).t }

        fun tag(text: String) {
            if (text.startsWith("HealthData")) { seen = true; return }
            if (!text.startsWith("Record ") && !text.startsWith("Record\n")) return
            val type = attribute(text, "type") ?: return
            if (type !in KEPT) return
            val s = time(attribute(text, "startDate")) ?: return; val e = time(attribute(text, "endDate")) ?: return
            count++
            val source = attribute(text, "sourceName") ?: "?"; val word = attribute(text, "value") ?: ""; val unit = attribute(text, "unit"); val v = word.toDoubleOrNull()
            val d = day(s)
            when (type) {
                SLEEP -> sleep += Sample(s, e, word, source)
                STEPS -> if (v != null) steps.getOrPut(d) { HashMap() }.let { it[source] = (it[source] ?: 0.0) + v }
                KCAL -> if (v != null) kcal.getOrPut(d) { HashMap() }.let { it[source] = (it[source] ?: 0.0) + if (unit == "kJ") v / 4.184 else v }
                RESTING -> if (v != null) resting.getOrPut(d) { ArrayList() } += v
                // WHOOP files its RMSSD under Apple's SDNN.
                SDNN -> if (v != null && !source.contains("whoop", true)) sdnn.getOrPut(d) { ArrayList() } += v
                WEIGHT -> if (v != null) weight[d] = if (unit == "lb") v * 0.453592 else v
            }
        }
        fun result() = HealthExport(nights(sleep), (steps.keys + kcal.keys + resting.keys + sdnn.keys + weight.keys).sorted().map { d ->
            HealthExportDay(Moment(d), steps[d]?.values?.max(), kcal[d]?.values?.max(), resting[d]?.average(), sdnn[d]?.average(), weight[d])
        }, count)
    }

    companion object {
        private const val SLEEP = "HKCategoryTypeIdentifierSleepAnalysis"; private const val STEPS = "HKQuantityTypeIdentifierStepCount"; private const val KCAL = "HKQuantityTypeIdentifierActiveEnergyBurned"
        private const val RESTING = "HKQuantityTypeIdentifierRestingHeartRate"; private const val SDNN = "HKQuantityTypeIdentifierHeartRateVariabilitySDNN"; private const val WEIGHT = "HKQuantityTypeIdentifierBodyMass"
        private val KEPT = setOf(SLEEP, STEPS, KCAL, RESTING, SDNN, WEIGHT)

        /** [next] fills the piece and says how much of it, or -1 at the end. */
        fun read(cal: Cal = Cal(), next: (CharArray) -> Int): HealthExport {
            val r = Reader(cal); val piece = CharArray(1 shl 16); val tag = StringBuilder()
            var inside = false; var quote = ' '
            while (true) {
                val n = next(piece); if (n < 0) break
                for (i in 0 until n) {
                    val c = piece[i]
                    if (!inside) { if (c == '<') { inside = true; quote = ' '; tag.clear() }; continue }
                    if (quote != ' ') { if (c == quote) quote = ' '; tag.append(c) }
                    else if (c == '>') { inside = false; r.tag(tag.toString()) }
                    else {
                        // Notes and declarations can hold a lone apostrophe.
                        if ((c == '"' || c == '\'') && tag.isNotEmpty() && tag[0] != '!') quote = c
                        tag.append(c)
                    }
                    if (tag.length > 1_000_000) throw NotHealthExport()
                }
            }
            if (!r.seen) throw NotHealthExport()
            return r.result()
        }
        fun parse(text: String, cal: Cal = Cal()): HealthExport { val all = text.toCharArray(); var at = 0
            return read(cal) { p -> if (at >= all.size) -1 else minOf(p.size, all.size - at).also { n -> all.copyInto(p, 0, at, at + n); at += n } } }

        private fun attribute(tag: String, name: String): String? {
            var at = 0
            while (true) {
                at = tag.indexOf(name, at); if (at < 0) return null
                val q = at + name.length + 1
                if ((tag[at - 1] == ' ' || tag[at - 1] == '\n') && q < tag.length && tag[q - 1] == '=' && (tag[q] == '"' || tag[q] == '\'')) {
                    val end = tag.indexOf(tag[q], q + 1); if (end < 0) return null
                    return tag.substring(q + 1, end).let { if ('&' in it) it.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'").replace("&amp;", "&") else it }
                }
                at++
            }
        }
        private fun time(s: String?): Double? {
            if (s == null || s.length != 25) return null
            fun n(a: Int, b: Int) = s.substring(a, b).toIntOrNull()
            val y = n(0, 4) ?: return null; val m = n(5, 7) ?: return null; val d = n(8, 10) ?: return null
            val h = n(11, 13) ?: return null; val min = n(14, 16) ?: return null; val sec = n(17, 19) ?: return null
            val away = ((n(21, 23) ?: return null) * 60 + (n(23, 25) ?: return null)) * 60 * if (s[20] == '-') -1 else 1
            // Days since 1970, counting years from March.
            val yy = if (m <= 2) y - 1 else y; val era = yy.floorDiv(400); val of = yy - era * 400
            val doy = (153 * (if (m > 2) m - 3 else m + 9) + 2) / 5 + d - 1
            val days = era * 146097L + of * 365 + of / 4 - of / 100 + doy - 719468
            return (days * 86400 + h * 3600 + min * 60 + sec - away).toDouble()
        }

        private fun stage(v: String): SleepStage? = when (v) {
            "HKCategoryValueSleepAnalysisAsleepDeep" -> SleepStage.DEEP
            "HKCategoryValueSleepAnalysisAsleepREM" -> SleepStage.REM
            "HKCategoryValueSleepAnalysisAsleepCore", "HKCategoryValueSleepAnalysisAsleepUnspecified", "HKCategoryValueSleepAnalysisAsleep" -> SleepStage.LIGHT
            "HKCategoryValueSleepAnalysisAwake" -> SleepStage.AWAKE
            else -> null
        }

        /** Gaps over 3 hours split them. */
        internal fun nights(all: List<Sample>, least: Double = 180.0): List<SleepNight> {
            val groups = ArrayList<MutableList<Sample>>(); var end = Double.NEGATIVE_INFINITY
            for (s in all.sortedBy { it.start }) { if (groups.isEmpty() || s.start - end > 3 * 3600) groups += ArrayList<Sample>(); groups.last() += s; end = maxOf(end, s.end) }
            fun asleep(x: List<Sample>) = x.filter { s -> stage(s.value).let { it != null && it != SleepStage.AWAKE } }.sumOf { it.end - it.start }
            return groups.mapNotNull { g ->
                val best = g.groupBy { it.source }.values.maxBy(::asleep); val minutes = asleep(best) / 60
                if (minutes < least) return@mapNotNull null
                val from = best.minOf { it.start }; val to = best.maxOf { it.end }; val n = maxOf(0, ((to - from) / 30).toInt())
                val stages = Array(n) { SleepStage.AWAKE }
                for (s in best) { val st = stage(s.value) ?: continue; for (i in maxOf(0, ((s.start - from) / 30).toInt()) until minOf(n, ((s.end - from) / 30).toInt())) stages[i] = st }
                val onset = stages.indexOfFirst { it != SleepStage.AWAKE }.coerceAtLeast(0)
                var wakeups = 0; var run = 0
                for (i in onset until n) if (stages[i] == SleepStage.AWAKE) run++ else { if (run >= 4) wakeups++; run = 0 }
                SleepNight(Moment(from), Moment(to), stages.toList(), minutes, minOf(1.0, minutes * 2 / maxOf(1, n)), onset / 2.0, wakeups, SleepStage.entries.associateWith { st -> stages.count { it == st } / 2.0 }, null, null, null, source = "apple")
            }
        }
    }
}
