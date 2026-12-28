package com.wateen.app.band

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.wateen.app.WateenApp
import com.wateen.shared.band.BandAlertInputs
import com.wateen.shared.band.BandAlertKind
import com.wateen.shared.band.BandAlertMemory
import com.wateen.shared.band.BandAlertRules
import com.wateen.shared.band.BandCommand
import com.wateen.shared.band.BandReply
import com.wateen.shared.band.HapticPattern
import com.wateen.shared.band.Note
import com.wateen.shared.band.TapLearner
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** An alert that buzzed, or tried to. */
@Serializable data class Fired(val kind: BandAlertKind, val at: Moment, val sent: Boolean)

/** Wateen's own alerts on the band (BandAlertCenter.swift). Everything here runs on the main thread. */
class BandAlertCenter(private val app: WateenApp) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val c get() = app.choices
    private val json = Json { ignoreUnknownKeys = true }
    private inline fun <reified T> read(key: String, start: T): T = c.text(key)?.let { runCatching { json.decodeFromString<T>(it) }.getOrNull() } ?: start

    var recent by mutableStateOf(read("bandAlerts.recent", emptyList<Fired>())); private set
    private var lastCheck: Moment? = null

    /** Buzzes one at a time and always sends the stop: the band can loop forever without it. */
    private val turn = Mutex()
    suspend fun play(p: HapticPattern, seconds: Double): BandReply = turn.withLock {
        val r = app.band.ask(BandCommand.RunHaptics(p))
        if (r == BandReply.Done) { delay((seconds * 1000).toLong()); app.band.ask(BandCommand.StopHaptics) }
        r
    }
    suspend fun stop() { app.band.ask(BandCommand.StopHaptics) }

    /** After each heart rate message (at most once a minute), or when today's numbers or the battery changed. */
    fun check(force: Boolean = false) {
        if (app.demo) return
        val on = BandAlertKind.entries.filter { c.on(onKey(it)) }.toSet()
        val now = Moment.now()
        if (on.isEmpty() || !force && lastCheck?.let { now.since(it) < 60 } == true) return
        lastCheck = now
        val before = read("bandAlerts.memory", BandAlertMemory())
        val (kind, after) = BandAlertRules.due(inputs(now), on, before)
        if (after != before) c.text("bandAlerts.memory", json.encodeToString(after))
        if (kind != null) scope.launch {
            val sent = play(c.buzz(kind).pattern, c.buzz(kind).seconds) == BandReply.Done
            recent = (listOf(Fired(kind, now, sent)) + recent).take(10)
            c.text("bandAlerts.recent", json.encodeToString(recent))
        }
    }

    private fun inputs(now: Moment): BandAlertInputs {
        val t = app.insights.today.value; val cal = Cal(); val band = app.band.current.value.band
        // Tonight's bed time from the sleep goal and wake time, with 15 minutes to fall asleep.
        val wake = c.wakeMinutes(now, cal)
        val bed = (wake - (c.targetHours(app.waker.week, now = now) * 60).toInt() - 15).mod(1440)
        return BandAlertInputs(now, (bed - 30).mod(1440), t?.stress?.points.orEmpty(), t?.strain?.strain, c.strainTarget(t?.recovery?.score), t?.workouts.orEmpty(), band.battery, band.charging,
            BandAlertRules.inQuietHours(cal.minuteOfDay(now), bed, wake))
    }

    suspend fun test(k: BandAlertKind): Note = said(play(c.buzz(k).pattern, c.buzz(k).seconds), "Sent to the band.")
    fun said(r: BandReply, done: String): Note = when (r) {
        BandReply.Done -> Note(done)
        BandReply.ListenOnly -> Note("Benchmark mode is on, so Wateen sends nothing to the band. Turn on \"Buzz during benchmark mode\" below.")
        BandReply.NotConnected -> Note("Not connected to the band.")
        BandReply.Timeout -> Note("The band didn't answer in time.")
        is BandReply.Rejected -> Note("The band refused it (code %@).", "${r.code}")
    }

    // MARK: Double-tap. How the band reports one isn't documented, so Wateen learns the message that only comes while tapping.

    enum class Learning { IDLE, STILL, TAPPING }
    var phase by mutableStateOf(Learning.IDLE); private set
    var log by mutableStateOf(emptyList<String>()); private set
    var lastTap by mutableStateOf<Moment?>(null); private set
    var learned by mutableStateOf(c.text("bandTaps.signature")); private set
    private val still = mutableListOf<String>(); private val tapping = mutableListOf<String>()

    fun saw(sign: String) = when (phase) {
        Learning.STILL -> { still += sign; log = log + "still  $sign" }
        Learning.TAPPING -> { tapping += sign; log = log + "tap    $sign" }
        Learning.IDLE -> if (sign == learned) tapped() else Unit
    }
    private fun tapped() {
        lastTap = Moment.now()
        val ring = app.waker.ring.value
        // The wake alarm only ends with the check: a tap half asleep doesn't count.
        if (ring?.check == true) return
        scope.launch { stop() }
        if (ring != null) app.waker.finish()
    }

    /** Both halves buzz the same way, so what the buzz itself causes is never taken for a tap. */
    suspend fun learn(): Note {
        if (phase != Learning.IDLE) return Note("")
        log = emptyList(); still.clear(); tapping.clear()
        try {
            phase = Learning.STILL; long(10.0); delay(2000)
            phase = Learning.TAPPING; long(15.0); delay(1000)
        } finally { phase = Learning.IDLE }
        val sign = TapLearner.learn(still, tapping)
        if (sign != null) { learned = sign; c.text("bandTaps.signature", sign) }
        return when {
            sign != null -> Note("Learned. Double-tap now stops the band's buzz and a ringing iPhone alarm (event %@).", sign)
            tapping.isEmpty() -> Note("The band sent nothing while you tapped. It may only report taps during its own alarm. Try again after a band alarm test, or keep the Stop button.")
            else -> Note("No event showed up only while tapping, so nothing was saved. Try again, tapping firmly 3 times.")
        }
    }
    // Taps may still be reported without a buzz: keep listening.
    private suspend fun long(seconds: Double) { if (play(HapticPattern(listOf(47, 152), repeats = 7), seconds) != BandReply.Done) delay((seconds * 1000).toLong()) }
    fun forget() { learned = null; lastTap = null; c.text("bandTaps.signature", null) }

    companion object { fun onKey(k: BandAlertKind) = "bandAlerts.on.${k.key}" }
}
