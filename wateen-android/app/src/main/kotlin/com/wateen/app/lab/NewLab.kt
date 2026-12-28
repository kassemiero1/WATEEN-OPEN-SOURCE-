package com.wateen.app.lab

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.food.LocalFood
import com.wateen.app.journal.LocalJournal
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.bakeoff.*
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// NewLab.swift: the new design's Lab (Settings, App settings, New design). One page, no tabs: a target that shows
// how close Wateen is to WHOOP, what affects you, your experiments and your trends. Everything else is one tap away.

/** null while it is worked out. */
@Composable
private fun closeNumbers(given: List<CloseNumber>?): List<CloseNumber>? {
    val lab = LocalLab.current
    return produceState(given, lab.imported) { if (given == null) value = withContext(Dispatchers.Default) { lab.close(Moment.now()) } }.value
}

private val good get() = Palette.recoveryHigh
private val Closeness.tone get() = when (this) { Closeness.VERY, Closeness.NEAR -> Palette.recoveryHigh; Closeness.APART -> Palette.caution; Closeness.WAITING -> Palette.text2 }

@Composable
fun NewLab(n: LabNumbers, share: () -> Unit, given: List<CloseNumber>? = null, patterns: List<PatternResult>? = null) {
    val go = LocalGo.current; val lab = LocalLab.current; val now = remember { Moment.now() }
    var starting by remember { mutableStateOf(false) }
    TabPage("Lab", trailing = { BarButton(Icon.SHARE, tr("Export your log as CSV"), tap = share) }, gap = 12.dp, side = 16.dp, top = 8.dp) {
        TargetCard(closeNumbers(given), lab.imported != null || given != null)
        Head("What affects you", "See all") { go("impacts") }
        Affects(patterns)
        Head("Your experiment", "New", plus = true) { starting = true }
        val mine = lab.experiments.all
        val nights by produceState(emptyList<SleepNight>(), mine) { value = withContext(Dispatchers.IO) { lab.savedNights() } }
        if (mine.isEmpty()) Box(Modifier.fillMaxWidth().card(18.dp).padding(16.dp)) { W(tr("Try one change for two weeks, like no caffeine after 2 PM, and Wateen compares those nights with the two weeks before."), 14.0, color = Palette.text2) }
        for (e in mine.asReversed()) Trial(e, nights, now) { go("impacts") }
        Head("Trends", "All") { go("trends") }
        Column(Modifier.fillMaxWidth().card(18.dp).padding(horizontal = 16.dp)) {
            TrendRow("HRV", "ms", n.nights.mapNotNull { it.rmssd }, Palette.hrv) { go("trend/HRV") }; Rule()
            TrendRow("Resting HR", "bpm", n.nights.mapNotNull { it.restingHR }, Palette.heartRate) { go("trend/RESTING_HR") }; Rule()
            TrendRow("Recovery", "%", n.recoveries, good) { go("trend/RECOVERY") }
        }
        Column(Modifier.padding(top = 12.dp).fillMaxWidth().card(18.dp).padding(horizontal = 16.dp)) {
            LineRow("Learn") { go("learn") }; Rule()
            LineRow("Your data") { go("labData") }
        }
    }
    if (starting) FullSheet { NewExperiment({ starting = false }) { e -> lab.experiments.change { it + e }; starting = false } }
}

@Composable
private fun Head(title: String, link: String, plus: Boolean = false, tap: () -> Unit) = Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 12.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
    W(tr(title), 21.0, FontWeight.SemiBold, modifier = Modifier.weight(1f).semantics { heading() })
    Row(Modifier.heightIn(min = 48.dp).tap(onClick = tap), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Caps(tr(link), 12.0, lines = 1); Glyph(if (plus) Icon.PLUS else Icon.FORWARD, 10.dp, Palette.text, 2.4.dp) }
}

