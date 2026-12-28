package com.wateen.shared.imports

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.time.Instant
import kotlinx.datetime.LocalDate
import kotlinx.datetime.LocalDateTime

/** Reads the CSV files of a WHOOP data export. Port of WhoopExport.swift: columns are matched loosely by name, and nothing contacts WHOOP. */
object WhoopExport {
    class NoWhoopFiles : Exception()

    /** [files]: file name (any folder) to its text. */
    fun parse(files: Map<String, String>, cal: Cal = Cal()): WhoopImport {
        fun rows(key: String) = files.entries.firstOrNull { key in it.key.substringAfterLast('/').lowercase() }?.let { Csv.parse(it.value, cal) }.orEmpty()
        val cycles = rows("physiological_cycles")
        val sleeps = rows("sleeps")
        val workouts = rows("workouts")
        if (cycles.isEmpty() && sleeps.isEmpty() && workouts.isEmpty()) throw NoWhoopFiles()

        fun WhoopDay.withSleep(r: Csv.Row) = copy(
            sleepOnset = r.date("sleep onset"), wakeOnset = r.date("wake onset"), asleepMin = r.num("asleep duration"), inBedMin = r.num("in bed duration"),
            lightMin = r.num("light sleep"), deepMin = r.num("deep"), remMin = r.num("rem duration"), awakeMin = r.num("awake duration"),
            sleepNeedMin = r.num("sleep need"), efficiency = r.num("sleep efficiency"), respiratoryRate = r.num("respiratory rate"),
        )
        val days = mutableMapOf<Moment, WhoopDay>()
        for (r in cycles) {
            val start = r.date("cycle start") ?: continue
            days[start] = WhoopDay(
                start, recovery = r.num("recovery score"), restingHR = r.num("resting heart rate"), hrv = r.num("heart rate variability"),
                skinTemp = r.num("skin temp"), spo2 = r.num("blood oxygen"), strain = r.num("day strain"), kcal = r.num("energy burned"),
                maxHR = r.num("max hr"), avgHR = r.num("average hr"), sleepPerformance = r.num("sleep performance"),
                sleepDebtMin = r.num("sleep debt"), sleepConsistency = r.num("sleep consistency"),
            ).withSleep(r)
        }
        // sleeps.csv fills main sleeps the cycles lack; naps stay apart.
        val naps = mutableListOf<WhoopNap>()
        for (r in sleeps) {
            val onset = r.date("sleep onset") ?: continue
            if (r.text("nap")?.lowercase() == "true") {
                naps += WhoopNap(onset, r.date("wake onset"), r.num("asleep duration"), r.num("in bed duration"), r.num("light sleep"),
                    r.num("deep"), r.num("rem duration"), r.num("awake duration"))
                continue
            }
            val start = r.date("cycle start") ?: continue
            val d = days[start] ?: WhoopDay(start)
            days[start] = (if (d.sleepOnset == null) d.withSleep(r) else d).copy(
                sleepPerformance = d.sleepPerformance ?: r.num("sleep performance"),
                sleepDebtMin = d.sleepDebtMin ?: r.num("sleep debt"),
                sleepConsistency = d.sleepConsistency ?: r.num("sleep consistency"),
            )
        }
        val done = workouts.mapNotNull { r ->
            val start = r.date("workout start") ?: return@mapNotNull null
            val end = r.date("workout end")
            val minutes = r.num("duration") ?: end?.let { it.since(start) / 60 }
            val shares = (1..5).map { r.num("hr zone $it") }
            WhoopWorkout(start, end, r.text("activity name") ?: "Workout", r.num("activity strain"), r.num("energy burned"), r.num("average hr"),
                r.num("max hr"), minutes, minutes?.takeIf { shares.any { it != null } }?.let { m -> shares.map { (it ?: 0.0) / 100 * m } })
        }
        return WhoopImport(days.values.sortedBy { it.cycleStart }, done.sortedBy { it.start }, rows("journal").size, naps.sortedBy { it.onset }.ifEmpty { null })
    }
}

internal object Csv {
    /** Header (lowercase) to value. */
    class Row(private val fields: Map<String, String>, private val cal: Cal) {
        /** The exact header, or the first that contains [key]. */
        fun text(key: String): String? = (fields[key] ?: fields.entries.firstOrNull { key in it.key }?.value)?.ifEmpty { null }
        fun num(key: String): Double? = text(key)?.replace("%", "")?.trim()?.toDoubleOrNull()
        fun date(key: String): Moment? = text(key)?.let { date(it, cal) }
    }

    fun parse(text: String, cal: Cal): List<Row> {
        val rows = split(text)
        val keys = rows.firstOrNull()?.map { it.trim().lowercase() } ?: return emptyList()
        return rows.drop(1).filter { it.size > 1 }.map { r -> Row(keys.zip(r).associate { (k, v) -> k to v.trim() }, cal) }
    }

    /** RFC 4180: quoted fields, doubled quotes, line breaks inside quotes. */
    fun split(text: String): List<List<String>> {
        val rows = mutableListOf<List<String>>()
        var row = mutableListOf<String>()
        val field = StringBuilder()
        var quoted = false
        fun endField() { row += field.toString(); field.clear() }
        fun endRow() { endField(); rows += row; row = mutableListOf() }
        var i = if (text.startsWith('\uFEFF')) 1 else 0
        while (i < text.length) {
            val c = text[i]
            when {
                quoted && c == '"' && text.getOrNull(i + 1) == '"' -> { field.append('"'); i++ }
                c == '"' -> quoted = !quoted
                quoted -> field.append(c)
                c == ',' -> endField()
                c == '\n' || c == '\r' -> { if (c == '\r' && text.getOrNull(i + 1) == '\n') i++; endRow() }
                else -> field.append(c)
            }
            i++
        }
        if (field.isNotEmpty() || row.isNotEmpty()) endRow()
        return rows
    }

    private val shape = Regex("""(\d{4}-\d{2}-\d{2})(?:[ T](\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?)(Z|[+-]\d{2}:?\d{2})?)?""")

    /** WHOOP writes local clock times; they're read in this phone's time zone unless they carry an offset. */
    fun date(s: String, cal: Cal): Moment? {
        val (day, time, offset) = shape.matchEntire(s)?.destructured ?: return null
        return runCatching {
            if (offset.isNotEmpty()) Instant.parse(day + "T" + time + offset.let { if (it.length == 5) it.take(3) + ":" + it.drop(3) else it })
                .let { Moment(it.epochSeconds + it.nanosecondsOfSecond / 1e9) }
            else if (time.isEmpty()) cal.moment(LocalDate.parse(day).let { LocalDateTime(it.year, it.month, it.day, 0, 0) })
            else cal.moment(LocalDateTime.parse(day + "T" + time))
        }.getOrNull()
    }
}
