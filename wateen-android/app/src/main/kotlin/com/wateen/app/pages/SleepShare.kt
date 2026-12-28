package com.wateen.app.pages

import com.wateen.app.design.Words
import com.wateen.shared.health.SleepStage
import com.wateen.shared.health.Today
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json

/** Last night's numbers with the saved nights and days, so they can be checked against Whoop's. */
suspend fun shareSleep(context: android.content.Context, words: Words, t: Today, store: com.wateen.app.band.BandStore) {
    val files = withContext(Dispatchers.IO) { sleepFiles(java.io.File(context.cacheDir, "shared"), words, t, store.nights(), store.days()) } ?: return
    withContext(Dispatchers.Main) { shareFiles(context, files, "*/*") }
}

fun sleepFiles(folder: java.io.File, words: Words, t: Today, nights: List<com.wateen.shared.health.SleepNight>, days: List<com.wateen.shared.health.DaySummary>): List<java.io.File>? {
    val text = sleepSummary(t, words) ?: return null
    folder.mkdirs()
    fun file(name: String, body: String) = java.io.File(folder, name).also { it.writeText(body) }
    return listOf(file("Wateen sleep ${SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(Date((t.night!!.outOfBed.t * 1000).toLong()))}.txt", text), file("nights.json", Json.encodeToString(nights)), file("days.json", Json.encodeToString(days)))
}

/** Last night's numbers as text to send (SleepShare.swift). English on purpose, as on the iPhone. */
fun sleepSummary(t: Today, words: Words, cal: Cal = Cal()): String? {
    val n = t.night ?: return null
    fun hm(m: Double) = m.roundedInt().let { "${it / 60}:${"%02d".format(Locale.ROOT, it % 60)}" }
    fun num(v: Double?, digits: Int = 0) = v?.let { "%.${digits}f".format(Locale.ROOT, it) } ?: "-"
    fun at(m: Moment, f: String) = SimpleDateFormat(f, Locale.ROOT).format(Date((m.t * 1000).toLong()))
    fun stage(s: SleepStage) = hm(n.minutes[s] ?: 0.0)
    return listOfNotNull(
        "Wateen, night ending ${at(n.outOfBed, "yyyy-MM-dd")}", "",
        "In bed ${at(n.inBed, "HH:mm")} to ${at(n.outOfBed, "HH:mm")}, fell asleep ${at(n.fellAsleep, "HH:mm")}",
        "Asleep ${hm(n.asleepMinutes)}, efficiency ${num(n.efficiency * 100)} %, wake-ups ${n.wakeups}",
        "Light ${stage(SleepStage.LIGHT)}, deep ${stage(SleepStage.DEEP)}, REM ${stage(SleepStage.REM)}, awake ${stage(SleepStage.AWAKE)}",
        "Resting HR ${num(n.restingHR)} bpm, HRV ${num(n.rmssd)} ms, breathing ${num(n.respiratoryRate, 1)} /min",
        t.sleep?.let { s -> s.score?.let { "Sleep performance $it % (hours vs need ${num(s.hours)} %, consistency ${num(s.regularity)} %, efficiency ${num(s.efficiency)} %)" } },
        t.lastNeed?.let { "Sleep need ${hm(it.total * 60)} (baseline ${hm(it.base * 60)} + strain ${hm(it.strain * 60)} + debt ${hm(it.debt * 60)} - nap ${hm(it.nap * 60)})" },
        t.recovery?.let { "Recovery ${it.score} %" },
        t.days.firstOrNull { cal.sameDay(it.day, cal.startOfDay(n.outOfBed, -1)) }?.strain?.let { "Strain the day before ${num(it, 1)}" },
        t.strain?.let { "Strain so far today ${num(it.strain, 1)}" },
        if (n.liveOnly == true) "Note: measured from live heart rate only." else null,
        qualityNote(n, words)?.let { "Note: $it" },
    ).joinToString("\n") + "\n"
}
