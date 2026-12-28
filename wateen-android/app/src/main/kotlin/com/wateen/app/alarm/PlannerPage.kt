package com.wateen.app.alarm

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.app.intro.IntroView
import com.wateen.app.pages.*
import com.wateen.app.settings.*
import com.wateen.shared.band.AlarmMode
import com.wateen.shared.band.Note
import com.wateen.shared.intake.CaffeineDose
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.cos
import kotlin.math.sin
import kotlinx.coroutines.launch

// SleepPlannerView.swift: tonight's bedtime for tomorrow's goal, the band alarm with its mode, and a wake time for each weekday.

private val pill = Tone(0xE4E8EC, 0x1B2026)

@Composable
fun PlannerPage(now: Moment, week: List<Double>, doses: List<CaffeineDose>) {
    val c = LocalChoices.current
    val tools = LocalAlarm.current
    val go = LocalGo.current
    val plan = c.plan(now, week, doses)
    // Past bedtime: bed is now, and the night is shorter than the goal.
    val late = now > plan.bedtime + 300.0; val bed = if (late) now else plan.bedtime
    var replay by remember { mutableStateOf(false) }
    var time by remember { mutableStateOf(false) }
    var schedule by remember { mutableStateOf(false) }
    var said by remember(tools.band) { mutableStateOf<Note?>(null) }
    val ground = Brush.verticalGradient(listOf(Tone(0xD5DCE2, 0x3A4650).now, Tone(0xEEF1F4, 0x0C0F12).now))
    FeatureIntro(IntroSet.SP)
    InnerPage("Sleep planner", behind = { Box(Modifier.fillMaxSize().background(ground)) }, titleView = {
        Row(Modifier.offset(x = 14.dp), Arrangement.spacedBy(0.dp), Alignment.CenterVertically) {
            Caps(tr("Sleep planner"), 15.0, lines = 1)
            Box(Modifier.size(44.dp).tap(tr("How it works")) { replay = true }, Alignment.Center) { Box(Modifier.size(20.dp).border(1.6.dp, Palette.brand.now, CircleShape), Alignment.Center) { Glyph(Icon.INFO, 14.dp, Palette.brand, 1.9.dp) } }
        }
    }) {
        Column(Modifier.fillMaxWidth().padding(top = 10.dp), Arrangement.spacedBy(16.dp)) {
            SleepDial(bed, plan.wake, late, Modifier.align(Alignment.CenterHorizontally))
            Row(Modifier.fillMaxWidth()) {
                BigTime(if (late) tr("Now") else plan.bedtime.clock, "In bed", Icon.MOON_SLEEP, Palette.sleep)
                Box(Modifier.align(Alignment.CenterVertically).size(1.dp, 44.dp).background(Palette.separator.now))
                BigTime(plan.wake.clock, "Wake up", Icon.SUN, if (late) Palette.recoveryLow else Palette.caution, late)
            }
            if (late) W(tr("In bed now, you get %@ less than your goal. Sleep soon, or set a later wake time.", hoursText(now.since(plan.bedtime) / 3600)), 14.0, color = Palette.text2, align = TextAlign.Center, modifier = Modifier.fillMaxWidth())

            Box(Modifier.padding(top = 12.dp)) { SectionLine("Tomorrow I want to") }
            val shelf = rememberScrollState(with(androidx.compose.ui.platform.LocalDensity.current) { (c.sleepGoal.ordinal * 158 - 100).coerceAtLeast(0).dp.roundToPx() })
            Row(Modifier.edges(16.dp).horizontalScroll(shelf).padding(horizontal = 16.dp).height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) { for (g in SleepGoal.entries) key(g) {
                val on = g == c.sleepGoal; val at = c.plan(now, week, doses, g)
                Column(Modifier.width(148.dp).fillMaxHeight().semantics { selected = on }.tap { c.sleepGoal = g }.background(if (on) Palette.sleep.now.copy(alpha = 0.16f) else Palette.card.now, cornered).border(if (on) 1.6.dp else 0.dp, if (on) Palette.sleep.now else Color.Transparent, cornered).padding(14.dp), Arrangement.spacedBy(4.dp)) {
                    W(tr(g.title), 15.0, FontWeight.SemiBold); W(tr(g.detail), 12.0, color = Palette.text2); Spacer(Modifier.weight(1f))
                    W(tr("Bed by %@", at.bedtime.clock), 13.0, FontWeight.SemiBold, if (on) Palette.sleep else Palette.text, Modifier.padding(top = 6.dp), lines = 1, shrinkTo = 0.7)
                }
            } }

            Box(Modifier.padding(top = 12.dp)) { SectionLine("Tonight") }
            Tonight(now, plan)
            NeedCard(c.sleepNeed, c.tonight(now), c.targetHours(week, now = now), plan.wake.since(plan.bedtime) / 3600)

            Box(Modifier.padding(top = 12.dp)) { SectionLine("Wake times this week") }
            WakeWeek(now, plan.wake) { schedule = true }

            Box(Modifier.padding(top = 12.dp)) { SectionLine("Alarm") }
            AlarmCard(now, { time = true }) { said = it }
            (said ?: tools.band)?.takeIf { it.key.isNotEmpty() }?.let { W(tr(it), 13.0, color = Palette.text2) }
        }
    }
    if (replay) FullSheet { IntroView(IntroSet.SP) { replay = false } }
    if (time) FullSheet { Sheet({ time = false }) { Column(Modifier.fillMaxWidth().padding(vertical = 12.dp), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) {
        SheetTitle("Wake by") { time = false }
        TimeWheels(c.alarmMinutes) { c.alarmMinutes = it }
        W(tr("The latest the alarm goes off. Days on your Schedule use their own time."), 13.0, color = Palette.text2, align = TextAlign.Center)
    } } }
    if (schedule) FullSheet { ScheduleSheet { schedule = false } }
}

