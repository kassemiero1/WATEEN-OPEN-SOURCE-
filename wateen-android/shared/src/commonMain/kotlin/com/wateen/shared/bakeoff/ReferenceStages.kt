package com.wateen.shared.bakeoff

import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.SleepStage
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

// Port of ReferenceStages.swift.

@Serializable
data class StageSegment(val stage: SleepStage, val start: Moment, val end: Moment)

/** WHOOP's sleep stages for one night, from a screenshot or Apple Health. */
@Serializable
data class ReferenceStages(val wakeDay: Moment, val segments: List<StageSegment>, val source: String, val checked: Boolean = false) {
    fun minutes(s: SleepStage) = segments.filter { it.stage == s }.sumOf { it.end.since(it.start) / 60 }
    val asleepMinutes get() = minutes(SleepStage.LIGHT) + minutes(SleepStage.DEEP) + minutes(SleepStage.REM)
    fun stage(at: Moment): SleepStage? = segments.lastOrNull { it.start <= at && at < it.end }?.stage

    companion object {
        /** For the AI reading a screenshot. */
        val INSTRUCTIONS = """
            You read sleep stage charts (hypnograms) from screenshots of a sleep app. Reply with JSON only, no prose:
            {"segments":[{"stage":"awake|light|deep|rem","start":"HH:mm","end":"HH:mm"}]}
            Rules: list every segment from the first to the last, in time order, with no gaps or overlaps. Use the
            time axis labels to place each segment; estimate to the nearest 5 minutes. Use 24-hour times. "Light"
            may be labelled Light or Core, "deep" may be SWS or Slow wave. If the image is not a sleep stage chart,
            reply {"segments":[]}.
        """.trimIndent()

        fun of(wakeDay: Moment, segments: List<StageSegment>, source: String, checked: Boolean = false) = ReferenceStages(wakeDay, segments.sortedBy { it.start.t }, source, checked)

        /** The AI's answer. Times from 15:00 belong to the evening before [wakeDay]. */
        fun parse(reply: String, wakeDay: Moment, cal: Cal = Cal()): ReferenceStages? {
            val from = reply.indexOf('{'); val to = reply.lastIndexOf('}')
            if (from < 0 || to <= from) return null
            val list = runCatching { (Json.parseToJsonElement(reply.substring(from, to + 1)) as JsonObject)["segments"] as JsonArray }.getOrNull() ?: return null
            fun time(s: String): Moment? {
                val p = s.split(":").map { it.toIntOrNull() ?: return null }
                return if (p.size != 2 || p[0] !in 0..23 || p[1] !in 0..59) null else cal.at(wakeDay, if (p[0] >= 15) -1 else 0, p[0], p[1])
            }
            fun stage(s: String) = when (s.lowercase()) {
                "awake", "wake", "w" -> SleepStage.AWAKE
                "light", "core", "n1", "n2" -> SleepStage.LIGHT
                "deep", "sws", "slow wave", "n3" -> SleepStage.DEEP
                "rem", "r" -> SleepStage.REM
                else -> null
            }
            val segments = list.mapNotNull { item ->
                fun text(k: String) = ((item as? JsonObject)?.get(k) as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
                val st = text("stage")?.let(::stage) ?: return@mapNotNull null
                val s = text("start")?.let(::time) ?: return@mapNotNull null
                var e = text("end")?.let(::time) ?: return@mapNotNull null
                if (e <= s) e += 86400.0
                if (e.since(s) > 4 * 3600) null else StageSegment(st, s, e)
            }
            return if (segments.isEmpty()) null else of(cal.startOfDay(wakeDay), segments, "screenshot")
        }

        fun from(night: SleepNight, cal: Cal = Cal()): ReferenceStages {
            val out = mutableListOf<StageSegment>()
            night.stages.forEachIndexed { i, s ->
                val t = night.inBed + i * 30.0
                val last = out.lastOrNull()
                if (last != null && last.stage == s && last.end == t) out[out.size - 1] = last.copy(end = t + 30.0) else out += StageSegment(s, t, t + 30.0)
            }
            return of(cal.startOfDay(night.outOfBed), out, "apple-health", true)
        }
    }
}

/** The share of epochs with the same stage, and Cohen's kappa. */
data class StageAgreement(val epochs: Int, val agreement: Double, val kappa: Double?) {
    companion object {
        fun score(night: SleepNight, reference: ReferenceStages): StageAgreement? =
            score(night.stages.mapIndexedNotNull { i, s -> reference.stage(night.inBed + (i * 30.0 + 15))?.let { s to it } })

        fun score(pairs: List<Pair<SleepStage, SleepStage>>): StageAgreement? {
            if (pairs.size < 20) return null
            val n = pairs.size.toDouble()
            val expected = SleepStage.entries.sumOf { s -> pairs.count { it.first == s } / n * (pairs.count { it.second == s } / n) }
            val same = pairs.count { it.first == it.second } / n
            return StageAgreement(pairs.size, same, if (expected < 1) (same - expected) / (1 - expected) else null)
        }
    }
}
