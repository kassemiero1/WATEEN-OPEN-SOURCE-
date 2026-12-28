package com.wateen.app.settings

import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.core.content.edit
import com.wateen.shared.band.AlarmMode
import com.wateen.shared.band.AlarmStrength
import com.wateen.shared.band.BandAlertKind
import com.wateen.shared.band.BuzzStyle
import com.wateen.shared.band.WakeTimes
import com.wateen.shared.health.StrainPlanner
import com.wateen.app.home.DashMetric
import com.wateen.shared.health.NightNeed
import com.wateen.shared.health.TonightNeed
import com.wateen.shared.intake.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.properties.ReadWriteProperty
import kotlin.reflect.KProperty

/**
 * What the person chose in the pages and Settings: names, starting values and stored words as on the iPhone
 * (SettingsKey, SleepGoals.swift). Pages that read one are drawn again when it changes.
 */
class Choices(private val prefs: SharedPreferences) {
    /** Each setting's starting value, which says how it's saved. */
    val types = HashMap<String, Any>()
    val saved: Map<String, Any?> get() = prefs.all
    var sleepNeed by Live("sleep.needHours", 8.0)
    /** Minutes after midnight. */
    var usualWake by Live("sleep.usualWakeMinutes", 7 * 60)
    var windDown by Live("sleep.windDownReminder", false)
    var sleepGoalKey by Live("sleep.goal", SleepGoal.PERFORM.key)
    /** "1=420;7=540": weekday (1 is Sunday) and minutes. */
    private var wakeDays by Live("sleep.wakeSchedule", "")
    var halfLife by Live("caffeine.halfLifeHours", 5.0)
    var sleepSafe by Live("caffeine.sleepThresholdMG", 50.0)

    var alarmOn by Live("alarm.on", false)
    var alarmMinutes by Live("alarm.minutesOfDay", 7 * 60)
    /** One bit per weekday, 1 shl 1 for Sunday; none: it rings once. */
    private var alarmMask by Live("alarm.weekdayMask", 0)
    private var strengthKey by Live("alarm.strength", AlarmStrength.STRONG.key)
    private var modeKey by Live("alarm.mode", AlarmMode.EXACT.key)
    var phoneAlarmOn by Live("alarm.phoneOn", false)
    /** The alarm only ends with the breathing check. */
    var breathCheck by Live("alarm.breathCheck", true)
    /** The barcode kept by the sink. */
    var sinkCode by Live("alarm.sinkCode", "")

    /** The new design; off is the earlier look. */
    var newDesign by Live("ui.newDesign", true)
    var strainTargetOn by Live("strain.targetOn", true)
    var ownStrainGoal by Live("strain.ownGoal", 0.0)
    var breathSessions by Live("achievements.breathSessions", 0)
    var streakCelebrated by Live("streak.celebrated", 0)
    private var celebratedList by Live("achievements.celebrated", "")
    /** How far each achievement was when it was last celebrated; null before the first look. */
    var celebrated: Map<String, Int>?
        get() = celebratedList.takeIf { it.isNotEmpty() }?.split(';')?.mapNotNull { p -> p.substringAfterLast('=').toIntOrNull()?.let { p.substringBeforeLast('=') to it } }?.toMap()
        set(v) { celebratedList = v.orEmpty().entries.joinToString(";") { "${it.key}=${it.value}" } }
    var howHidden by Live("stress.howItWorksHidden", false)
    /** You've opened your first Wateen Age. */
    var ageRevealed by Live("wateenAge.revealed", false)
    var ageSettlingHidden by Live("wateenAge.settlingHidden", false)
    var ageHidden by Live("hide.wateenAge", false)
    /** The share of your weight that isn't fat; 0 is not set. */
    var leanMass by Live("profile.leanMassPct", 0.0)

    /** Your own max heart rate; 0 is automatic. */
    var maxHR by Live("hr.maxUser", 0.0)
    private var manualZones by Live("hr.manualZones", "")
    /** The bpm each zone starts at, set by hand. */
    var zoneBounds: List<Double>?
        get() = manualZones.split(',').mapNotNull { it.toDoubleOrNull() }.takeIf { it.size == 5 }
        set(v) { manualZones = v.orEmpty().joinToString(",") { "${it.toInt()}" } }

