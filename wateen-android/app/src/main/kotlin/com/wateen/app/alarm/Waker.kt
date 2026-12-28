package com.wateen.app.alarm

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import com.wateen.app.MainActivity
import com.wateen.app.R
import com.wateen.app.WateenApp
import com.wateen.app.design.duration
import com.wateen.shared.band.AlarmMode
import com.wateen.shared.band.AlarmStrength
import com.wateen.shared.band.BandAlarmRecord
import com.wateen.shared.band.BandCommand
import com.wateen.shared.band.BandReply
import com.wateen.shared.band.HapticPattern
import com.wateen.shared.band.Note
import com.wateen.shared.health.Baseline
import com.wateen.shared.health.Epoch
import com.wateen.shared.health.RecoveryScore
import com.wateen.shared.health.SleepAnalyzer
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/**
 * The wake alarm (AlarmView, WakeLoop and PhoneAlarm on the iPhone): on the band, which holds it itself, and on this
 * phone through Android's own alarm clock. With the check on it rings until the check is done, for an hour at most.
 * Everything here runs on the main thread.
 */
class Waker(private val app: WateenApp) {
    /** An alarm ringing now, or a try-out from the Alarm page. */
    data class Ring(val since: Moment, val check: Boolean, val band: Boolean, val practice: Boolean = false)

