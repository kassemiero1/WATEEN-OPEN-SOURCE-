package com.wateen.app.ai

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.wateen.app.band.BandState
import com.wateen.app.design.*
import com.wateen.app.pages.Kept
import com.wateen.app.settings.Choices
import com.wateen.app.settings.Profile
import com.wateen.shared.ai.*
import com.wateen.shared.band.LockDetector
import com.wateen.shared.cycle.CycleModel
import com.wateen.shared.faith.FastingDay
import com.wateen.shared.health.*
import com.wateen.shared.intake.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import javax.crypto.SecretKey
import kotlin.math.abs
import kotlin.math.exp

// What Coach knows and keeps: CoachMemory.swift, ChatHistory.swift, CoachOpenings.swift and CoachContext.swift.

/** One message on screen. */
data class Said(val mine: Boolean, val text: String, val id: String = UUID.randomUUID().toString())

/** The model was silent for too long. */
class NoAnswer : Exception()

/** Everything Coach keeps, sealed on this phone, and its answers on their way. They go on when a page is left. */
class CoachDesk(folder: File, key: () -> SecretKey, log: (String) -> Unit, private val ai: AIStore, val choices: Choices, private val words: () -> Words, private val facts: (Moment) -> List<String>, on: CoroutineDispatcher = Dispatchers.Main) {
    @Serializable private data class Written(val key: String, val text: String)
    private val memories = Kept(File(folder, "memory.sealed"), MemoryItem.serializer(), key, log)
    private val chats = Kept(File(folder, "chats.sealed"), ChatSession.serializer(), key, log)
    private val written = Kept(File(folder, "openings.sealed"), Written.serializer(), key, log)
    fun load() { memories.load(); chats.load(); written.load() }

    // Memory

    val memory: List<MemoryItem> get() = memories.all
    fun remember(text: String, detail: String = "", kind: MemoryKind = MemoryKind.ABOUT) {
        val t = text.trim()
        if (t.isNotEmpty() && memory.none { it.title.equals(t, ignoreCase = true) }) memories.change { all -> (all + MemoryItem(t, detail.trim(), kind, Moment.now(), id = UUID.randomUUID().toString())).takeLast(60) }
    }
    fun update(m: MemoryItem) { memories.change { all -> all.map { if (it.id == m.id) m else it } } }
    fun forget(id: String) { memories.change { all -> all.filter { it.id != id } } }
    /** Saves what the reply asks to remember, and returns the reply without it. */
    fun extract(reply: String): String { val (text, kept) = Coach.extract(reply); for (k in kept) remember(k.title, k.detail, k.kind); return latinDigits(text) }
    private val summary get() = Coach.summary(memory) { m -> SimpleDateFormat("MMM d, yyyy", Locale.ENGLISH).format(Date((m.t * 1000).toLong())) }

    /** Thumbs, counted only here; a thumb down is remembered. */
    fun rate(good: Boolean) {
        val k = if (good) "coach.feedback.good" else "coach.feedback.bad"; choices.number(k, choices.number(k) + 1)
        if (!good) remember(words().tr("Prefers shorter, more specific answers"))
    }

    // Chats

    /** Newest first. */
    val sessions: List<ChatSession> get() = chats.all
    fun save(id: String, messages: List<Said>) {
        if (messages.isEmpty() || choices.on(com.wateen.app.demo.DemoMode.KEY)) return
        chats.change { all -> val now = Moment.now(); (listOf(ChatSession(id, all.firstOrNull { it.id == id }?.started ?: now, now, messages.map { ChatLine(it.mine, it.text) })) + all.filter { it.id != id }).take(100) }
    }
    fun delete(id: String) { chats.change { all -> all.filter { it.id != id } }; open.remove(id) }
    fun deleteChats() { chats.change { emptyList() }; open.clear() }

    /** One conversation of the full Coach page. */
    inner class Chat(val id: String) {
        var messages by mutableStateOf(sessions.firstOrNull { it.id == id }?.messages.orEmpty().map { Said(it.mine, it.text) }); private set
        var thinking by mutableStateOf(false); private set
        var error by mutableStateOf<String?>(null); private set
        private var request: Job? = null
        fun stop() { request?.cancel() }
        fun send(typed: String) {
            val text = typed.trim(); if (text.isEmpty() || thinking) return
            error = null; messages = messages + Said(true, text); save(id, messages); thinking = true
            val history = messages
            request = scope.launch {
                try {
                    val system = withContext(Dispatchers.Default) { Coach.system(facts(Moment.now()), words().arabic) + "\n\n" + Coach.memoryLines(summary) }
                    val got = read(system, history, 12000) {}
                    messages = messages + Said(false, extract(got)); save(id, messages)
                } catch (e: CancellationException) { error = words().tr("Stopped."); throw e } catch (e: Exception) { error = why(e) } finally { thinking = false; request = null }
            }
        }
    }
    private val open = mutableMapOf<String, Chat>()
    fun chat(id: String): Chat = open.getOrPut(id) { Chat(id) }