    var sleepGoal: SleepGoal
        get() = SleepGoal.entries.firstOrNull { it.key == sleepGoalKey } ?: SleepGoal.PERFORM
        set(v) { sleepGoalKey = v.key }
    var wakeSchedule: Map<Int, Int>
        get() = wakeDays.split(';').mapNotNull { p -> p.split('=').takeIf { it.size == 2 }?.let { (d, m) -> (d.toIntOrNull() ?: return@let null) to (m.toIntOrNull() ?: return@let null) } }.toMap()
        set(v) { wakeDays = v.entries.joinToString(";") { "${it.key}=${it.value}" } }

    var alarmDays: Set<Int>
        get() = alarmMask.let { m -> (1..7).filter { m and (1 shl it) != 0 }.toSet() }
        set(v) { alarmMask = v.sumOf { 1 shl it } }
    var alarmStrength: AlarmStrength
        get() = AlarmStrength.entries.firstOrNull { it.key == strengthKey } ?: AlarmStrength.STRONG
        set(v) { strengthKey = v.key }
    var alarmMode: AlarmMode
        get() = AlarmMode.entries.firstOrNull { it.key == modeKey } ?: AlarmMode.EXACT
        set(v) { modeKey = v.key }
    val alarmTimes get() = WakeTimes(alarmMinutes, alarmDays, wakeSchedule)
    /** Minutes after midnight on the next morning: the Schedule's time for that day, else the alarm's. */
    fun wakeBy(now: Moment, cal: Cal = Cal()): Int = morning(now, cal, alarmMinutes)

    /** Minutes after midnight of the next wake: the alarm if one is on and rings within a day, otherwise your usual time. */
    fun wakeMinutes(now: Moment, cal: Cal = Cal()): Int {
        if (alarmOn || phoneAlarmOn) alarmTimes.next(now, cal)?.let { if (it.since(now) < 26 * 3600) return cal.minuteOfDay(it) }
        return morning(now, cal, usualWake)
    }
    private fun morning(now: Moment, cal: Cal, usual: Int): Int {
        val morning = if (cal.minuteOfDay(now) < 4 * 60) now else cal.addingDays(now, 1)
        return wakeSchedule[cal.weekday(morning)] ?: usual
    }
    /** Tonight's need with today's strain, the sleep debt and naps; null without a recent night from the band. */
    private var tonightSaved by Live("sleep.tonight", "")
    private val tonightRead by androidx.compose.runtime.derivedStateOf { if (tonightSaved.isEmpty()) null else runCatching { kotlinx.serialization.json.Json.decodeFromString<TonightNeed>(tonightSaved) }.getOrNull() }
    fun tonight(now: Moment): NightNeed? = tonightRead?.at(now, sleepNeed)
    /** After today is worked out. True when bedtime moved. */
    fun note(need: NightNeed?, now: Moment, slept: Moment? = null): Boolean {
        val old = tonightRead; val next = TonightNeed.next(old, need, now, plan(now, emptyList(), emptyList()).wake, slept)
        if (next == old) return false
        tonightSaved = next?.let { kotlinx.serialization.json.Json.encodeToString(it) } ?: ""
        return next?.bed != old?.bed
    }

    /** Hours to aim for tonight. [week]: hours asleep on the last nights. */
    fun targetHours(week: List<Double>, goal: SleepGoal = sleepGoal, now: Moment = Moment.now()): Double {
        val need = tonight(now)?.total ?: sleepNeed
        if (goal != SleepGoal.IMPROVE) return need * goal.share
        return if (week.isEmpty()) need else minOf(need, week.average() + 0.5)
    }
    fun plan(now: Moment, week: List<Double>, doses: List<CaffeineDose>, goal: SleepGoal = sleepGoal): SleepPlan {
        val m = CaffeineModel(halfLife)
        return SleepPlan.of(now, wakeMinutes(now), targetHours(week, goal, now), m, doses.filter { it.time > now - m.lookback }, sleepSafe)
    }

