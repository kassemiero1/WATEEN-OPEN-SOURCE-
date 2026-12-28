package com.wateen.app.home

import android.os.SystemClock
import com.wateen.app.band.BandStore
import com.wateen.app.design.duration
import com.wateen.app.settings.Profile
import com.wateen.shared.faith.HijriDate
import com.wateen.shared.health.DailyInsights
import com.wateen.shared.health.InsightCard
import com.wateen.shared.health.InsightContext
import com.wateen.shared.health.NapFinder
import com.wateen.shared.health.PastDay
import com.wateen.shared.health.Person
import com.wateen.shared.health.Today
import com.wateen.shared.health.WhoopTuner
import com.wateen.shared.health.WhoopTuning
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** Works today out again when the band's data changes, one at a time (BandInsights.swift). */
class Insights(private val store: BandStore, private val listening: () -> Boolean, private val log: (String) -> Unit, on: CoroutineDispatcher = Dispatchers.Default,
               private val profile: () -> Profile = { Profile() }, private val demo: Boolean = false, private val chosen: (Person) -> Person = { it }) {
    private val current = MutableStateFlow<Today?>(null)
    val today: StateFlow<Today?> = current
    private val done = MutableStateFlow(false)
    /** Worked out since the app was opened; until then [today] is the last saved copy. */
    val settled: StateFlow<Boolean> = done
    private var kept = 0L
    /** The app is on screen. */
    @Volatile var active = false
        set(v) { field = v; if (v) refresh() }

    private val asked = Channel<Unit>(Channel.CONFLATED)
    private val hurry = Channel<Unit>(Channel.CONFLATED)
    private val naps = NapFinder(store)

    init {
        CoroutineScope(SupervisorJob() + on).launch {
            var last = -GAP_BACKGROUND
            naps.start(store.naps)
            for (x in asked) {
                // New data comes in bursts: one pass every few seconds, and rarely while nobody is looking.
                val gap = if (!active) { if (watched()) GAP_WATCHED else GAP_BACKGROUND } else if (listening()) GAP_LISTENING else GAP
                val wait = last + gap - SystemClock.elapsedRealtime()
                if (wait > 0) withTimeoutOrNull(wait) { hurry.receive() }
                hurry.tryReceive()
                last = SystemClock.elapsedRealtime()
                try { compute(Moment.now()) } catch (e: Exception) { log("today couldn't be worked out: ${e.javaClass.simpleName}") }
            }
        }
    }

    /** Opens on the last numbers, until the first pass is done. */
    fun open(now: Moment) {
        if (current.value != null) return
        val last = store.lastToday?.takeIf { it.stillOn(now, it.nights, Cal()) } ?: return
        current.compareAndSet(null, last)
    }

    /** After new band data. */
    fun soon() { asked.trySend(Unit) }
    fun refresh() { hurry.trySend(Unit); asked.trySend(Unit) }

    /** The cycle Recovery is compared in, for a woman who logs it. */
    var cycle: (Profile) -> com.wateen.shared.cycle.CycleModel? = { null }

    /** From setup; the iPhone's starting values (born 1995, 75 kg, 175 cm) until it's done. */
    fun person(now: Moment): Person = profile().let { p -> chosen(p.person(now, store.highestSeen)).copy(cycle = cycle(p), whoopWorkouts = store.whoop()?.workouts.orEmpty()) }

    /** A band alert that needs fresh numbers is on. */
    var watched: () -> Boolean = { false }

    /** After each time today is worked out. */
    var worked: (Today) -> Unit = {}
    /** After the last numbers are saved, for the widgets. */
    var written: () -> Unit = {}

    @Synchronized fun compute(now: Moment) {
        store.updateSkinTemps()
        tune(now)
        val t = Today.of(store, naps, person(now), now, Cal())
        if (t.highestSeen != store.highestSeen) store.highestSeen = t.highestSeen
        current.value = t
        done.value = true
        worked(t)
        // At most once a minute: new band data can work today out again every few seconds.
        if (kept == 0L || SystemClock.elapsedRealtime() - kept > 60_000) { kept = SystemClock.elapsedRealtime(); store.lastToday = t; written() }
        naps.news()?.let { store.naps = it }
    }

    /** WHOOP's own baseline sleep need, found in an import. */
    var need: (Double) -> Unit = {}

    /** After an import the numbers are fitted to it, then saved days are worked out again. */
    private fun tune(now: Moment) {
        if (demo) { WhoopTuning.current = WhoopTuning(); return }
        val cal = Cal(); val saved = store.tuned
        WhoopTuning.current = saved.tuning
        store.whoopAt?.let { at -> WhoopTuner.fit(saved, at, store, person(now), now, cal) }?.let { t -> store.tuned = t; WhoopTuner.need(t.tuning)?.let(need) }
        WhoopTuner.again(store.tuned, store, naps, person(now), now, cal)?.let { store.tuned = it }
    }

    /** Pull to refresh: done when it returns. */
    suspend fun refreshNow() = withContext(Dispatchers.Default) { try { compute(Moment.now()) } catch (e: Exception) { log("today couldn't be worked out: ${e.javaClass.simpleName}") } }

    /** An earlier day. Slow: it reads up to two days of records. */
    fun past(label: Moment, now: Moment): PastDay? = PastDay.of(store, naps, person(now), label, now, Cal())

    /** Today's cards, remembering the one on top as shown. */
    @Synchronized fun cards(t: Today, now: Moment, arabic: Boolean, battery: Int? = null, charging: Boolean = false, more: (InsightContext) -> InsightContext = { it }): List<InsightCard> {
        val cal = Cal()
        val before = store.insightMemory
        val (cards, after) = DailyInsights.stack(more(InsightContext.of(t, before, now, cal, HijriDate.of(now).isRamadan, person(now).sleepNeed, battery, charging)), before, now, cal) { duration(it, arabic) }
        if (after != before) store.insightMemory = after
        return cards
    }
    @Synchronized fun dismiss(id: String, now: Moment) { store.insightMemory = store.insightMemory.dismiss(id, now, Cal()) }

    /** Waits for a pass that is running, so it can't save what was just erased. */
    @Synchronized fun eraseAll() { naps.forget(); store.eraseAll(); kept = 0; current.value = null }

    private companion object { const val GAP = 5_000L; const val GAP_LISTENING = 30_000L; const val GAP_BACKGROUND = 600_000L; const val GAP_WATCHED = 300_000L }
}
