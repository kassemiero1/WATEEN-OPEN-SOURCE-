package com.wateen.app.home

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationCompat
import com.wateen.app.MainActivity
import com.wateen.app.R
import com.wateen.app.band.BandStore
import com.wateen.app.design.*
import com.wateen.app.food.*
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.LocalProfile
import com.wateen.app.settings.LocalSettings
import com.wateen.app.settings.TodaySection
import com.wateen.shared.faith.FastingDay
import com.wateen.shared.health.InstantResponse
import com.wateen.shared.health.Today
import com.wateen.shared.intake.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.exp

// Home's own cards under WHOOP's, and its + menu (TodayView.swift, RamadanViews.swift, ResponseCenter.swift).

/** Heart rate after today's coffee and meals, worked out once each. */
class Responses(private val store: BandStore) {
    var found by mutableStateOf(emptyMap<Double, InstantResponse>()); private set
    /** Only once the 90 minutes after have passed. Reads the band's data, so not on the main thread. */
    fun check(times: List<Moment>, now: Moment) {
        val due = times.filter { now.since(it) > 5400 && it.t !in found }
        if (due.isEmpty()) return
        val all = store.records(due.min() - 3700.0, due.max() + 5500.0)
        val new = due.mapNotNull { t -> InstantResponse.evaluate(t, all)?.let { t.t to it } }
        if (new.isNotEmpty()) found = found + new
    }
}

class MoreData(val today: Today?, val now: Moment, val bpm: Int?, val paired: Boolean, val responses: Map<Double, InstantResponse>, val look: (com.wateen.shared.health.DetectedWorkout) -> Mine.Look, val sleepPlan: SleepPlan)

@Composable
fun HomeMore(m: MoreData) {
    val food = LocalFood.current; val p = LocalProfile.current; val c = LocalChoices.current; val now = m.now; val cal = remember(now) { Cal() }; val arabic = isArabic
    val all = food.entries.all; val today = all.on(now, cal)
    val water = today.water(); val meals = today.filter { it.kind == IntakeEntry.MEAL }; val kcal = meals.sumOf { it.amount }; val protein = meals.sumOf { it.protein ?: 0.0 }
    fun hidden(s: TodaySection) = c.on(s.hide, s.hidden)
    SectionTitle(tr("More from Wateen"), Modifier.padding(top = 26.dp))
    Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(17.dp)) {
        W(bothDates(now, arabic, p.hijriShift, p.hijri), 15.0, color = Palette.text2)
        if (m.paired && m.today != null && m.today.night == null && m.today.nights.isNotEmpty() && cal.minuteOfDay(now) in 300 until 900) Box14 {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Glyph(Icon.MOON_SLEEP, 25.dp, Palette.caution, 1.8.dp)
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    W(tr("No sleep recorded last night"), 16.0, FontWeight.SemiBold)
                    W(tr("Was Wateen stopped, or the band off? Keep Wateen running at night, and allow it to work in the background."), 14.0, color = Palette.body)
                }
            }
        }
        if (p.fasting(now, cal)) {
            // Water since the last iftar: the eating window runs past midnight.
            val fast = p.fast(now, cal); val from = if (fast.state == FastingDay.State.EATING) fast.iftar - 86400.0 else cal.startOfDay(now)
            RamadanCard(fast, now, all.filter { it.kind == IntakeEntry.WATER && it.date >= from && it.date <= now }.sumOf { it.amount }, p.waterGoal)
        }
        if (!hidden(TodaySection.BRIEFING)) Briefing(m, all, water, kcal)
        if (!hidden(TodaySection.RESPONSES)) Reactions(today, m.responses)
        if (!hidden(TodaySection.BODY)) Body(m)
        if (!hidden(TodaySection.FUEL)) Fuel(kcal, protein, water)
        if (!hidden(TodaySection.TIMELINE)) { W(tr("Timeline"), 21.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 9.dp)); Timeline(m, today, cal) }
    }
}