    // Switches that only need a name: pages seen, notifications, hidden sections.
    private val switches = mutableStateMapOf<String, Boolean>()
    fun on(key: String, start: Boolean = false): Boolean = switches[key] ?: prefs.getBoolean(key, start)
    fun turn(key: String, on: Boolean) { switches[key] = on; prefs.edit { putBoolean(key, on) } }
    /** Small things to remember that no page shows. */
    fun number(key: String): Double = prefs.getString("n.$key", null)?.toDoubleOrNull() ?: 0.0
    fun number(key: String, v: Double) = prefs.edit { putString("n.$key", v.toString()) }
    fun text(key: String): String? = prefs.getString("t.$key", null)
    fun text(key: String, v: String?) = prefs.edit { putString("t.$key", v) }

    /** Today's Strain target: from Recovery when there is one, else your own goal; null when switched off. */
    fun strainTarget(recovery: Int?): ClosedFloatingPointRange<Double>? =
        if (!strainTargetOn) null else if (recovery != null) StrainPlanner.target(recovery) else ownStrainGoal.takeIf { it > 0 }?.let { maxOf(0.0, it - 0.5)..minOf(21.0, it + 0.5) }

    /** "automatic", "light" or "dark". */
    var appearance by Live("ui.appearance", "automatic")
    var appIcon by Live("ui.appIcon", "automatic")
    /** The rows of My Dashboard, by their saved names. */
    var dashboard by Live("dashboard.metrics", DashMetric.START.joinToString(",") { it.key })
    val board: List<DashMetric> get() = dashboard.split(',').mapNotNull { k -> DashMetric.entries.firstOrNull { it.key == k } }
    /** Every introduction shows once more. */
    fun introsAgain() { val seen = (prefs.all.keys + switches.keys).filter { it.startsWith("intro3.seen.") }; for (k in seen) turn(k, false) }
    val hideRecovery get() = on("hide.recoverySleep")
    val hideWeight get() = on("hide.weightBody")
    val hideJournal get() = on("today.hide.journal")

    /** The buzz pattern of one of the band's alerts. */
    fun buzz(k: BandAlertKind): BuzzStyle = styles[k] ?: BuzzStyle.entries.firstOrNull { it.name == prefs.getString("bandAlerts.style.${k.key}", null) } ?: k.defaultStyle
    fun buzz(k: BandAlertKind, s: BuzzStyle) { styles[k] = s; prefs.edit { putString("bandAlerts.style.${k.key}", s.name) } }
    private val styles = mutableStateMapOf<BandAlertKind, BuzzStyle>()

    @Suppress("UNCHECKED_CAST")
    private inner class Live<T : Any>(val key: String, val start: T) : ReadWriteProperty<Any?, T> {
        init { types[key] = start }
        private var now by mutableStateOf(when (start) {
            is Boolean -> prefs.getBoolean(key, start); is Int -> prefs.getInt(key, start); is String -> prefs.getString(key, start) ?: start
            is Double -> prefs.getString(key, null)?.toDoubleOrNull() ?: start; else -> error(key)
        } as T)
        override fun getValue(thisRef: Any?, property: KProperty<*>) = now
        override fun setValue(thisRef: Any?, property: KProperty<*>, value: T) {
            now = value
            prefs.edit { when (value) { is Boolean -> putBoolean(key, value); is Int -> putInt(key, value); is String -> putString(key, value); is Double -> putString(key, value.toString()) } }
        }
    }
}

enum class SleepGoal(val key: String, val title: String, val detail: String, val share: Double) {
    PEAK("peak", "Peak", "100% of your sleep need", 1.0), PERFORM("perform", "Perform", "85% of your sleep need", 0.85), GET_BY("getBy", "Get by", "70% of your sleep need", 0.7),
    CONSISTENCY("consistency", "Consistency", "Same bed and wake time every day", 1.0), IMPROVE("improve", "Improve my sleep", "30 minutes more than last week, up to your need", 1.0),
}

val LocalChoices = staticCompositionLocalOf<Choices> { error("no choices") }
/** Setup's answers, as they are now. */
val LocalProfile = staticCompositionLocalOf { Profile() }
