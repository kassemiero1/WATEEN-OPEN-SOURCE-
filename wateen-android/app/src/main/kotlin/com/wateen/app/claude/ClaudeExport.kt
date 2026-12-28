package com.wateen.app.claude

import com.wateen.app.pages.ManualActivity
import com.wateen.app.settings.Profile
import com.wateen.shared.health.Baseline
import com.wateen.shared.health.DaySummary
import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.SleepStage
import com.wateen.shared.health.TrendPoint
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.journal.Habit
import com.wateen.shared.journal.JournalEntry
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.exp
import kotlinx.serialization.Serializable

/**
 * Your data for Claude, one record a day (ClaudeExport.swift): for "Ask Claude" and the connector. In English on purpose: Claude
 * reads it reliably, and the first lines say which language to answer in.
 */
class ClaudeExport(
    private val nights: List<SleepNight>, private val days: List<DaySummary>, private val whoop: WhoopImport?, private val breathing: List<TrendPoint>,
    private val workouts: List<ManualActivity>, private val journal: List<JournalEntry>, private val habits: List<Habit>, private val entries: List<IntakeEntry>,
    private val profile: Profile, private val sleepNeed: Double, private val version: String, private val arabic: Boolean,
) {
    @Serializable
    data class Sleep(val inBed: String, val outOfBed: String, val asleepMin: Int, val efficiencyPct: Int, val deepMin: Int?, val remMin: Int?, val lightMin: Int?, val awakeMin: Int?, val hrvMs: Int?, val lowestHR: Int?, val breathsPerMin: Double?, val source: String)
    @Serializable
    data class Day(val date: String, val weekday: String, val sleep: Sleep? = null, val recoveryPct: Int? = null, val strain: Double? = null, val steps: Int? = null, val burnedKcal: Int? = null, val scoresFrom: String? = null,
        val foodKcal: Int? = null, val proteinG: Int? = null, val carbsG: Int? = null, val fatG: Int? = null, val waterMl: Int? = null, val caffeineMg: Int? = null, val lastCaffeine: String? = null,
        val meals: List<String>? = null, val workouts: List<String>? = null, val journal: List<String>? = null, val notes: String? = null) {
        val empty get() = listOf(sleep, recoveryPct, strain, steps, foodKcal, waterMl, caffeineMg, workouts, journal, notes).all { it == null }
    }
    @Serializable
    data class Payload(val format: Int = 1, val generatedAt: String, val timeZone: String, val appVersion: String, val replyLanguage: String, val profile: List<String>, val baseline: List<String>, val days: List<Day>)

    private val zone = ZoneId.systemDefault()
    private fun form(pattern: String) = DateTimeFormatter.ofPattern(pattern, Locale.US).withZone(zone).let { f -> { m: Moment -> f.format(Instant.ofEpochMilli((m.t * 1000).toLong())) } }
    private val clock = form("HH:mm")
    private fun n(v: Double?) = v?.roundedInt()
    private fun one(v: Double) = "%.1f".format(Locale.ROOT, v)

    fun payload(count: Int, now: Moment, cal: Cal = Cal()): Payload {
        val first = cal.startOfDay(now, -(count - 1)); val dayKey = form("yyyy-MM-dd"); val weekday = form("EEE")
        val byNight = nights.filter { it.outOfBed >= first }.associateBy { cal.startOfDay(it.outOfBed) }
        val scores = whoop?.days.orEmpty().associate { d -> d.morning(cal) to DaySummary(d.morning(cal), d.strain, n(d.recovery), "whoop") } + days.associateBy { cal.startOfDay(it.day) }
        val breaths = breathing.associate { cal.startOfDay(it.day) to it.value }; val journals = journal.associateBy { cal.startOfDay(it.day) }
        val done = workouts.filter { it.start >= first }.groupBy { cal.startOfDay(it.start) }; val intake = entries.filter { it.date >= first }.groupBy { cal.startOfDay(it.date) }
        val all = (0 until count).map { cal.startOfDay(first, it) }.filter { it <= now }.map { day ->
            val x = byNight[day]; val s = scores[day]; val eaten = intake[day].orEmpty().sortedBy { it.date.t }
            val meals = eaten.filter { it.kind == IntakeEntry.MEAL }; val coffee = eaten.filter { it.kind == IntakeEntry.CAFFEINE }; val water = eaten.filter { it.kind == IntakeEntry.WATER }
            val j = journals[day]
            Day(dayKey(day), weekday(day),
                sleep = x?.let { Sleep(clock(it.inBed), clock(it.outOfBed), it.asleepMinutes.roundedInt(), (it.efficiency * 100).roundedInt(), n(it.minutes[SleepStage.DEEP]), n(it.minutes[SleepStage.REM]), n(it.minutes[SleepStage.LIGHT]), n(it.minutes[SleepStage.AWAKE]),
                    n(it.rmssd), n(it.restingHR), breaths[day], from(it.source)) },
                recoveryPct = s?.recovery, strain = s?.strain?.let { (it * 10).roundedInt() / 10.0 }, steps = s?.steps, burnedKcal = n(s?.kcal), scoresFrom = s?.takeIf { it.recovery != null || it.strain != null }?.let { from(it.source) },
                foodKcal = meals.sum { it.amount }, proteinG = meals.sum { it.protein }, carbsG = meals.sum { it.carbs }, fatG = meals.sum { it.fat },
                waterMl = water.sum { it.amount }, caffeineMg = coffee.sum { it.amount }, lastCaffeine = coffee.lastOrNull()?.let { clock(it.date) },
                meals = meals.map { m -> "${clock(m.date)} ${m.label} ${m.amount.toInt()} kcal" + (m.protein?.let { ", ${it.toInt()} g protein" } ?: "") }.ifEmpty { null },
                workouts = done[day]?.sortedBy { it.start.t }?.map { a ->
                    "${clock(a.start)} ${a.name} ${a.minutes.toInt()} min" + (a.strain?.let { ", strain ${one(it)}" } ?: "") + (a.avgHR?.let { ", avg HR ${it.toInt()}" } ?: "") + (a.maxHR?.let { ", max HR ${it.toInt()}" } ?: "") +
                        (a.kcal?.let { ", ${it.toInt()} kcal" } ?: "") + (a.distanceKm?.let { ", ${"%.2f".format(Locale.ROOT, it)} km" } ?: "")
                },
                journal = j?.answers?.toSortedMap()?.map { (id, a) -> "${habits.firstOrNull { it.id == id }?.title ?: id}: ${if (a.yes) "yes" else "no"}" + (a.time?.let { " at ${clock(it)}" } ?: "") + (a.count?.let { " ($it)" } ?: "") }?.ifEmpty { null },
                notes = j?.notes?.trim()?.ifEmpty { null })
        }
        val b = Baseline(nights)
        val usual = listOfNotNull(b.lnRMSSD?.let { "Usual HRV ${exp(it.mean - it.sd).toInt()}-${exp(it.mean + it.sd).toInt()} ms" }, b.restingHR?.let { "usual lowest HR ${(it.mean - it.sd).toInt()}-${(it.mean + it.sd).toInt()} bpm" })
        return Payload(generatedAt = form("yyyy-MM-dd'T'HH:mm:ssXXX")(now), timeZone = zone.id, appVersion = version, replyLanguage = if (arabic) "Simple Modern Standard Arabic" else "English", profile = about(now),
            baseline = if (usual.isEmpty()) emptyList() else listOf(usual.joinToString(", ") + " (from ${b.nights} nights)."), days = all)
    }
    private fun from(source: String?) = when (source) { null -> "wateen estimate"; "apple" -> "apple health import"; else -> "whoop import" }
    private fun List<IntakeEntry>.sum(of: (IntakeEntry) -> Double?) = if (isEmpty()) null else sumOf { of(it) ?: 0.0 }.roundedInt()

    private fun about(now: Moment): List<String> = with(profile) {
        listOfNotNull(name.trim().ifEmpty { null }?.let { "Name: $it" },
            "${when (sex) { "woman" -> "Female"; "man" -> "Male"; else -> "Sex not set" }}, age ${age(now)}, ${heightCm.toInt()} cm, ${weightKg.toInt()} kg",
            "Goals: ${kcalGoal.toInt()} kcal, ${proteinGoal.toInt()} g protein, ${waterGoal.toInt()} ml water, ${sleepNeed.toString().removeSuffix(".0")} h sleep a night")
    }

    /** A plain summary to share into a Claude chat. */
    fun text(count: Int, now: Moment, cal: Cal = Cal()): String {
        val p = payload(count, now, cal); val filled = p.days.filter { !it.empty }
        val lines = mutableListOf("Here is my health data from Wateen, my personal app for my Whoop 5.0 band, for the last $count days. Please look at it like a sports scientist and nutrition coach: tell me what stands out, what is improving or getting worse, how my sleep, food, caffeine and training seem to affect my recovery, and 2 or 3 concrete things to try. Say when something is only a guess. You are not my doctor.",
            "Please reply in ${p.replyLanguage}.", "", "About me: " + p.profile.joinToString(". ") + ".")
        lines += p.baseline
        lines += listOf("Sleep stages, recovery and strain are Wateen's estimates from open methods unless marked as imports. Times are ${p.timeZone}.", "")
        if (filled.isEmpty()) lines += "Nothing recorded or logged in these days yet."
        for (d in filled) {
            val parts = mutableListOf<String>()
            d.sleep?.let { s ->
                val stages = listOf("deep" to s.deepMin, "REM" to s.remMin, "light" to s.lightMin, "awake" to s.awakeMin).mapNotNull { (name, v) -> v?.let { "$name $it min" } }
                parts += "slept ${s.asleepMin / 60}h ${s.asleepMin % 60}m (${s.inBed}-${s.outOfBed}, efficiency ${s.efficiencyPct}%" + stages.joinToString("") { ", $it" } + ")" + (s.hrvMs?.let { ", HRV $it ms" } ?: "") + (s.lowestHR?.let { ", lowest HR $it bpm" } ?: "") +
                    (s.breathsPerMin?.let { ", ${one(it)} breaths/min" } ?: "") + if (s.source != "wateen estimate") " [${s.source}]" else ""
            }
            d.recoveryPct?.let { parts += "recovery $it%" }; d.strain?.let { parts += "strain ${one(it)}/21" }; d.steps?.let { parts += "$it steps" }; d.burnedKcal?.let { parts += "burned $it kcal" }
            d.foodKcal?.let { parts += "ate $it kcal (${d.proteinG ?: 0} g protein, ${d.carbsG ?: 0} g carbs, ${d.fatG ?: 0} g fat)" }
            d.waterMl?.let { parts += "water $it ml" }; d.caffeineMg?.let { parts += "caffeine $it mg" + (d.lastCaffeine?.let { t -> ", last at $t" } ?: "") }
            lines += "${d.weekday} ${d.date}: " + parts.joinToString("; ") + "."
            d.meals?.let { lines += "  Meals: " + it.joinToString("; ") }; d.workouts?.let { lines += "  Workouts: " + it.joinToString("; ") }
            d.journal?.let { lines += "  Journal: " + it.joinToString("; ") }; d.notes?.let { lines += "  Notes: $it" }
        }
        return lines.joinToString("\n")
    }
}