@Composable
private fun LineRow(title: String, detail: String? = null, tap: () -> Unit) = Row(Modifier.fillMaxWidth().tap(onClick = tap).heightIn(min = 56.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
    W(tr(title), 15.5, FontWeight.SemiBold, modifier = Modifier.weight(1f)); if (detail != null) W(detail, 13.0, color = Palette.text2, align = TextAlign.End); Glyph(Icon.FORWARD, 12.dp, Palette.text2, 2.dp)
}

@Composable
private fun TrendRow(title: String, unit: String, values: List<Double>, tone: Tone, tap: () -> Unit) = Row(Modifier.fillMaxWidth().tap(onClick = tap).heightIn(min = 60.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
    W(tr(title), 15.5, FontWeight.SemiBold, modifier = Modifier.weight(1f), lines = 1, shrinkTo = 0.8)
    if (values.size >= 2) MiniLine(values.takeLast(9), tone.now)
    Row(Modifier.widthIn(min = 74.dp), Arrangement.spacedBy(3.dp, Alignment.End)) {
        W(values.lastOrNull()?.let { "${it.roundedInt()}" } ?: "—", 22.0, FontWeight.Bold, if (values.isEmpty()) Palette.text3 else Palette.text, Modifier.alignByBaseline(), Face.NUMBER, lines = 1)
        if (values.isNotEmpty()) W(tr(unit), 13.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1)
    }
    Glyph(Icon.FORWARD, 12.dp, Palette.text2, 2.dp)
}

@Composable
private fun MiniLine(v: List<Double>, color: Color) = LeftToRight { Canvas(Modifier.size(96.dp, 34.dp)) {
    val lo = v.min(); val hi = v.max(); val e = 5.dp.toPx()
    val at = v.mapIndexed { i, y -> Offset(e + (size.width - 2 * e) * i / v.lastIndex, if (hi > lo) size.height - e - (size.height - 2 * e) * ((y - lo) / (hi - lo)).toFloat() else size.height / 2) }
    at.zipWithNext { a, b -> drawLine(color, a, b, 2.4.dp.toPx(), StrokeCap.Round) }
    drawCircle(color, 4.dp.toPx(), at.last())
} }

// The target

/** A number's place around the target, and the side its name goes on. */
private val spots = mapOf(BakeoffMetric.restingHR to (300 to -1), BakeoffMetric.hrv to (28 to 1), BakeoffMetric.skinTemp to (120 to 1), BakeoffMetric.recovery to (62 to 1), BakeoffMetric.respiratoryRate to (205 to -1),
    BakeoffMetric.sleepTime to (248 to -1), BakeoffMetric.strain to (318 to -1), BakeoffMetric.deepMin to (166 to 1), BakeoffMetric.calories to (92 to 1))
private val BakeoffMetric.short get() = when (this) { BakeoffMetric.sleepTime -> "Sleep"; BakeoffMetric.strain -> "Strain"; BakeoffMetric.skinTemp -> "Skin temp"; BakeoffMetric.respiratoryRate -> "Breathing rate"; else -> title }

@Composable
private fun TargetCard(all: List<CloseNumber>?, imported: Boolean) {
    val go = LocalGo.current; val w = LocalWords.current
    val on = all.orEmpty().filter { CloseRule.limit(it.metric)?.target == true && it.miss != null }
    val near = on.count { it.closeness == Closeness.VERY || it.closeness == Closeness.NEAR }
    val dots = on.map { Triple(it.metric, it.distance!!, it.metric.tint.now) }
    Column(Modifier.fillMaxWidth().tap(onClick = { go(if (imported) "close" else "whoopImport") }).card(18.dp).padding(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) { Caps(tr("How close to WHOOP"), 13.0, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 12.dp, Palette.text2, 2.dp) }
        W(if (on.isNotEmpty()) tr("%lld of %lld numbers are close", near, on.size) else if (!imported) tr("Compare with your WHOOP") else if (all == null) tr("Comparing your nights…") else tr("Not enough nights yet"), 22.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 6.dp))
        Target(dots)
        W(if (on.isNotEmpty()) tr("The nearer to the middle, the closer Wateen is to WHOOP.") else if (!imported) tr("Bring in your WHOOP export, and Wateen shows how close each of its numbers is.")
            else if (all == null) "" else tr("It fills in once Wateen and WHOOP have both measured %lld of the same days.", CloseRule.MIN_DAYS), 13.0, color = Palette.text2, modifier = Modifier.fillMaxWidth(), align = TextAlign.Center)
        if (on.isNotEmpty()) {
            Rule(Modifier.padding(vertical = 12.dp))
            val first = on.minBy { it.distance!! }; val last = on.maxBy { it.distance!! / 1.0 + it.miss!! / CloseRule.limit(it.metric)!!.near / 1000 }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                @Composable fun stat(title: String, note: String, tone: Tone) = Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(title, 15.0, FontWeight.Bold, tone, lines = 1, shrinkTo = 0.7); W(note, 12.0, color = Palette.text2, lines = 2) }
                stat(tr(first.metric.short), tr("Closest") + " · " + BoardText.plain(first.miss!!, first.metric, w), first.closeness.tone)
                stat(tr(last.metric.short), tr("Furthest") + " · " + BoardText.plain(last.miss!!, last.metric, w), last.closeness.tone)
                stat("${on.maxOf { it.days.size }}", tr("Days compared"), Palette.text)
            }
        }
    }
}