@Composable
private fun Box14(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth().card(14.dp).padding(14.dp), Arrangement.spacedBy(10.dp), content = content)
@Composable private fun Head(title: String) = Caps(tr(title), 12.0, spread = 0.12)

@Composable
private fun Evidence(kind: Claim, text: String, note: String? = null) = Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp)) {
    ClaimChip(kind)
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { W(text, 14.0); if (note != null) W(note, 13.0, color = Palette.text2) }
}

@Composable
private fun Briefing(m: MoreData, all: List<IntakeEntry>, water: Double, kcal: Double) = Box14 {
    val p = LocalProfile.current; val c = LocalChoices.current; val now = m.now; val arabic = isArabic; val cal = Cal()
    val model = CaffeineModel(c.halfLife); val doses = all.doses.filter { it.time > now - model.lookback }; val left = model.amount(now, doses); val clear = model.timeBelow(c.sleepSafe, now, doses)
    val r = m.today?.recovery; val night = m.today?.night; val safe = c.sleepSafe.toInt()
    Head("Today's briefing")
    W(tr(if (r != null) "Here's how your body is doing today." else if (night != null) "Sleep is recorded. Recovery starts once Wateen knows your baseline." else "Your recovery, sleep and strain start after your first night with the band."), 15.0, FontWeight.SemiBold)
    if (r != null && !c.hideRecovery) Evidence(Claim.ESTIMATE, tr("Recovery %lld%%.", r.score) + " " + tr(if (r.hrvZ >= 0) "HRV is above your baseline." else "HRV is below your baseline.") + " " + tr(if (r.rhrZ <= 0) "Resting heart rate is at or below it." else "Resting heart rate is above it."),
        r.tempDelta?.takeIf { night?.liveOnly != true && abs(it) >= 0.5 }?.let { tr("Skin temperature is %@° from your normal.", signed(it)) })
    if (p.caffeine && left >= 1) Evidence(Claim.ESTIMATE, tr("About %lld mg of caffeine is still active.", left.roundedInt()), clear?.let {
        val days = cal.daysBetween(cal.startOfDay(now), cal.startOfDay(it))
        if (it <= now) tr("Already below the %lld mg sleep-safe level.", safe) else if (days >= 2) tr("Stays above %lld mg for more than a day.", safe) else tr(if (days == 0) "Below %lld mg from about %@." else "Below %lld mg from about %@ tomorrow.", safe, timeText(it, arabic))
    })
    if (water > 0 || kcal > 0) Evidence(Claim.MEASURED, tr("Logged so far: %@ of water, %lld kcal.", water(water), kcal.toInt()))
    Evidence(Claim.ESTIMATE, tr("Bed by %@ for your sleep need.", timeText(m.sleepPlan.bedtime, arabic)), if (!p.caffeine) null else m.sleepPlan.coffeeCutoff?.let { tr("Last coffee by %@.", timeText(it, arabic)) } ?: tr("No more coffee today if you want to sleep well."))
    if ((!p.caffeine || left < 1) && water == 0.0 && kcal == 0.0) Evidence(Claim.MEASURED, tr("Nothing logged yet today."))
}

/** Measured once each, never called a cause. */
@Composable
private fun Reactions(today: List<IntakeEntry>, found: Map<Double, InstantResponse>) {
    val mine = today.filter { it.kind != IntakeEntry.WATER }.mapNotNull { e -> found[e.date.t]?.let { e to it } }
    if (mine.isEmpty()) return
    Box14 {
        Head("How your body responded")
        for ((e, r) in mine) Evidence(Claim.MEASURED, sentence(r, foodName(e.label)))
        W(tr("One event is a measurement, not a pattern. Lab looks for patterns over weeks."), 12.0, color = Palette.text3)
    }
}
@Composable
private fun sentence(r: InstantResponse, label: String): String {
    val d = abs(r.deltaBPM).roundedInt(); val b = r.beforeRMSSD; val a = r.afterRMSSD
    return (if (!r.isNotable) tr("No clear heart-rate change after %@ (within %lld bpm of the hour before).", label, maxOf(d, 1))
        else tr(if (r.deltaBPM > 0) "Resting heart rate rose %lld bpm in the 90 minutes after %@, compared with the hour before." else "Resting heart rate fell %lld bpm in the 90 minutes after %@, compared with the hour before.", d, label)) +
        if (b != null && a != null && abs(a - b) / b >= 0.15) " " + tr("HRV went from %lld to %lld ms.", b.toInt(), a.toInt()) else ""
}