/** As wide as the page's own edges, past the [side] it stands in from. */
private fun Modifier.edges(side: Dp) = layout { m, limits ->
    val s = side.roundToPx(); val w = limits.maxWidth + 2 * s
    val p = m.measure(limits.copy(minWidth = w, maxWidth = w)); layout(limits.maxWidth, p.height) { p.place(-s, 0) }
}

private val cornered = RoundedCornerShape(16.dp)

@Composable
private fun RowScope.BigTime(time: String, label: String, icon: Icon, color: Tone, lit: Boolean = false) = Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { Glyph(icon, 15.dp, color); Caps(tr(label), 12.0, Palette.text2, lines = 1) }
    W(time, 32.0, FontWeight.Bold, if (lit) color else Palette.text, face = Face.NUMBER, lines = 1, shrinkTo = 0.7)
}

/** A whole day round the clock, midnight at the top, with the night filled in and its length in the middle. */
@Composable
private fun SleepDial(bed: Moment, wake: Moment, late: Boolean, modifier: Modifier) {
    val cal = remember { Cal() }; val from = cal.minuteOfDay(bed) / 4f - 90; val sweep = (wake.since(bed) / 240).toFloat()
    val track = Palette.track.now; val tick = Palette.text3.now; val violet = Palette.sleep.now; val dawn = (if (late) Palette.recoveryLow else Palette.caution).now
    LeftToRight { Box(modifier.size(272.dp), Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val line = 30.dp.toPx(); val r = (size.minDimension - line) / 2; val o = Offset(center.x - r, center.y - r); val s = Size(2 * r, 2 * r)
            drawCircle(track, r, style = Stroke(line))
            fun spot(deg: Float, at: Float) = Offset(center.x + at * cos(Math.toRadians(deg.toDouble())).toFloat(), center.y + at * sin(Math.toRadians(deg.toDouble())).toFloat())
            for (h in 0 until 48) { val a = h * 7.5f - 90; val inner = r - line / 2 - 8.dp.toPx(); drawLine(tick.copy(alpha = if (h % 12 == 0) 0.9f else 0.35f), spot(a, inner), spot(a, inner - (if (h % 2 == 0) 6 else 3).dp.toPx()), 1.dp.toPx()) }
            // The colour starts at the bedtime end, so the brush is turned to it.
            rotate(from) { drawArc(Brush.sweepGradient(0f to violet, sweep / 360 * 0.7f to violet, sweep / 360 to dawn, sweep / 720 + 0.5f to dawn, sweep / 720 + 0.501f to violet, 1f to violet), 0f, sweep, false, o, s, style = Stroke(line, cap = StrokeCap.Round)) }
            for (a in listOf(from, from + sweep)) drawCircle(Color.Black.copy(alpha = 0.35f), line / 2 - 3.dp.toPx(), spot(a, r))
        }
        fun place(deg: Float, r: Float) = Modifier.offset((r * cos(Math.toRadians(deg.toDouble()))).dp, (r * sin(Math.toRadians(deg.toDouble()))).dp)
        Box(place(from, 121f)) { Glyph(Icon.MOON_SLEEP, 14.dp, always(0xFFFFFF)) }; Box(place(from + sweep, 121f)) { Glyph(Icon.SUN, 15.dp, always(0xFFFFFF), 1.8.dp) }
        val midnight = cal.startOfDay(bed)
        for (h in listOf(0, 6, 12, 18)) Box(place(h * 15f - 90, if (h % 12 == 0) 78f else 72f)) { W(hour(midnight + h * 3600.0, isArabic), 11.0, color = Palette.text2, lines = 1) }
        Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) { W(hoursText(wake.since(bed) / 3600), 27.0, FontWeight.Bold, face = Face.NUMBER, lines = 1); Caps(tr("Time in bed"), 10.0, Palette.text2, lines = 1) }
    } }
}