@Composable
private fun Target(dots: List<Triple<BakeoffMetric, Double, Color>>) {
    val ink = Palette.text.now; val glow = good.now
    LeftToRight { BoxWithConstraints(Modifier.fillMaxWidth().height(292.dp).clearAndSetSemantics {}) {
        val cx = maxWidth / 2; val cy = 146.dp
        fun r(d: Double) = (if (d <= 1) 44 * d else 44 + (d - 1) * 40).dp
        fun place(m: BakeoffMetric, d: Double) = (spots.getValue(m).first * PI / 180).let { a -> cx + r(d) * sin(a).toFloat() to cy - r(d) * cos(a).toFloat() }
        Canvas(Modifier.matchParentSize()) {
            val c = Offset(cx.toPx(), cy.toPx())
            drawCircle(Brush.radialGradient(0f to glow.copy(alpha = 0.42f), 0.36f to glow.copy(alpha = 0.12f), 1f to glow.copy(alpha = 0f), center = c, radius = 124.dp.toPx()), 124.dp.toPx(), c)
            val dash = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 5.dp.toPx()))
            for ((k, alpha) in listOf(1.0 to 0.34f, 2.0 to 0.2f, 3.0 to 0.12f)) drawCircle(ink.copy(alpha = alpha), r(k).toPx(), c, style = Stroke(1.4.dp.toPx(), pathEffect = if (k > 1) dash else null))
            for (i in 0 until 60) { val a = i * PI / 30; val far = (if (i % 5 == 0) 138 else 134).dp.toPx(); val from = 130.dp.toPx(); val x = sin(a).toFloat(); val y = -cos(a).toFloat()
                drawLine(ink.copy(alpha = if (i % 5 == 0) 0.34f else 0.14f), c + Offset(x * from, y * from), c + Offset(x * far, y * far), 1.4.dp.toPx()) }
            drawCircle(ink, 3.dp.toPx(), c)
            for ((m, d, tone) in dots) { val (x, y) = place(m, d); val o = Offset(x.toPx(), y.toPx()); drawCircle(tone.copy(alpha = 0.2f), 13.dp.toPx(), o); drawCircle(tone, 5.5.dp.toPx(), o); drawCircle(Color.White, 2.dp.toPx(), o) }
        }
        // Near the middle the names would cover each other; the page behind lists every one.
        for ((m, d, _) in dots) if (d > 1.1) { val (x, y) = place(m, d); val side = if (abs((x - cx).value) > 68) 0 else spots.getValue(m).second
            At(x + 12.dp * side, if (side == 0) y + 20.dp else y, if (side == 0) 0.5f else if (side > 0) 0f else 1f) { W(tr(m.short), 12.5, FontWeight.SemiBold, lines = 1) } }
    } }
}

// What affects you

@Composable
private fun Affects(given: List<PatternResult>?) {
    val lab = LocalLab.current; val entries = LocalFood.current.entries.all; val journal = LocalJournal.current; val days = journal.days.all; val habits = journal.habits
    val found by produceState(given, entries, days, habits) { if (given == null) value = withContext(Dispatchers.Default) { lab.patterns(entries, habits.map { PatternEngine.Habit(it.id, it.title) }, days.associate { d -> d.day to d.answers.mapValues { it.value.yes } }, Cal()) } }
    Column(Modifier.fillMaxWidth().card(18.dp).padding(horizontal = 16.dp, vertical = 12.dp)) {
        val list = found.orEmpty().take(3)
        for (r in list) Affect(r)
        if (list.isNotEmpty()) W(tr("Likely related, not proven. The longer the bar, the stronger the link."), 12.5, color = Palette.text2, modifier = Modifier.padding(top = 6.dp))
        else { W(tr("No patterns yet"), 15.5, FontWeight.SemiBold); W(tr("Needs at least 4 nights with and 4 without each habit, from band data plus your logs."), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 4.dp)) }
    }
}