/** Heart rate now (resting when it isn't live), HRV and your usual range. */
@Composable
private fun Body(m: MoreData) = Box14(Modifier.tap(onClick = opens("vitals"))) {
    val n = m.today?.night; val rest = n?.restingHR
    @Composable fun number(title: String, v: Int?, unit: String, end: Boolean) = Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(4.dp), if (end) Alignment.End else Alignment.Start) {
        Caps(tr(title), 11.0, Palette.text2, spread = 0.12)
        Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) { W(v?.toString() ?: "—", 22.0, FontWeight.Bold, if (v == null) Palette.text3 else Palette.text, Modifier.alignByBaseline(), face = Face.NUMBER); W(tr(unit), 12.0, color = Palette.text2, modifier = Modifier.alignByBaseline()) }
    }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { number(if (m.bpm == null) "Resting HR" else "Heart rate", m.bpm ?: rest?.roundedInt(), "bpm", false); number("HRV", n?.rmssd?.roundedInt(), "ms", true) }
    val v = m.today?.baseline?.lnRMSSD; val r = m.today?.baseline?.restingHR
    if (v != null && r != null) W(tr("Your usual: HRV %lld–%lld ms, resting HR %lld–%lld bpm.", exp(v.mean - v.sd).toInt(), exp(v.mean + v.sd).toInt(), (r.mean - r.sd).toInt(), (r.mean + r.sd).toInt()), 13.0, color = Palette.text2)
    else W(tr(if (m.paired) "Your usual range appears after 3 nights with the band." else "Live heart rate and your usual range appear once the band is paired."), 13.0, color = Palette.body)
}

@Composable
private fun Fuel(kcal: Double, protein: Double, water: Double) = Box14 {
    val p = LocalProfile.current; val food = LocalFood.current; val go = LocalGo.current
    Head("Fuel")
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
        @Composable fun part(v: String, of: String, face: Face = Face.TEXT) = Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.dp)) { W(v, 22.0, FontWeight.Bold, face = face, lines = 1); W(of, 12.0, color = Palette.text2, lines = 1) }
        part(grouped(kcal), tr("of %lld kcal", p.kcalGoal.toInt()), Face.NUMBER); part(tr("%lld g", protein.roundedInt()), tr("of %lld g protein", p.proteinGoal.toInt())); part(water(water), tr("of %@ water", water(p.waterGoal)))
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        @Composable fun key(icon: Icon, title: String, label: String, tap: () -> Unit) = Row(Modifier.weight(1f).heightIn(min = 44.dp).tap(label, onClick = tap).background(Palette.text.now.copy(alpha = 0.08f), RoundedCornerShape(10.dp)), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Glyph(icon, 16.dp, Palette.text, 2.dp); Caps(title, 12.0, lines = 1) }
        key(Icon.FORK, tr("Meal"), tr("Meal")) { go("meal") }
        key(Icon.DROP, tr("250 ml"), tr("Log 250 millilitres of water")) { food.water(250.0) }
    }
}

private class Event(val at: Moment, val color: Tone, val title: String, val detail: String?, val icon: Icon? = null, val change: Double? = null)