/** What to do and when, in order, from the last coffee to waking. */
@Composable
private fun Tonight(now: Moment, plan: com.wateen.shared.intake.SleepPlan) = Column(Modifier.fillMaxWidth().card(16.dp).padding(horizontal = 16.dp, vertical = 6.dp)) {
    val c = LocalChoices.current; val remind = LocalRemind.current
    val drinks = LocalProfile.current.caffeine; val cutoff = plan.coffeeCutoff; val left = plan.caffeineAtBedtime
    class Step(val icon: Icon, val color: Tone, val title: String, val note: String?, val time: Moment?, val word: String? = null)
    val steps = buildList {
        if (drinks) add(Step(Icon.CUP, Palette.nutrition, "Last coffee", if (left >= 1) tr("About %lld mg of caffeine will still be active at bedtime.", left.toInt()) else null, cutoff, if (cutoff == null) tr("None today") else if (cutoff <= now + 300.0) tr("Now at the latest") else null))
        add(Step(Icon.FORK, Palette.nutrition, "Last big meal", null, plan.lastMeal)); add(Step(Icon.BOOK, Palette.sleep, "Wind down", tr("Dim the lights and put the phone away."), plan.windDown))
        add(Step(Icon.BED, Palette.sleep, "In bed", null, plan.bedtime)); add(Step(Icon.ALARM, Palette.caution, "Wake up", null, plan.wake))
    }.sortedBy { it.time?.t ?: 0.0 }
    val rail = Palette.separator.now
    steps.forEachIndexed { i, s -> val gone = s.time != null && s.time < now && s.word == null
        Row(Modifier.fillMaxWidth().heightIn(min = 58.dp).drawBehind { val x = if (layoutDirection == androidx.compose.ui.unit.LayoutDirection.Rtl) size.width - 17.dp.toPx() else 17.dp.toPx(); if (i > 0) drawLine(rail, Offset(x, 0f), Offset(x, size.height / 2 - 17.dp.toPx()), 2.dp.toPx()); if (i < steps.lastIndex) drawLine(rail, Offset(x, size.height / 2 + 17.dp.toPx()), Offset(x, size.height), 2.dp.toPx()) }
            .graphicsAlpha(if (gone) 0.45f else 1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Box(Modifier.size(34.dp).background(s.color.now.copy(alpha = 0.18f), CircleShape), Alignment.Center) { Glyph(s.icon, 17.dp, s.color) }
            Column(Modifier.weight(1f).padding(vertical = 8.dp), Arrangement.spacedBy(2.dp)) { W(tr(s.title), 16.0, FontWeight.Medium); s.note?.let { W(it, 12.0, color = Palette.text2) } }
            W(s.word ?: s.time!!.clock, 16.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1)
        }
    }
    Rule()
    Row(Modifier.fillMaxWidth().heightIn(min = 54.dp), verticalAlignment = Alignment.CenterVertically) { W(tr("Wind-down reminder"), 15.0, modifier = Modifier.weight(1f)); Switch(c.windDown, Palette.sleep) { remind(it) } }
}

/** How the time in bed is made up. */
@Composable
private fun NeedCard(base: Double, tonight: com.wateen.shared.health.NightNeed?, target: Double, bed: Double) = Column(Modifier.fillMaxWidth().card(16.dp).padding(16.dp), Arrangement.spacedBy(12.dp)) {
    val c = LocalChoices.current; val need = tonight?.total ?: base
    W(tr("Why this long"), 17.0, FontWeight.SemiBold)
    @Composable fun line(title: String, value: String, strong: Boolean = false) = Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.SpaceBetween) { W(title, 15.0, if (strong) FontWeight.SemiBold else FontWeight.Normal, if (strong) Palette.text else Palette.text2, Modifier.weight(1f)); W(value, 15.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1) }
    StepLine("Your usual need", hoursText(base), { c.sleepNeed -= 0.25 }.takeIf { base > 6 }, { c.sleepNeed += 0.25 }.takeIf { base < 10 })
    if (tonight != null) {
        line(tr("Today's strain"), "+" + hoursText(tonight.strain)); line(tr("Sleep debt"), "+" + hoursText(tonight.debt))
        if (tonight.nap > 1 / 60.0) line(tr("Naps"), "−" + hoursText(tonight.nap))
        Rule(); line(tr("Tonight's need"), hoursText(need), true)
    }
    if (target < need - 0.01) line(tr("Your goal, %@", tr(c.sleepGoal.title)), "−" + hoursText(need - target))
    line(tr("Time to fall asleep"), "+" + hoursText(bed - target)); Rule(); line(tr("Time in bed"), hoursText(bed), true)
    W(tr(if (tonight != null) "Strain and naps update through the day. From bedtime the plan stays as it is until you wake." else "Strain, sleep debt and naps are added once the band has a recent night."), 12.0, color = Palette.text2)
}

