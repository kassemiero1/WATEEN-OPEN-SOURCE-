package com.wateen.app.home

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import androidx.core.app.NotificationCompat
import com.wateen.app.MainActivity
import com.wateen.app.R
import com.wateen.app.WateenApp
import com.wateen.app.design.decimal
import com.wateen.app.design.duration
import com.wateen.app.settings.Notice
import com.wateen.shared.band.NotifyOnce
import com.wateen.shared.band.OffWrist
import com.wateen.shared.health.DetectedWorkout
import com.wateen.shared.health.RecoveryScore
import com.wateen.shared.health.Today
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt

/** Phone notifications from what the band measured (SmartNotices, MorningSummary, StressSummary, OffWristReminder). Each goes out once for what it's about. */
class SmartNotices(private val app: WateenApp) {
    private val c get() = app.choices
    private val offWrist = OffWrist()

    private fun on(k: Notice) = c.on(k.key, true)
    /** True the first time this day is seen for [name]. */
    private fun once(name: String, day: Double): Boolean = NotifyOnce.daily(day, c.number("notice.last.$name")).also { if (it) c.number("notice.last.$name", day) }
    private fun stretch(name: String, start: Moment, end: Moment): Boolean {
        val (send, last) = NotifyOnce.stretch(start.t, end.t, c.number("notice.lastEnd.$name"))
        c.number("notice.lastEnd.$name", last)
        return send
    }

    /** Each time today is worked out. */
    fun check(t: Today, now: Moment = Moment.now()) {
        if (app.demo) return
        val cal = Cal(); val w = app.words; val day = cal.startOfDay(now).t
        fun long(minutes: Double) = duration(minutes, w.arabic)

        val nap = t.nap
        if (nap != null && on(Notice.NAP) && now.since(nap.end) < 3 * 3600 && stretch("nap", nap.start, nap.end))
            send(Notice.NAP, w.tr("Your %@ nap today lowered tonight's sleep need. Open Sleep to see tonight's plan.", long(nap.minutes)), "sleep")

        val s = t.strain?.strain; val target = c.strainTarget(t.recovery?.score)
        if (s != null && target != null) {
            val range = decimal(target.start, 0) + "–" + decimal(target.endInclusive, 0)
            if (s > target.endInclusive) { if (on(Notice.STRAIN_OVER) && once("strainOver", day)) send(Notice.STRAIN_OVER, w.tr("Strain is %@, past today's target of %@. More now adds to what your body has to recover from tonight.", decimal(s), range), "strain") }
            else if (s >= target.start && on(Notice.STRAIN_REACHED) && once("strainReached", day)) send(Notice.STRAIN_REACHED, w.tr("Strain is %@, inside today's target of %@.", decimal(s), range), "strain")
        }

        val work = t.workouts.lastOrNull { now.since(it.end) < 90 * 60 }
        if (work != null && on(Notice.ACTIVITY) && stretch("activity", work.start, work.end)) {
            val name = when (work.guess) { DetectedWorkout.Guess.RUN -> "Run"; DetectedWorkout.Guess.WALK -> "Walk"; DetectedWorkout.Guess.WORKOUT -> "Workout" }
            send(Notice.ACTIVITY, w.tr("%@ for %@, average heart rate %@ bpm, Strain %@. Open Wateen to see it.", w.tr(name), long(work.minutes), decimal(work.avgHR, 0), decimal(work.strain)), "activity/${work.start.t}")
        }

        val p = t.stress?.latest; val v = p?.value
        if (v != null && on(Notice.HIGH_STRESS) && cal.minuteOfDay(now) in 8 * 60 until 22 * 60 && v >= 2.5 && !p.active && now.since(p.time) < 20 * 60 && once("highStress", day))
            send(Notice.HIGH_STRESS, w.tr("Your stress is %@ of 3. A few minutes of slow breathing in Stress Monitor can bring it down.", decimal(v)), "stress")
        morning(t, now, cal)
    }

    /** Once a day, only for a night Wateen measured this morning. */
    private fun morning(t: Today, now: Moment, cal: Cal) {
        val night = t.night ?: return; val r = t.recovery ?: return
        if (!c.on(Notice.RECOVERY_READY) || night.isImported || !cal.sameDay(night.outOfBed, now) || now.since(night.outOfBed) >= 6 * 3600 || !once("recoveryReady", cal.startOfDay(night.outOfBed).t)) return
        val w = app.words
        val advice = when (r.level) { RecoveryScore.Level.HIGH -> "ready to push"; RecoveryScore.Level.MEDIUM -> "train with care"; RecoveryScore.Level.LOW -> "take it easy" }
        send("recovery.ready", w.tr("Recovery ready"), if (c.hideRecovery) w.tr("Open Wateen to see how you slept and recovered.") else w.tr("Recovery %lld%%, %@. You slept %@.", r.score, w.tr(advice), duration(night.asleepMinutes, w.arabic)), "recovery")
    }

    /** Low battery: once until it's charged or above 40%. */
    fun battery(percent: Double?, charging: Boolean) {
        val b = percent ?: return
        val sent = "notify.smart.lowBattery.sent"
        if (charging || b > 40) { if (c.on(sent)) c.turn(sent, false); return }
        if (!on(Notice.LOW_BATTERY) || b > 20 || c.on(sent)) return
        c.turn(sent, true)
        send(Notice.LOW_BATTERY, app.words.tr("%lld%% left. Charge it before bed so tonight is recorded.", b.roundedInt()), "device", sound = true)
    }

    fun beat(bpm: Int, charging: Boolean, now: Moment) {
        if (!c.on(Notice.OFF_WRIST, true)) return offWrist.startOver()
        val w = app.words
        if (offWrist.beat(bpm, charging, now)) send("offwrist", w.tr("Your band is off your wrist"), w.tr("Put it back on so tonight's sleep and tomorrow's recovery stay complete."), "device")
        else if (bpm in 25..230) app.getSystemService(NotificationManager::class.java).cancel("offwrist", 4)
    }

    /** At 9 PM. */
    fun evening() {
        if (!c.on(Notice.STRESS_EVENING)) return
        val w = app.words; val d = app.insights.today.value?.stress; val average = d?.average
        send("stress.evening", w.tr("Today's stress"), if (average != null) w.tr("Average %@ while still, %@ in high stress. A 3-minute breathing session can help you wind down.", decimal(average), duration(d.highMinutes, w.arabic))
            else w.tr("Open Wateen to see today's stress and try a short breathing session."), "stress")
    }

    private fun send(k: Notice, body: String, page: String, sound: Boolean = false) = send(k.key, app.words.tr(k.title), body, page, sound)
    private fun send(id: String, title: String, body: String, page: String, sound: Boolean = false) {
        val words = app.words; val notices = app.getSystemService(NotificationManager::class.java)
        val channel = if (sound) "battery" else "updates"
        notices.createNotificationChannel(if (sound) NotificationChannel(channel, words.tr("Band battery low"), NotificationManager.IMPORTANCE_DEFAULT)
            else NotificationChannel(channel, words.tr("Updates from your band"), NotificationManager.IMPORTANCE_LOW))
        notices.notify(id, 4, NotificationCompat.Builder(app, channel).setSmallIcon(R.drawable.notice_mark).setContentTitle(title).setContentText(body).setStyle(NotificationCompat.BigTextStyle().bigText(body)).setAutoCancel(true)
            // Health numbers stay off the lock screen when the phone hides private notices.
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(PendingIntent.getActivity(app, 0, Intent(app, MainActivity::class.java).setAction("page/$page"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build())
    }
}