/** What happened today in order, with a line for now. */
@Composable
private fun Timeline(m: MoreData, today: List<IntakeEntry>, cal: Cal) {
    val arabic = isArabic; val start = cal.startOfDay(m.now); val n = m.today?.night
    val rows = buildList {
        for (e in today) {
            val r = m.responses[e.date.t]?.takeIf { it.isNotable }?.deltaBPM; val name = foodName(e.label)
            add(when (e.kind) {
                IntakeEntry.WATER -> Event(e.date, always(0x5EC8F2), name, tr("%lld ml", e.amount.roundedInt()), null, r)
                IntakeEntry.CAFFEINE -> Event(e.date, always(0xF2C200), name, tr("%lld mg caffeine", e.amount.toInt()), null, r)
                else -> Event(e.date, always(0xF2C200), name, tr("%lld kcal", e.amount.roundedInt()).let { k -> e.protein?.let { tr("%@, %@", k, tr("%lld g protein", it.toInt())) } ?: k }, null, r)
            })
        }
        if (n != null && n.outOfBed >= start - 6 * 3600.0) {
            if (n.inBed >= start) add(Event(n.inBed, Palette.sleep, tr("In bed"), tr("Sleep started"), Icon.MOON))
            add(Event(if (n.outOfBed < start) start else n.outOfBed, Palette.sleep, tr("Woke up"), tr("%@ asleep", lasting(n.asleepMinutes)), Icon.SUN))
        }
        for (w in m.today?.workouts.orEmpty()) { val l = m.look(w); add(Event(w.start, Palette.activity, l.title, tr("%@ · strain %@", lasting(w.minutes), decimal(w.strain)), l.icon)) }
        add(Event(m.now, Palette.text, tr("Now"), if (today.isEmpty()) tr("Logs you add today appear on this line.") else null))
    }.sortedBy { it.at }
    Column(Modifier.fillMaxWidth().card().padding(horizontal = 16.dp, vertical = 6.dp)) {
        for (e in rows) Row(Modifier.fillMaxWidth().padding(vertical = 9.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp)) {
            W(timeText(e.at, arabic), 12.0, color = Palette.text2, modifier = Modifier.width(62.dp), lines = 1, shrinkTo = 0.8)
            Box(Modifier.padding(top = 3.dp).size(10.dp).background(e.color.now, CircleShape))
            Column(Modifier.weight(1f), Arrangement.spacedBy(1.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { e.icon?.let { Glyph(it, 18.dp, Palette.text) }; W(e.title, 15.0, if (e.at == m.now) FontWeight.Bold else FontWeight.SemiBold) }
                e.detail?.let { W(it, 12.0, color = Palette.text2) }
                e.change?.let { d -> Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) { ClaimChip(Claim.MEASURED); W(tr("HR %@%lld bpm after", if (d > 0) "+" else "−", abs(d).roundedInt()), 12.0, FontWeight.SemiBold, Palette.heartRate) } }
            }
        }
    }
}

/** The countdown to iftar or the end of suhoor as a lasting notification, which the lock screen shows (LiveActivities on the iPhone). */
class FastNotice(private val context: Context) {
    private val notices get() = context.getSystemService(NotificationManager::class.java)
    val running get() = notices.activeNotifications.any { it.tag == TAG }
    fun stop() = notices.cancel(TAG, 6)
    fun show(d: FastingDay, now: Moment, w: Words) {
        val fasting = d.state == FastingDay.State.FASTING; val end = if (fasting) d.iftar else d.fastStart
        notices.createNotificationChannel(NotificationChannel(TAG, w.tr("Ramadan"), NotificationManager.IMPORTANCE_DEFAULT).apply { setSound(null, null); enableVibration(false); lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC })
        notices.notify(TAG, 6, NotificationCompat.Builder(context, TAG).setSmallIcon(R.drawable.notice_mark).setContentTitle(w.tr(if (fasting) "Iftar" else "Suhoor ends"))
            .setContentText(w.tr(if (fasting) "Fasting since %@" else "Eat and drink before %@", timeText(d.fastStart, w.arabic)))
            .setOngoing(true).setOnlyAlertOnce(true).setSilent(true).setVisibility(NotificationCompat.VISIBILITY_PUBLIC).setShowWhen(true).setWhen((end.t * 1000).toLong()).setUsesChronometer(true).setChronometerCountDown(true).setTimeoutAfter((end.since(now) * 1000).toLong().coerceAtLeast(1000))
            .setContentIntent(PendingIntent.getActivity(context, 6, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)).build())
    }
    private companion object { const val TAG = "fasting" }
}
val LocalFast = staticCompositionLocalOf<FastNotice?> { null }