/** The next seven mornings, each with its wake time. Touch one to change it. */
@Composable
private fun WakeWeek(now: Moment, next: Moment, all: () -> Unit) = Column(Modifier.fillMaxWidth().card(16.dp).padding(horizontal = 8.dp, vertical = 14.dp)) {
    val c = LocalChoices.current; val cal = remember { Cal() }; val arabic = isArabic
    var editing by remember { mutableStateOf<Moment?>(null) }
    val on = c.alarmOn || c.phoneAlarmOn
    Row(Modifier.fillMaxWidth()) { for (i in 0..6) key(i) {
        val day = cal.startOfDay(next, i); val d = cal.weekday(day); val own = c.wakeSchedule[d]; val at = own ?: c.usualWake
        val name = weekday(day, arabic, false); val time = minuteText(at)
        Column(Modifier.weight(1f).tap("$name. $time") { editing = day }.background(if (i == 0) Palette.sleep.now.copy(alpha = 0.16f) else Color.Transparent, RoundedCornerShape(12.dp)).padding(vertical = 10.dp).clearAndSetSemantics {}, Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
            Caps(if (arabic) name.removePrefix("ال") else name.take(3), if (arabic) 10.0 else 11.0, if (i == 0) Palette.sleep else Palette.text2, lines = 1, shrinkTo = 0.6)
            W(shortTime(cal.startOfDay(day) + at * 60.0).removePrefix("0"), 16.0, FontWeight.Bold, if (own != null) Palette.text else Palette.text2, face = Face.NUMBER, lines = 1)
            W(if (at < 720) (if (arabic) "ص" else "AM") else if (arabic) "م" else "PM", 10.0, color = Palette.text2)
        }
    } }
    Row(Modifier.padding(horizontal = 8.dp).padding(top = 6.dp).fillMaxWidth().tap(onClick = all).padding(vertical = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) { W(tr("Edit the whole week"), 15.0, FontWeight.SemiBold, Palette.sleep); Glyph(Icon.FORWARD, 12.dp, Palette.sleep, 2.dp) }
    W(tr(if (on) "The brighter times are your own; the alarm uses them. Other days use your usual time." else "The brighter times are your own. Other days use your usual time."), 12.0, color = Palette.text2, modifier = Modifier.padding(horizontal = 8.dp))
    editing?.let { day -> val d = cal.weekday(day); FullSheet { TimeSheet(weekday(day, arabic, false), c.wakeSchedule[d] ?: c.usualWake, { c.wakeSchedule = c.wakeSchedule + (d to it) }) { editing = null } } }
}

@Composable
private fun AlarmCard(now: Moment, time: () -> Unit, said: (Note) -> Unit) {
    val c = LocalChoices.current
    val tools = LocalAlarm.current
    val scope = rememberCoroutineScope()
    var buzzing by remember { mutableStateOf(false) }
    val by = c.wakeBy(now); val byText = minuteText(by); val early = minuteText((by - 30 + 1440) % 1440)
    val go = LocalGo.current
    Column(Modifier.fillMaxWidth().card(16.dp).padding(16.dp), Arrangement.spacedBy(16.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Column(Modifier.weight(1f).tap(enabled = c.alarmOn, onClick = time).graphicsAlpha(if (c.alarmOn) 1f else 0.5f)) { Caps(tr("Wake by"), 11.0, Palette.text2, lines = 1); W(byText, 36.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }
            Switch(c.alarmOn, Palette.recoveryHigh) { on -> if (on && c.alarmDays.isEmpty()) c.alarmDays = (1..7).toSet(); c.alarmOn = on }
        }
        Column(Modifier.graphicsAlpha(if (c.alarmOn) 1f else 0.5f), Arrangement.spacedBy(10.dp)) {
            W(tr("Choose your alarm mode"), 15.0, FontWeight.SemiBold)
            for (m in AlarmMode.entries) key(m) { val on = m == c.alarmMode; val locked = tools.nights < m.nightsNeeded; val shape = RoundedCornerShape(12.dp)
                Column(Modifier.fillMaxWidth().semantics { selected = on }.tap(enabled = c.alarmOn && !locked) { c.alarmMode = m }.background(if (on) Palette.sleep.now.copy(alpha = 0.18f) else Palette.text.now.copy(alpha = 0.05f), shape)
                    .border(if (on) 1.8.dp else 1.dp, if (on) Palette.sleep.now else Palette.text.now.copy(alpha = 0.12f), shape).padding(horizontal = 16.dp, vertical = 16.dp), Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) {
                    Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) { if (locked) Glyph(Icon.LOCK, 12.dp, Palette.text2); Caps(tr(m.title), 14.0, if (locked) Palette.text2 else Palette.text, lines = 1) }
                    W(if (locked) tr("Unlocks after %lld nights with the band.", m.nightsNeeded) else tr(m.short), 13.0, color = Palette.text2, align = TextAlign.Center)
                }
            }
        }
        W(when (c.alarmMode) {
            AlarmMode.EXACT -> tr("Wakes you at %@.", byText)
            AlarmMode.SLEEP_GOAL -> tr("Wakes you between %@ and %@ once you've slept your goal, or at %@ at the latest.", early, byText, byText)
            AlarmMode.GREEN -> tr("Wakes you between %@ and %@ once your recovery is in the green, or at %@ at the latest.", early, byText, byText)
        }, 14.0, color = Palette.text2)
        if (c.alarmMode != AlarmMode.EXACT) W(tr("Smart modes move the buzz earlier, never later, using what the band records tonight. The band must stay connected overnight; if it can't sync, it wakes you at your wake-by time."), 12.0, color = Palette.text2)
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) {
            Well(Icon.WAVEFORM, "Test buzz", Modifier.weight(1f), !buzzing) { scope.launch { buzzing = true; said(tools.test(c.alarmStrength.pattern)); buzzing = false } }
            Well(Icon.STOP, "Stop buzz", Modifier.weight(1f)) { scope.launch { said(tools.stop()) } }
        }
        Rule()
        Row(Modifier.fillMaxWidth().tap { go("alarmSettings") }.padding(vertical = 2.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            W(tr("Alarm settings"), 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f)); W(tr("Strength, repeat, iPhone alarm"), 13.0, color = Palette.text2, lines = 1, shrinkTo = 0.7); Glyph(Icon.FORWARD, 12.dp, Palette.text3, 2.dp)
        }
    }
}