    // Answers

    private val scope = CoroutineScope(SupervisorJob() + on)
    fun later(work: suspend () -> Unit): Job = scope.launch { work() }
    fun why(e: Exception) = if (e is NoAnswer) words().tr("No answer after %lld seconds. The model may be busy or slow; try again, or pick another model in Settings > AI.", Coach.TIMEOUT) else aiErrorText(e, words())

    /** The answer as it arrives, all of it each time. Gives up when no word has come in time. */
    suspend fun read(system: String, messages: List<Said>, room: Int = 16000, piece: (String) -> Unit): String = coroutineScope {
        val client = withContext(Dispatchers.IO) { ai.client() } ?: throw AIError.NotConfigured()
        var raw = ""
        val wait = launch { delay(Coach.TIMEOUT * 1000L); throw NoAnswer() }
        client.stream(system, messages.map { AIMessage(it.mine, it.text) }, room).collect { wait.cancel(); raw += it; piece(raw) }
        wait.cancel()
        raw.ifBlank { throw AIError.EmptyReply() }
    }
    suspend fun system(past: PastDay?): String = withContext(Dispatchers.Default) { Coach.panel(Coach.system(facts(Moment.now()), words().arabic), summary, past?.let { dayFacts(it, words().arabic) }) }

    // Openings: a page's opening, the Daily Outlook and Day In Review, written once and kept for the day.

    /** An opening being written. [raw]: everything received so far, or the finished answer once [done]. */
    data class Opening(val id: String = UUID.randomUUID().toString(), val raw: String = "", val done: Boolean = false, val error: String? = null)
    private val jobs = mutableStateMapOf<String, Opening>()
    private val tasks = mutableMapOf<String, Job>()
    fun job(key: String): Opening? = jobs[key]
    private fun saved(key: String) = written.all.firstOrNull { it.key == key }?.text
    fun answer(key: String): String? = jobs[key]?.takeIf { it.done && it.error == null }?.raw ?: saved(key)

    fun openingKey(o: CoachOpening, page: CoachPage, past: PastDay?, today: Moment): String = when (o) {
        CoachOpening.PAGE -> "coach.opening.v3.${page.key}.${Cal().startOfDay(Moment.now()).t.toLong()}" + (past?.let { ".day${it.span.label.t.toLong()}" } ?: "")
        CoachOpening.OUTLOOK -> "outlook.v2.today.${today.t.toLong()}"
        // Tonight's look back is kept apart from the full day's, opened later from the day pager.
        CoachOpening.REVIEW -> past?.let { "outlook.v2.review.${it.span.label.t.toLong()}" } ?: "outlook.v2.review.tonight.${today.t.toLong()}"
    }

    /** Starts writing unless it is already written or on its way. */
    fun begin(key: String, o: CoachOpening, page: CoachPage, past: PastDay?, name: String) {
        if (saved(key) != null || tasks[key] != null || !ai.connected) return
        val mine = Opening(); jobs[key] = mine
        fun put(change: (Opening) -> Opening) { jobs[key]?.takeIf { it.id == mine.id }?.let { jobs[key] = change(it) } }
        tasks[key] = scope.launch {
            try {
                val w = words()
                val ask = Coach.ask(o, page, past?.let { dayFacts(it, w.arabic) }, name.substringBefore(' '), w.arabic)
                val clean = extract(read(system(past), listOf(Said(true, ask))) { raw -> put { it.copy(raw = latinDigits(raw)) } })
                if (jobs[key]?.id == mine.id) written(key, clean)
                put { it.copy(raw = clean, done = true) }
            } catch (e: CancellationException) { put { it.copy(done = true, error = words().tr("Stopped.")) }; throw e } catch (e: Exception) { put { it.copy(done = true, error = why(e)) } } finally {
                if (jobs[key]?.id == mine.id) tasks.remove(key)
            }
        }
    }
    internal fun written(key: String, text: String) { written.change { all -> (all.filter { it.key != key } + Written(key, text)).takeLast(40) } }
    fun cancel(key: String) { tasks[key]?.cancel() }
    /** Forgets the answer, so the next start writes a new one. */
    fun reset(key: String) { tasks.remove(key)?.cancel(); jobs.remove(key); written.change { all -> all.filter { it.key != key } } }
}
val LocalCoach = staticCompositionLocalOf<CoachDesk> { error("no coach") }