/** Green to the end is better, red to the start is worse; the length is the link's strength, 1 to 5. */
@Composable
private fun Affect(r: PatternResult) {
    val better = if (r.higherIsBetter) r.delta > 0 else r.delta < 0; val tone = if (better) good else Palette.alert; val ink = tone.now
    Row(Modifier.fillMaxWidth().heightIn(min = 58.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1.25f)) { W(tr(r.title), 15.0, FontWeight.SemiBold, lines = 2); W(tr(r.outcome).replaceFirstChar { it.uppercase() }, 12.0, color = Palette.text2, lines = 1) }
        Box(Modifier.weight(1f).height(20.dp), Alignment.Center) {
            Row(Modifier.fillMaxWidth().height(12.dp).background(Palette.text.now.copy(alpha = 0.07f), CircleShape)) {
                val part = maxOf(1, r.strength) / 5f
                @Composable fun half(on: Boolean, end: Alignment) = Box(Modifier.weight(1f).fillMaxHeight(), end) { if (on) Box(Modifier.fillMaxHeight().fillMaxWidth(part).background(ink, RoundedCornerShape(6.dp))) }
                half(!better, Alignment.CenterEnd); half(better, Alignment.CenterStart)
            }
            Box(Modifier.size(2.dp, 20.dp).background(Palette.text2.now))
        }
        W((if (isArabic) "\u200E" else "") + (if (r.delta > 0) "+" else "−") + amount(abs(r.delta), r.unit), 16.0, FontWeight.Bold, tone, Modifier.width(74.dp), Face.NUMBER, lines = 1, align = TextAlign.End, shrinkTo = 0.7)
    }
}

// Your experiment

@Composable
private fun Trial(e: Experiment, nights: List<SleepNight>, now: Moment, open: () -> Unit) {
    val day = Cal().daysBetween(e.start, now).coerceIn(0, e.days); val r = remember(e, nights) { e.result(nights) }; val tone = Palette.hrv; val well = Palette.text.now.copy(alpha = 0.08f)
    Column(Modifier.fillMaxWidth().tap(onClick = open).card(18.dp).padding(16.dp), Arrangement.spacedBy(16.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Dial(day.toDouble() / e.days, tone, 74.dp, 7.dp) { Row { W("$day", 23.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1); W("/${e.days}", 14.0, FontWeight.Bold, Palette.text2, Modifier.alignByBaseline(), Face.NUMBER, lines = 1) } }
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { W(e.name, 17.0, FontWeight.SemiBold)
                W((if (day >= e.days) tr("Finished") else tr("Day %lld of %lld", day + 1, e.days)) + " · " + tr(e.metric.title), 13.0, color = Palette.text2) }
        }
        Row(Modifier.fillMaxWidth().clearAndSetSemantics {}, Arrangement.spacedBy(5.dp)) { for (i in 0 until e.days) Box(Modifier.weight(1f).height(8.dp).background(if (i < day) tone.now else if (i == day) tone.now.copy(alpha = 0.4f) else well, CircleShape).then(if (i == day) Modifier.border(1.5.dp, tone.now, CircleShape) else Modifier)) }
        if (r != null) { Rule(); Row(Modifier.fillMaxWidth(), Arrangement.SpaceAround, Alignment.CenterVertically) {
            val better = if (r.higherIsBetter) r.delta > 0 else r.delta < 0
            @Composable fun side(title: String, v: Double, c: Tone) = Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) { Caps(tr(title), 11.0, Palette.text2); W(amount(v, r.unit), 26.0, FontWeight.Bold, c, face = Face.NUMBER, lines = 1) }
            side("Before", r.meanControl, Palette.text); Glyph(Icon.FORWARD, 14.dp, Palette.text2, 2.dp); side("So far", r.meanExposed, if (better) good else Palette.alert)
        } } else W(tr("Compares %@ during the experiment with the %lld days before. Needs 4+ nights on each side.", if (isArabic || e.metric == Experiment.Metric.HRV) tr(e.metric.title) else e.metric.title.replaceFirstChar { it.lowercase() }, e.days), 13.0, color = Palette.text2)
    }
}

// How close to WHOOP