/** A quiet filled button (WellButtonStyle). */
@Composable
fun Well(icon: Icon, title: String, modifier: Modifier = Modifier, enabled: Boolean = true, tap: () -> Unit) =
    Row(modifier.heightIn(min = 44.dp).graphicsAlpha(if (enabled) 1f else 0.5f).tap(enabled = enabled, onClick = tap).background(Palette.text.now.copy(alpha = 0.08f), RoundedCornerShape(10.dp)).padding(horizontal = 12.dp), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        Glyph(icon, 13.dp, Palette.text, 1.2.dp); Caps(tr(title), 12.0, lines = 1, shrinkTo = 0.7)
    }

@Composable
fun SheetTitle(title: String, done: (() -> Unit)? = null) = Box(Modifier.fillMaxWidth().heightIn(min = 32.dp)) {
    W(tr(title), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center))
    done?.let { Box(Modifier.align(Alignment.CenterEnd).tap(onClick = it).padding(6.dp)) { W(tr("Done"), 17.0, FontWeight.SemiBold, Palette.brand) } }
}

/** A wake time per weekday. The alarm uses it by itself. */
@Composable
fun ScheduleSheet(close: () -> Unit) = TallSheet(close) {
    val c = LocalChoices.current
    val cal = remember { Cal() }
    var times by remember { mutableStateOf(c.wakeSchedule) }
    var editing by remember { mutableStateOf<Int?>(null) }
    val sunday = remember { Moment(1_798_000_000.0).let { cal.addingDays(it, 1 - cal.weekday(it)) } }
    Box(Modifier.fillMaxWidth().padding(bottom = 14.dp)) {
        Box(Modifier.tap(onClick = close).padding(6.dp)) { W(tr("Cancel"), 17.0, color = Palette.brand) }
        W(tr("Schedule"), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center))
        Box(Modifier.align(Alignment.CenterEnd).tap { c.wakeSchedule = times; close() }.padding(6.dp)) { W(tr("Save"), 17.0, FontWeight.SemiBold, Palette.brand) }
    }
    for (d in weekdays()) {
        val at = times[d]
        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            W(weekday(cal.addingDays(sunday, d - 1), isArabic, false), 17.0, modifier = Modifier.weight(1f))
            if (at != null) Box(Modifier.tap { editing = d }.padding(6.dp)) { W(minuteText(at), 17.0, FontWeight.SemiBold, Palette.brand, lines = 1) }
            Switch(at != null, Palette.recoveryHigh) { on -> times = if (on) times + (d to c.usualWake) else times - d }
        }
        Rule()
    }
    W(tr("Days that are off use your usual wake time (%@). The alarm and tonight's bedtime follow the next day's time.", minuteText(c.usualWake)), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 14.dp))
    editing?.let { d -> FullSheet { TimeSheet(weekday(cal.addingDays(sunday, d - 1), isArabic, false), times[d] ?: c.usualWake, { times = times + (d to it) }) { editing = null } } }
}

/** One line for the mode's card. */
private val AlarmMode.short get() = when (this) { AlarmMode.EXACT -> "Wake up at a set time."; AlarmMode.SLEEP_GOAL -> "Wake up once you've reached your sleep goal."; AlarmMode.GREEN -> "Wake up once your Recovery is green." }