    private val saved = app.getSharedPreferences("alarm", Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val clock = app.getSystemService(AlarmManager::class.java)
    private val siren = Siren(app)
    private val choices get() = app.choices
    // Still ringing when Android stopped the app: it goes on.
    private val current = MutableStateFlow(saved.getString("since", null)?.toDoubleOrNull()?.let { Ring(Moment(it), saved.getBoolean("check", true), saved.getBoolean("band", false)) }?.takeIf { fresh(it) })
    val ring: StateFlow<Ring?> = current
    private var loop: Job? = null

    init {
        // The band clears an alarm once it fires, and one set before pairing never reached it: set it again after every sync.
        scope.launch { app.band.current.map { it.band.lastSync }.distinctUntilChanged().drop(1).collect { if (choices.alarmOn && it != null) setBand() } }
    }

    private fun fresh(r: Ring) = Moment.now().since(r.since) in 0.0..LIMIT

    // MARK: On the band

    private val bandLock = Mutex()
    /** Puts the saved alarm on the band, or takes it off. */
    suspend fun setBand(): Note = bandLock.withLock {
        if (!choices.alarmOn) return@withLock said(app.band.ask(BandCommand.DisableAlarm(1)), "Alarm cleared on the band.")
        val now = Moment.now()
        val next = choices.alarmTimes.next(now) ?: return@withLock Note("No upcoming time.")
        val at = smart(next, now)
        // Buzzes for a minute, or the band's longest (two) when it should keep going; then it stops on its own.
        fun command(p: HapticPattern) = BandCommand.SetAlarm(BandAlarmRecord(1, at, p, if (choices.phoneAlarmOn && choices.breathCheck) 120 else 60))
        var reply = app.band.ask(command(choices.alarmStrength.pattern))
        if (reply is BandReply.Rejected && choices.alarmStrength == AlarmStrength.MAX) reply = app.band.ask(command(HapticPattern.strong))
        said(reply, "Saved on the band.")
    }

    /** Smart modes move the buzz earlier, from what the band has recorded tonight. */
    private suspend fun smart(base: Moment, now: Moment): Moment {
        val mode = choices.alarmMode
        if (mode == AlarmMode.EXACT || now < base - 3.5 * 3600) return base
        return withContext(Dispatchers.Default) {
            val nights = app.realStore.nights()
            val need = choices.targetHours(nights.takeLast(7).map { it.asleepMinutes / 60 }, now = now)
            val cal = Cal(); val midnight = cal.startOfDay(now)
            val from = if (cal.minuteOfDay(now) < 720) midnight - 6 * 3600.0 else midnight + 18 * 3600.0
            val tonight = app.realStore.choice.night(Epoch.build(app.realStore.records(from, now)))?.takeIf { it.inBed >= from && now.since(it.outOfBed) < 20 * 60 }
            val green = mode == AlarmMode.GREEN && tonight != null && (RecoveryScore.of(tonight, Baseline(nights.filter { it.outOfBed < tonight.inBed }), need)?.score ?: 0) >= 67
            mode.fire(base, now, nights.size, tonight?.inBed, need, green)
        }
    }

    /** Buzzes for a few seconds. The band can loop forever without the stop. */
    suspend fun test(pattern: HapticPattern = choices.alarmStrength.pattern): Note {
        val reply = app.band.ask(BandCommand.RunHaptics(pattern))
        if (reply == BandReply.Done) { delay(4000); app.band.ask(BandCommand.StopHaptics) }
        return said(reply, "Sent to the band.")
    }
    suspend fun stopBuzz(): Note = said(app.band.ask(BandCommand.StopHaptics), "Stopped.")

    private fun said(r: BandReply, done: String) = when (r) {
        BandReply.Done -> Note(done)
        BandReply.NotConnected -> Note("Saved in Wateen. It goes to the band once it's paired.")
        BandReply.ListenOnly -> Note("Benchmark mode is on, so Wateen sends nothing to the band. Use the Whoop app's alarm this month.")
        BandReply.Timeout -> Note("The band didn't answer in time.")
        is BandReply.Rejected -> Note("The band refused it (code %@).", "${r.code}")
    }

    // MARK: On this phone

    private fun timer(word: String) = PendingIntent.getBroadcast(app, 0, Intent(app, Timers::class.java).setAction(word), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun exact() = Build.VERSION.SDK_INT < 31 || clock.canScheduleExactAlarms()

    /** Sets the next alarm and tonight's reminders from the saved choices. Safe to call at any time; it says how it went. */
    fun schedule(): Note {
        val now = Moment.now()
        val next = if (choices.alarmOn || choices.phoneAlarmOn) choices.alarmTimes.next(now) else null
        if (next == null) clock.cancel(timer(WAKE))
        else if (choices.phoneAlarmOn && exact()) clock.setAlarmClock(AlarmManager.AlarmClockInfo((next.t * 1000).toLong(), open("alarm")), timer(WAKE))
        // Only the band rings: this phone just notes that a one-time alarm is over.
        else clock.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, ((next.t + if (choices.phoneAlarmOn) 0.0 else 90.0) * 1000).toLong(), timer(WAKE))
        remind(now)
        val notices = app.getSystemService(NotificationManager::class.java)
        return when {
            !choices.phoneAlarmOn -> Note("Phone alarm off.")
            !exact() -> Note("Allow Alarms for Wateen in Settings to use the iPhone alarm.")
            !notices.areNotificationsEnabled() -> Note("Allow notifications for Wateen, so the alarm can open the check over the lock screen.")
            Build.VERSION.SDK_INT >= 34 && !notices.canUseFullScreenIntent() -> Note("Allow full-screen notifications for Wateen, so the alarm can open the check over the lock screen.")
            else -> Note("Phone alarm set. It rings even in Silent mode.")
        }
    }

    /** The time has come. */
    fun fired() {
        if (choices.phoneAlarmOn) begin(Ring(Moment.now(), choices.breathCheck, choices.alarmOn))
        // No days picked: it rang once.
        if (choices.alarmDays.isEmpty()) { choices.phoneAlarmOn = false; choices.alarmOn = false }
        schedule()
    }

    private fun begin(r: Ring) {
        if (current.value?.practice == false) return
        saved.edit { putString("since", r.since.t.toString()); putBoolean("check", r.check); putBoolean("band", r.band) }
        // A try-out turns into the real one.
        current.value = r
        carryOn()
    }

    /** Rings, now or again after Android restarted the app. */
    fun carryOn() {
        if (current.value == null) return
        siren.start()
        if (current.value?.practice != true) try { ContextCompat.startForegroundService(app, Intent(app, WakeService::class.java)) } catch (e: IllegalStateException) { app.log.add("alarm in the background refused: ${e.javaClass.simpleName}") }
        if (loop?.isActive == true) return
        loop = scope.launch {
            var turn = 0
            while (isActive) {
                val r = current.value ?: break
                if (!fresh(r)) { finish(); break }
                // Short buzzes that end by themselves, again and again: if the phone drops out, the band goes quiet.
                // Nobody has published which pattern is strongest on the band, so they take turns.
                if (r.band) {
                    val p = if (choices.alarmStrength == AlarmStrength.GENTLE) HapticPattern.gentle else if (++turn % 2 == 0) HapticPattern.max else HapticPattern.strong
                    launch { app.band.ask(BandCommand.RunHaptics(HapticPattern(p.effects, repeats = minOf(p.repeats, 6)))) }
                }
                delay(4000)
            }
        }
    }

    fun soften(on: Boolean) = siren.soften(on)

    /** Awake: everything stops. */
    fun finish() {
        val r = current.value ?: return
        current.value = null
        saved.edit { remove("since") }
        siren.stop(); loop?.cancel()
        app.stopService(Intent(app, WakeService::class.java))
        // Twice: a buzz sent just before may still be on its way.
        if (r.band) scope.launch { stopBuzz(); delay(2000); if (current.value == null) stopBuzz() }
    }

    /** "Try the breathing check": the same sound and buzz, and it can be closed. */
    fun practise() {
        if (current.value == null) { current.value = Ring(Moment.now(), check = true, band = choices.alarmOn, practice = true); carryOn() }
        app.startActivity(Intent(app, WakeActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
    fun endPractice() { if (current.value?.practice == true) finish() }

    private fun open(page: String) = PendingIntent.getActivity(app, 0, Intent(app, MainActivity::class.java).setAction("page/$page"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    // MARK: Reminders before bed

    /** Wind-down half an hour before bed, and at bedtime that the band is recording. */
    private fun remind(now: Moment) {
        val bed = choices.plan(now, week, app.food.doses).bedtime
        for ((word, at, on) in listOf(Triple(WIND_DOWN, bed - 30 * 60.0, choices.windDown), Triple(RECORDING, bed, app.memory.address != null), Triple(EVENING, Cal().startOfDay(now) + 21 * 3600.0, choices.on(com.wateen.app.settings.Notice.STRESS_EVENING)))) {
            if (!on) { clock.cancel(timer(word)); continue }
            var t = at
            while (t <= now + 1.0) t = Cal().addingDays(t, 1)
            clock.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, (t.t * 1000).toLong(), timer(word))
        }
    }
    /** Hours asleep on the last nights, from the last time today was worked out. */
    val week: List<Double> get() = app.insights.today.value?.nights.orEmpty().takeLast(7).map { it.asleepMinutes / 60 }

    fun reminder(word: String) {
        if (word == EVENING) { app.notices.evening(); schedule(); return }
        val words = app.words
        val (title, body) = if (word == WIND_DOWN) words.tr("Time to wind down") to words.tr("Lights low, screens away. Bed in 30 minutes for %@ of sleep before you wake.", duration(choices.targetHours(week) * 60, words.arabic))
            else words.tr("Wateen is recording tonight") to words.tr("Keep the band on, and the phone nearby.")
        val notices = app.getSystemService(NotificationManager::class.java)
        notices.createNotificationChannel(NotificationChannel("reminders", words.tr("Reminders"), NotificationManager.IMPORTANCE_DEFAULT).apply { description = words.tr("Wind-down and recording reminders before bed.") })
        notices.notify(word, 3, NotificationCompat.Builder(app, "reminders").setSmallIcon(R.drawable.notice_mark).setContentTitle(title).setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body)).setAutoCancel(true).setContentIntent(open("alarm")).build())
        schedule()
    }

    companion object {
        const val WAKE = "wake"; const val WIND_DOWN = "winddown"; const val RECORDING = "recording"; const val EVENING = "evening"
        /** It gives up after an hour, so a phone left at home doesn't ring all day. */
        const val LIMIT = 3600.0
    }
}

/** Android's alarm clock calls this. */
class Timers : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val waker = (c.applicationContext as WateenApp).waker
        when (val word = i.action) { Waker.WAKE -> waker.fired(); null -> {}; else -> waker.reminder(word) }
    }
}
