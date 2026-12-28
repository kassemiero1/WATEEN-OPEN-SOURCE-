package com.wateen.app.lab

import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.wateen.app.band.BandStore
import com.wateen.app.pages.Kept
import com.wateen.shared.bakeoff.ReferenceStages
import com.wateen.shared.health.*
import com.wateen.shared.imports.*
import com.wateen.shared.intake.IntakeEntry
import kotlinx.coroutines.*
import com.wateen.shared.bakeoff.Bakeoff
import com.wateen.shared.bakeoff.BakeoffChoice
import com.wateen.shared.bakeoff.BakeoffMetric
import com.wateen.shared.bakeoff.BakeoffNight
import com.wateen.shared.bakeoff.BakeoffProfile
import com.wateen.shared.bakeoff.MetricBoard
import com.wateen.shared.bakeoff.ReferenceDay
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable

/** The methods in use, the ones chosen by hand (none: the scoreboard decides) and the ones frozen after the WHOOP month. */
@Serializable
data class LabPicks(val manual: Map<BakeoffMetric, String> = emptyMap(), val choice: BakeoffChoice = BakeoffChoice(), val locked: BakeoffChoice? = null, val lockedOn: Moment? = null, val autoLocked: Boolean = false) {
    /** A pick saved before a metric became manual-only gives way to Wateen's own. */
    val inUse: BakeoffChoice get() = MetricBoard.MANUAL_ONLY.filter { it !in manual }.toSet().let { off -> BakeoffChoice(choice.ids - off, choice.cal - off, choice.blend - off) }
}

/** The scoreboard over every recorded night (BakeoffStore.swift). */
class Lab(private val store: BandStore, val experiments: Kept<Experiment>, private val person: () -> Person = { Person(30) }, private val changed: () -> Unit = {}, private val log: (String) -> Unit = {}, private val membershipEnd: () -> Moment? = { null }) {
    private val work = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private var stamp by mutableIntStateOf(0)
    val picks: LabPicks get() { stamp; return store.picks }
    fun manual(m: BakeoffMetric) = picks.manual[m]
    fun pick(m: BakeoffMetric, id: String?) { store.picks = picks.copy(manual = if (id == null) picks.manual - m else picks.manual + (m to id)); stamp++ }

    /** The scoreboard as it was last worked out. */
    var boards by mutableStateOf(emptyList<MetricBoard>()); internal set
    var scoring by mutableStateOf(false); private set
    var scoredAt by mutableStateOf<Moment?>(null); private set
    fun inUse(): Map<BakeoffMetric, String> = boards.mapNotNull { b -> b.inUse(manual(b.metric))?.let { b.metric to it.id } }.toMap()
    /** Scores again, away from the screen; today follows the new picks. */
    fun score() {
        if (scoring) return
        scoring = true
        work.launch {
            val found = try { run(person(), Moment.now()) } catch (e: Exception) { log("the scoreboard couldn't be worked out: ${e.javaClass.simpleName}"); null }
            withContext(Dispatchers.Main) { if (found != null) { boards = found; scoredAt = Moment.now() }; scoring = false; stamp++ }
            changed()
        }
    }

    // WHOOP's export
    val imported: WhoopImport? get() { stamp; return store.whoop() }
    /** Saves it and works today out again. False: it couldn't be saved. */
    fun take(data: WhoopImport): Boolean = store.saveImport(data, Moment.now(), Cal()).also { moved() }
    fun removeImport() { store.removeImport(); moved() }
    /** The iPhone Health app's export. */
    val apple: HealthExport? get() { stamp; return store.apple() }
    fun take(data: HealthExport): Boolean = store.saveApple(data, Cal()).also { moved() }
    fun removeApple() { store.removeApple(); moved() }
    private fun moved() { Handler(Looper.getMainLooper()).post { stamp++; boards = emptyList() }; changed() }
    fun save(s: ReferenceStages) { store.save(s, Cal()) }