@Composable
fun RamadanCard(d: FastingDay, now: Moment, water: Double, goal: Double) {
    FeatureIntro(IntroSet.RA)
    val lock = LocalFast.current; val words = LocalWords.current; val tools = LocalSettings.current; val arabic = isArabic
    var shown by remember(now) { mutableStateOf(lock?.running == true) }
    val fasting = d.state == FastingDay.State.FASTING
    Card(12.dp) {
        CardTitle(if (fasting) "Fasting" else "Ramadan · eating window", Icon.MOON_STARS, Palette.ai)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            W(lasting((maxOf(0.0, d.nextChange.since(now)) / 60).toInt().toDouble()), 28.0, FontWeight.Bold, face = Face.NUMBER, modifier = Modifier.alignByBaseline())
            W(tr(if (fasting) "to iftar" else "until suhoor ends"), 15.0, color = Palette.text2, modifier = Modifier.alignByBaseline())
        }
        val part = d.progress
        if (part != null) {
            BoxWithConstraints(Modifier.fillMaxWidth().height(8.dp).background(Palette.track.now, CircleShape)) {
                val pink = listOf(hex(0xFF5ED9), hex(0xC04BE0), hex(0x8A5CFF))
                Box(Modifier.width(maxOf(8.dp, maxWidth * part.coerceIn(0.0, 1.0).toFloat())).fillMaxHeight().background(Brush.horizontalGradient(if (arabic) pink.reversed() else pink), CircleShape))
            }
            W(tr("Iftar at %@.", timeText(d.iftar, arabic)), 13.0, color = Palette.text2)
        } else {
            val need = maxOf(0.0, goal - water)
            W(if (need > 0) tr("Suhoor ends at %@. About %@ of water to go, spread across the evening.", timeText(d.fastStart, arabic), water(need)) else tr("Suhoor ends at %@. Water goal reached.", timeText(d.fastStart, arabic)), 13.0, color = Palette.text2)
        }
        WideButton(if (shown) "Remove from Lock Screen" else "Show on Lock Screen", if (shown) Icon.CLOSE else Icon.LOCK) {
            if (shown) { lock?.stop(); shown = false } else { tools.notices(); lock?.show(d, now, words); shown = lock != null }
        }
    }
}

/** What the + by My Day offers. */
@Composable
internal fun AddMenu(close: () -> Unit) {
    val go = LocalGo.current; val food = LocalFood.current; val words = LocalWords.current; val caffeine = LocalProfile.current.caffeine
    var drinks by remember { mutableStateOf(false) }
    if (drinks) DropMenu(close, CaffeinePreset.all.map { p -> Line(words.tr("%@, %lld mg", words.tr(p.name), p.milligrams.roundedInt())) { food.caffeine(p.milligrams, p.name) } } + listOf(null, Line(words.tr("Custom amount or time…")) { go("caffeine") }))
    else DropMenu({ if (!drinks) close() }, listOfNotNull(
        Line(words.tr("Journal"), Icon.BOOK_CLOSED) { go("journal") }, Line(words.tr("Meal"), Icon.FORK) { go("meal") }, Line(words.tr("Water, 250 ml"), Icon.DROP) { food.water(250.0) },
        if (caffeine) Line(words.tr("Caffeine"), Icon.CUP, stays = true) { drinks = true } else null,
        Line(words.tr("Add activity"), Icon.PLUS_CIRCLE) { go("addActivity") }, Line(words.tr("Start activity"), Icon.STOPWATCH) { go("live") }, Line(words.tr("Strength Trainer"), Icon.DUMBBELL) { go("strength") }))
}