@Composable
fun ClosePage(given: List<CloseNumber>? = null, start: BakeoffMetric.Group = BakeoffMetric.Group.RECOVERY) {
    val go = LocalGo.current; val lab = LocalLab.current; val w = LocalWords.current; val scroll = rememberScrollState()
    val all = closeNumbers(given)
    var group by rememberSaveable { mutableStateOf(start) }; var picked by rememberSaveable { mutableStateOf<String?>(null) }; var reading by remember { mutableStateOf(false) }
    InnerPage("How close to WHOOP", scroll = scroll) {
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(top = 8.dp, bottom = 12.dp), Arrangement.spacedBy(22.dp)) {
            for (g in BakeoffMetric.Group.entries) { val on = g == group
                Column(Modifier.width(IntrinsicSize.Max).heightIn(min = 48.dp).semantics { selected = on }.tap { group = g; picked = null }, Arrangement.spacedBy(7.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                    W(tr(g.title), 15.0, FontWeight.SemiBold, if (on) Palette.text else Palette.text2, lines = 1); Box(Modifier.fillMaxWidth().height(2.5.dp).background(if (on) Palette.text.now else Color.Transparent, CircleShape)) } }
        }
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (group == BakeoffMetric.Group.WORKOUTS) Scoreboard(BakeoffMetric.Group.WORKOUTS)
            else {
                val list = all.orEmpty().filter { it.metric.group == group }
                val top = list.firstOrNull { it.metric.name == picked } ?: list.firstOrNull { it.metric == BakeoffMetric.hrv && it.days.isNotEmpty() } ?: list.firstOrNull { it.days.isNotEmpty() } ?: list.firstOrNull()
                if (top != null) CloseCard(top)
                if (list.size > 1) Column(Modifier.fillMaxWidth().card(18.dp).padding(horizontal = 16.dp)) {
                    list.filter { it != top }.forEachIndexed { i, x -> if (i > 0) Rule()
                        Row(Modifier.fillMaxWidth().tap { picked = x.metric.name }.heightIn(min = 56.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                            W(tr(x.metric.title), 15.5, FontWeight.SemiBold, modifier = Modifier.weight(1f)); Tag(x.closeness)
                            x.miss?.let { W(BoardText.plain(it, x.metric, w), 17.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }; Glyph(Icon.FORWARD, 12.dp, Palette.text2, 2.dp) } }
                }
            }
            Column(Modifier.fillMaxWidth().card(18.dp).padding(horizontal = 16.dp)) {
                LineRow("What counts as close") { go("closeRule") }; Rule()
                LineRow("Day by day") { go("comparison") }; Rule()
                LineRow("Update WHOOP's numbers") { go("whoopImport") }; Rule()
                LineRow("Add a WHOOP screenshot") { reading = true }; Rule()
                LineRow("Methods and advanced") { go("methods") }
            }
        }
    }
    if (reading) FullSheet { ScreenshotImport({ reading = false }) { s -> lab.save(s); reading = false } }
}

@Composable
private fun Tag(c: Closeness) = Box(Modifier.background(c.tone.now.copy(alpha = 0.14f), RoundedCornerShape(8.dp)).padding(horizontal = 9.dp, vertical = 4.dp)) { W(tr(c.title), 12.0, FontWeight.SemiBold, c.tone, lines = 1) }

@Composable
private fun CloseCard(n: CloseNumber) = Column(Modifier.fillMaxWidth().card(18.dp).padding(16.dp), Arrangement.spacedBy(14.dp)) {
    val w = LocalWords.current; val m = n.metric; val last = n.days.lastOrNull()
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { Caps(tr(m.title), 13.0, modifier = Modifier.weight(1f)); Tag(n.closeness) }
    if (last == null) { W(tr("It fills in once Wateen and WHOOP have both measured %lld of the same days.", CloseRule.MIN_DAYS), 14.0, color = Palette.text2); return@Column }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
        @Composable fun one(title: String, v: String, tone: Tone) = Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.dp)) { Caps(title, 11.0, Palette.text2, lines = 1); Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            W(v, 29.0, FontWeight.Bold, tone, Modifier.alignByBaseline(), Face.NUMBER, lines = 1); if (m.unit.isNotEmpty() && v != "—") W(tr(m.unit), 12.5, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1) } }
        one(tr("Wateen"), BoardText.value(last.wateen, m), m.tint); one("WHOOP", BoardText.value(last.whoop, m), Palette.text); one(tr("Usually off by"), n.miss?.let { BoardText.value(it, m) } ?: "—", Palette.text)
    }
    if (n.days.size >= 2) CloseChart(n)
    Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(9.dp).background(m.tint.now, CircleShape)); W(tr("Wateen"), 13.0, color = Palette.text2, modifier = Modifier.padding(end = 8.dp)); Box(Modifier.size(9.dp).background(Palette.text.now, CircleShape)); W("WHOOP", 13.0, color = Palette.text2)
        Spacer(Modifier.weight(1f)); W(tr("%lld days", n.days.size), 13.0, color = Palette.text2)
    }
}