    fun savedNights(): List<SleepNight> = store.nights()
    /** What you logged against the nights after it, likeliest first. */
    fun patterns(entries: List<IntakeEntry>, habits: List<PatternEngine.Habit>, answers: Map<Moment, Map<String, Boolean>>, cal: Cal): List<PatternResult> {
        val nights = store.nights()
        val events = entries.mapNotNull { e -> when (e.kind) { IntakeEntry.MEAL -> PatternEngine.Event.Kind.MEAL; IntakeEntry.CAFFEINE -> PatternEngine.Event.Kind.CAFFEINE; else -> null }?.let { PatternEngine.Event(it, e.date) } }
        val days = store.days() + store.whoop()?.days.orEmpty().map { DaySummary(cal.startOfDay(it.cycleStart), it.strain, null, "whoop") }
        return (PatternEngine.run(nights, events, days, cal) + PatternEngine.journal(nights, habits, answers, cal)).sortedBy { it.pValue }
    }
    /** WHOOP's days next to Wateen's own, each night against its own need as Home scores it. */
    fun compared(cal: Cal = Cal()): List<CompareRow> {
        val theirs = store.whoop() ?: return emptyList(); val nights = store.nights(); val need = person().sleepNeed; val naps = NapFinder(store); val strain = store.strainOf(cal)
        val own = RecoveryHistory.scores(nights, cal, { if (it.isImported) emptyList() else naps.recent(it, nights) }) { n -> if (n.isImported) need else NightNeed.of(n, nights, need, strain, naps, cal).total }.filter { it.night.source == null }.map { it.night.outOfBed to it.score.score }
        return WhoopComparison.rows(theirs.days, nights, own, store.days(), cal)
    }

    /** The numbers the app showed next to WHOOP's (the new design's target). */
    fun close(now: Moment, cal: Cal = Cal()): List<com.wateen.shared.bakeoff.CloseNumber> =
        com.wateen.shared.bakeoff.CloseRule.compare(store.whoop()?.days.orEmpty(), store.shownNights(cal), store.days(), now, cal)

    fun lock(now: Moment) { store.picks = picks.copy(locked = picks.inUse, lockedOn = now); stamp++ }
    fun unlock() { store.picks = picks.copy(locked = null, lockedOn = null); stamp++ }

    /** Screenshots first: the person checked them. */
    fun references(cal: Cal): Map<Moment, ReferenceDay> = ReferenceDay.merge(listOf(
        store.screenshots().map { ReferenceDay(it.wakeDay, mapOf(BakeoffMetric.sleepTime to it.asleepMinutes), it, sources = listOf("screenshot")) },
        store.whoop()?.let { ReferenceDay.from(it, cal) }.orEmpty()), cal)

    fun nights(now: Moment, cal: Cal, days: Int = 60): List<BakeoffNight> = (days - 1 downTo 0).mapNotNull { back ->
        val day = cal.startOfDay(now, -back)
        val window = Epoch.build(store.records(day - 6 * 3600.0, day + 14 * 3600.0))
        if (window.size < 360) null else BakeoffNight(day, window, Epoch.build(store.records(day, day + 86400.0)))
    }

    /** Slow: scores every method on every night, then puts the closest in use. */
    fun run(person: Person, now: Moment, cal: Cal = Cal()): List<MetricBoard> {
        val boards = Bakeoff.run(nights(now, cal), references(cal), BakeoffProfile(person.age, person.female, person.weightKg, person.heightCm), person.sleepNeed, cal)
        val p = picks; val next = BakeoffChoice.from(boards, { p.manual[it] }, p.locked)
        // Three days after the membership ends there are no new WHOOP numbers: the picks stay as they stand.
        val over = p.locked == null && !p.autoLocked && membershipEnd()?.let { now >= it + 3 * 86400.0 } == true && boards.any { it.winner != null }
        store.picks = if (over) p.copy(choice = next, locked = next, lockedOn = now, autoLocked = true) else p.copy(choice = next)
        return boards
    }
}