private fun one(v: Double) = String.format(Locale.ROOT, "%.1f", v)

/** An earlier day in plain lines (PastDay.facts). */
fun dayFacts(p: PastDay, arabic: Boolean): String = listOfNotNull(
    "Day: ${weekday(p.span.label, arabic, false)}, ${dayMonthYear(p.span.label, arabic)}",
    p.recovery?.let { "Recovery: $it%" }, p.sleepPercent?.let { "Sleep performance: $it%" },
    p.night?.let { "Slept ${it.asleepMinutes.toInt()} minutes, ${timeText(it.inBed, arabic)} to ${timeText(it.outOfBed, arabic)}" },
    p.strain?.let { "Day strain: ${one(it)} of 21" },
    *p.workouts.map { "Activity ${timeText(it.start, arabic)}-${timeText(it.end, arabic)}: strain ${one(it.strain)}, avg HR ${it.avgHR.toInt()}" }.toTypedArray(),
    p.kcal?.let { "Calories burned: ${it.toInt()}" }, p.steps?.let { "Steps: $it" },
).joinToString("\n")

/** The facts Coach may talk about: the profile, goals, the last 7 days of logs, and the band's numbers. */
object CoachFacts {
    fun lines(p: Profile, c: Choices, entries: List<IntakeEntry>, cycle: CycleModel?, t: Today?, b: BandState, now: Moment, w: Words, cal: Cal = Cal()): List<String> {
        val a = w.arabic
        fun time(m: Moment) = timeText(m, a)
        val out = mutableListOf<String>()
        val name = p.name.trim()
        if (name.isNotEmpty()) out += "Name: $name. Address them by first name now and then, not in every reply."
        out += "Profile: ${if (p.sex == "unset") "sex not set" else p.sex}, age ${p.age(now)}, ${p.heightCm.toInt()} cm, ${p.weightKg.toInt()} kg. Time zone ${cal.zone.id}."
        out += "Daily goals: ${p.kcalGoal.toInt()} kcal, ${p.proteinGoal.toInt()} g protein, ${water(p.waterGoal, w)} water."
        out += "Now: ${weekday(now, a, false)} ${dayMonthLong(now, a)}, ${time(now)}."
        for (back in 6 downTo 0) {
            val day = cal.startOfDay(now, -back); val list = entries.on(day, cal)
            val meals = list.filter { it.kind == IntakeEntry.MEAL }; val coffee = list.filter { it.kind == IntakeEntry.CAFFEINE }
            var line = "${weekday(day, a, true)} ${dayMonth(day, a)}: "
            line += if (list.isEmpty()) "nothing logged" else "${meals.sumOf { it.amount }.toInt()} kcal, ${meals.sumOf { it.protein ?: 0.0 }.toInt()} g protein, ${list.water().toInt()} ml water, ${coffee.sumOf { it.amount }.toInt()} mg caffeine" + (coffee.maxByOrNull { it.date.t }?.let { " (last at ${time(it.date)})" } ?: "")
            if (back == 0 && meals.isNotEmpty()) line += ". Meals today: " + meals.joinToString("; ") { "${it.label} ${it.amount.toInt()} kcal at ${time(it.date)}" }
            out += line
        }
        val model = CaffeineModel(c.halfLife)
        out += "Estimated caffeine active now: ${model.amount(now, entries.doses.filter { it.time > now - model.lookback }).toInt()} mg (half-life ${c.halfLife} h, a model estimate)."
        val day = cycle?.day(now); val phase = cycle?.phase(now)
        if (day != null && phase != null) out += "Cycle: day $day, ${phases.getValue(phase)} phase (calendar estimate, average cycle ${cycle.averageLength} days)."
        if (p.fasting(now, cal)) p.fast(now, cal).let { f -> out += "Ramadan: fasting from ${time(f.fastStart)} to iftar at ${time(f.iftar)}; currently ${if (f.state == FastingDay.State.FASTING) "fasting" else "in the eating window"}." }
        return out + band(t, b, now, a)
    }
    private val phases = mapOf(CycleModel.Phase.MENSTRUAL to "period", CycleModel.Phase.FOLLICULAR to "follicular", CycleModel.Phase.OVULATION to "fertile window", CycleModel.Phase.LUTEAL to "luteal")