/** The last ten days with both numbers. */
@Composable
private fun CloseChart(n: CloseNumber) = LeftToRight {
    val days = n.days.takeLast(10); val m = n.metric; val ar = isArabic; val tint = m.tint.now; val ink = Palette.text.now
    val values = days.flatMap { listOf(it.whoop, it.wateen) }; val lo = values.min(); val hi = maxOf(values.max(), lo + 0.1)
    BoxWithConstraints(Modifier.fillMaxWidth().height(166.dp)) {
        val plot = 144.dp; val wide = maxWidth - 34.dp; val name = tr("Wateen")
        fun x(i: Int) = 5.dp + (wide - 10.dp) * (i.toFloat() / days.lastIndex)
        fun y(v: Double) = 8.dp + (plot - 16.dp) * (1 - (v - lo) / (hi - lo)).toFloat()
        Canvas(Modifier.matchParentSize()) {
            for (k in 0..2) { val at = y(lo + (hi - lo) * k / 2).toPx(); drawLine(ink.copy(alpha = 0.08f), Offset(0f, at), Offset(wide.toPx(), at), 1.dp.toPx()) }
            fun line(c: Color, v: (CloseDay) -> Double) { val p = days.mapIndexed { i, d -> Offset(x(i).toPx(), y(v(d)).toPx()) }; p.zipWithNext { a, b -> drawLine(c, a, b, 2.6.dp.toPx(), StrokeCap.Round) }; p.forEach { drawCircle(c, 3.6.dp.toPx(), it) } }
            line(ink.copy(alpha = 0.75f)) { it.whoop }; line(tint) { it.wateen }
        }
        for (k in 0..2) { val v = lo + (hi - lo) * k / 2; At(wide + 5.dp, y(v), 0f) { W(BoardText.value(v, m), 10.0, color = Palette.text2, lines = 1) } }
        fun date(d: CloseDay) = (if (ar) "\u200F" else "") + dayMonth(d.day, ar)
        At(0.dp, plot + 13.dp, 0f) { W(date(days.first()), 10.0, color = Palette.text2, lines = 1) }; At(wide, plot + 13.dp, 1f) { W(date(days.last()), 10.0, color = Palette.text2, lines = 1) }
        Scrub(days.mapIndexed { i, d -> x(i) to y(d.wateen) }, plot, color = { tint }) { i -> Reading(name + " " + BoardText.value(days[i].wateen, m) + " · WHOOP " + BoardText.value(days[i].whoop, m), dayTitle(days[i].day, ar)) }
    }
}

/** The limits, in plain sight. */
@Composable
fun CloseRulePage() = InnerPage("What counts as close") {
    val w = LocalWords.current
    Column(Modifier.padding(top = 12.dp), Arrangement.spacedBy(14.dp)) {
        W(tr("Each number is how far Wateen usually is from WHOOP: the average over every day that both measured. Bigger differences count in full."), 15.0, color = Palette.body)
        Column(Modifier.fillMaxWidth().card(18.dp).padding(horizontal = 16.dp)) {
            Row(Modifier.heightIn(min = 48.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Spacer(Modifier.weight(1f)); W(tr(Closeness.VERY.title), 12.0, FontWeight.SemiBold, good, Modifier.width(92.dp), align = TextAlign.End); W(tr(Closeness.NEAR.title), 12.0, FontWeight.SemiBold, good, Modifier.width(92.dp), align = TextAlign.End) }
            for (l in CloseRule.limits) { Rule(); Row(Modifier.heightIn(min = 48.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { W(tr(l.metric.title), 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f))
                for (v in listOf(l.very, l.near)) W(BoardText.plain(v, l.metric, w), 15.0, FontWeight.Bold, modifier = Modifier.width(92.dp), face = Face.NUMBER, lines = 1, align = TextAlign.End, shrinkTo = 0.7) } }
        }
        W(tr("Anything further is not close. With fewer than %lld days, nothing is said yet.", CloseRule.MIN_DAYS), 14.0, color = Palette.text2)
        W(tr("These limits are Wateen's own choice, not WHOOP's. Wateen also learns from your WHOOP export, so days in that export can look a little closer than new days will be."), 14.0, color = Palette.text2)
    }
}

@Composable
fun MethodsPage() = InnerPage("Methods and advanced") { Column(Modifier.padding(top = 12.dp)) { Scoreboard() } }

@Composable
fun LearnPage() = InnerPage("Learn") { Column(Modifier.padding(top = 12.dp)) { LearnSection() } }