    fun band(t: Today?, b: BandState, now: Moment, arabic: Boolean): List<String> {
        fun time(m: Moment) = timeText(m, arabic)
        fun long(minutes: Double) = duration(minutes, arabic)
        if (!b.paired && t?.nights.isNullOrEmpty()) return listOf("Band: the Whoop 5.0 is not paired yet, so there is NO heart rate, HRV, sleep, recovery or strain data.")
        val out = mutableListOf("Band: Whoop 5.0 ${if (b.paired) "paired" else "not paired"}${b.band.firmware?.let { ", firmware $it" } ?: ""}. Sleep stages, recovery and strain are Wateen's estimates from open methods (estimate).")
        if (t == null) return out
        val n = t.night
        out += if (n == null) "No night recorded yet." else "Last night${if (n.source != null) " (imported from Whoop)" else ""}: asleep ${long(n.asleepMinutes)}, in bed ${time(n.inBed)}-${time(n.outOfBed)}, efficiency ${(n.efficiency * 100).toInt()}%" +
            listOf(SleepStage.DEEP to "deep", SleepStage.REM to "rem", SleepStage.LIGHT to "light", SleepStage.AWAKE to "awake").mapNotNull { (s, word) -> n.minutes[s]?.let { "$word ${it.toInt()} min" } }.joinToString("") { ", $it" } +
            (n.rmssd?.let { ", HRV ${it.toInt()} ms" } ?: "") + (n.restingHR?.let { ", lowest HR ${it.toInt()} bpm" } ?: "") + "."
        val v = t.baseline.lnRMSSD; val r = t.baseline.restingHR
        out += if (v != null && r != null) "Baseline from ${t.baseline.nights} nights: usual HRV ${exp(v.mean - v.sd).toInt()}-${exp(v.mean + v.sd).toInt()} ms, usual resting HR ${(r.mean - r.sd).toInt()}-${(r.mean + r.sd).toInt()} bpm."
            else "Baseline: still learning (${t.nightsLeft} more nights needed), so there is no recovery score yet."
        // In words, not statistics.
        fun versus(z: Double, what: String, up: Boolean) = if (abs(z) < 1) "$what within your usual range" else if ((z > 0) == up) "$what better than usual" else "$what worse than usual"
        t.recovery?.let { out += "Recovery today: ${it.score}% (estimate; ${versus(it.hrvZ, "HRV", true)}, ${versus(it.rhrZ, "resting HR", false)})." }
        out += stress(t, now, arabic)
        t.strain?.let { s -> out += "Strain today so far: ${one(s.strain)} of 21 (estimate), zone minutes ${s.zoneMinutes.joinToString("/") { "${it.toInt()}" }}." }
        t.tonightNeed?.let { out += "Tonight's sleep need: ${long(it * 60)} (estimate)." }
        val week = t.week(Cal()).filter { it.strain != null || it.recovery != null }
        if (week.isNotEmpty()) out += "Last 7 days: " + week.joinToString("; ") { d -> "${weekday(d.day, arabic, true)} strain ${d.strain?.let(::one) ?: "-"} recovery ${d.recovery?.let { "$it%" } ?: "-"}${if (d.source == null) "" else " (Whoop)"}" } + "."
        if (b.paired && b.band.lock is LockDetector.State.Locked) out += "The band's firmware is holding back history, so only live heart rate is recorded right now."
        return out
    }

    private fun stress(t: Today, now: Moment, arabic: Boolean): List<String> {
        val d = t.stress ?: return emptyList(); val latest = d.latest ?: return emptyList(); val v = latest.value ?: return emptyList()
        fun at(p: StressPoint) = timeText(minOf(now, p.time + StressMonitor.STEP), arabic)
        val out = mutableListOf("Stress today (0-3 scale, estimate; low under 1, medium 1-2, high 2 or more): now ${one(v)} at ${at(latest)}" + (d.average?.let { ", day average ${one(it)}" } ?: "") +
            ", time in low ${duration(d.lowMinutes, arabic)}, medium ${duration(d.mediumMinutes, arabic)}, high ${duration(d.highMinutes, arabic)}.")
        val scored = d.points.filter { it.value != null }
        scored.maxByOrNull { it.value!! }?.let { out += "Today's stress peak: ${one(it.value!!)} at ${at(it)}${if (it.active) " (while moving or exercising)" else ""}." }
        // The last few hours in half-hour steps, so Coach can say what changed and when.
        val recent = scored.filter { it.time >= now - 4 * 3600.0 }.groupBy { (it.time.t / 1800).toLong() }.toSortedMap().values.map { ps -> "${timeText(ps.first().time, arabic)} ${one(ps.map { it.value!! }.average())}${if (ps.any { it.active }) " (moving)" else ""}" }
        if (recent.isNotEmpty()) out += "Stress over the last 4 hours, half-hour averages: " + recent.joinToString(", ") + "."
        return out
    }
}
