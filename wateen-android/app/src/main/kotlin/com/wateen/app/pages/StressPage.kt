package com.wateen.app.pages

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.intro.HowItWorks
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.home.readAt
import com.wateen.app.home.stressLook
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

// Stress monitor (StressView.swift): the dial, the 24-hour line, the day's three parts against the week before, sessions and trends.

/** What the band's records give the page. */
interface StressSource {
    val now: Moment
    /** Today so far, as on Home. */
    val today: StressDay?
    /** Nights still needed; 0 once there is a baseline. */
    val nightsLeft: Int
    /** False until the band has a sleeping HRV to compare with. */
    val ready: Boolean
    /** Since you fell asleep. */
    val dayStart: Moment?
    /** The day [back] days ago, and the 7 before it. Slow. */
    suspend fun read(back: Int): Pair<StressSpan, List<StressSpan>>
    suspend fun days(count: Int): List<StressSpan>
    /** Today's high stress and a usual same weekday's, for the Health tab. */
    suspend fun high(): HighStress
}

object StressTint {
    val low = Tone(0x4F86C6, 0x6FA8DC); val medium = Tone(0x1E9E5A, 0x6EEDA5); val high = Tone(0xD9821E, 0xF5A73B)
    val lowDim = Tone(0x9DB8D6, 0x45607A); val mediumDim = Tone(0x8FCBA8, 0x2E7A55); val highDim = Tone(0xE8B987, 0x8A6230)
    val all = listOf(low, medium, high)
    val dim = listOf(lowDim, mediumDim, highDim)
}
private val StressPart.icon get() = when (this) { StressPart.TOTAL -> Icon.GAUGE; StressPart.NON_ACTIVITY -> Icon.STAND; StressPart.SLEEP -> Icon.MOON_LINE }
private val StressLevels.parts get() = listOf(low, medium, high)
private val levelNames = listOf("Low", "Medium", "High")

/** The band is sending heart rate or its history right now. */
val LocalReceiving = compositionLocalOf { false }

/** The gear: notifications, and "How it works" again once hidden. */
@Composable
fun StressSettings(close: () -> Unit) {
    val choices = com.wateen.app.settings.LocalChoices.current
    com.wateen.app.settings.NotificationsPage(close) {
        if (choices.howHidden) Box(Modifier.fillMaxWidth().height(44.dp).border(1.5.dp, Palette.text.now.copy(alpha = 0.35f), RoundedCornerShape(12.dp)).tap { choices.howHidden = false }, Alignment.Center) { Caps(tr("Show How it works again"), 12.0) }
    }
}

@Composable
fun StressPage(source: StressSource) {
    var back by androidx.compose.runtime.saveable.rememberSaveable { mutableIntStateOf(0) }
    var read by remember { mutableStateOf<Triple<Int, StressSpan, List<StressSpan>>?>(null) }
    LaunchedEffect(source, back) { if (source.ready) source.read(back).let { read = Triple(back, it.first, it.second) } }
    val mine = read?.takeIf { it.first == back }
    // Today's reads live and matches Home; an earlier day shows its average.
    val span = remember(mine, source) { if (back == 0) mine?.second?.adding(source.today?.points.orEmpty()) else mine?.second }
    val latest = if (back == 0) listOfNotNull(source.today?.latest, span?.latest).maxByOrNull { it.time.t } else null
    var picked by remember(back) { mutableStateOf<StressPoint?>(null) }
    var zoom by remember { mutableStateOf(false) }
    val now = source.now
    val value = picked?.value ?: if (back == 0) latest?.value else span?.average
    val caption = picked?.let { timeText(it.readAt(now), isArabic) } ?: if (back == 0) latest?.let { timeText(it.readAt(now), isArabic) } else if (value == null) null else tr("Day average")
    val calculating = back == 0 && picked == null && source.ready && LocalReceiving.current && (latest == null || now.since(latest.readAt(now)) > 6 * 60)
    val personal = source.today?.takeIf { back == 0 }?.let { d -> d.average?.let { tr("Today so far: average %@, %@ in high stress.", decimal(it), duration(d.highMinutes, isArabic)) } }
    val shownDay = Cal().startOfDay(now, -back)
    var settings by remember { mutableStateOf(false) }
    val new = com.wateen.app.settings.LocalChoices.current.newDesign
    if (settings) FullSheet { FixedSheet({ settings = false }) { StressSettings { settings = false } } }
    InnerPage("Stress monitor", trailing = { Box(Modifier.size(44.dp).tap(tr("Stress settings")) { settings = true }, Alignment.Center) { Glyph(Icon.GEAR, 22.dp, Palette.text) } }) {
        Row(Modifier.fillMaxWidth().padding(top = 2.dp), Arrangement.spacedBy(18.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
            DayArrow(Icon.BACK, "Previous day", back < 6) { back++ }
            Caps(if (back == 0) tr("Today") else dayTitle(shownDay, isArabic), 13.0, modifier = Modifier.widthIn(min = 96.dp), align = TextAlign.Center, lines = 1)
            DayArrow(Icon.FORWARD, "Next day", back > 0) { back-- }
        }
        // Under a finger the dial follows the line; the light and the words stay with the day.
        val level = (if (back == 0) latest?.value else span?.average)?.takeIf { !calculating }
        Box(Modifier.fillMaxWidth().ringGlow(level?.takeIf { new }?.let { stressLook(it).second }).padding(top = 22.dp), Alignment.TopCenter) { StressDial(if (calculating) null else value, if (calculating) null else caption, personal, calculating) }
        if (new && level != null) Says(tr(stressSays(level, back == 0)), personal)
        if (!source.ready) Pending(if (source.nightsLeft > 0) tr("Stress needs your sleeping baseline: %lld more nights with the band.", source.nightsLeft) else tr("Stress appears while you wear the band. It's measured only when you are still."))
        else if (span != null && span.points.any { it.value != null }) Box((if (new) Modifier.padding(top = 24.dp).fillMaxWidth().card(18.dp).padding(start = 12.dp, end = 16.dp, top = 16.dp, bottom = 14.dp) else Modifier.fillMaxWidth().padding(top = 28.dp)).height(190.dp)) {
            StressDayChart(span, now.takeIf { back == 0 }, picked, false) { picked = it }
            Box(Modifier.align(Alignment.BottomEnd).padding(end = 10.dp, bottom = 22.dp).size(44.dp).tap(tr("Zoom in")) { zoom = true }, Alignment.Center) {
                Box(Modifier.size(32.dp).background(Tone(0xE6E8EA, 0x000000).now, RoundedCornerShape(7.dp)), Alignment.Center) { Glyph(Icon.ZOOM, 18.dp, Palette.text, 1.8.dp) }
            }
        }
        else if (mine == null) Waiting(190.dp, 28.dp)
        else Pending(tr("A reading every minute while you're wearing the band."))

        if (new) {
            var part by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(StressPart.TOTAL) }
            Column(Modifier.padding(top = 12.dp).fillMaxWidth().card(18.dp).padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 8.dp)) {
                Segments(StressPart.entries.map { it to it.title }, part) { part = it }
                PartBody(part, shownDay, span?.levels(part, source.dayStart.takeIf { back == 0 }), StressLevels.average(mine?.third.orEmpty().map { it.levels(part) }))
            }
        } else Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(16.dp)) {
            for (p in StressPart.entries) PartCard(p, shownDay, span?.levels(p, source.dayStart.takeIf { back == 0 }), StressLevels.average(mine?.third.orEmpty().map { it.levels(p) }))
        }
        if (new) Head("Sessions") else Caps(tr("Sessions"), 12.5, Palette.text2, Modifier.padding(top = 34.dp, start = 4.dp, end = 4.dp))
        Row(Modifier.padding(top = if (new) 0.dp else 10.dp).bleed().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(14.dp)) { for (k in BreathKind.entries) SessionCard(k) }
        HowItWorks { cards -> Row(Modifier.bleed().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(14.dp)) { cards() } }
        W(tr("Stress shows your body's reaction (heart rate up, HRV down). Excitement, caffeine, heat or standing up can raise it too, so it isn't a measure of your feelings."), 12.0, color = Palette.text2, modifier = Modifier.padding(top = 24.dp, start = 4.dp, end = 4.dp))
    }
    if (zoom && span != null) StressZoom(span, now.takeIf { back == 0 }) { zoom = false }
}

internal fun stressSays(v: Double, today: Boolean) = when (StressMonitor.level(v)) {
    StressMonitor.Level.LOW -> if (today) "Your body is calm." else "A calm day."
    StressMonitor.Level.MEDIUM -> if (today) "Your body is alert." else "An alert day."
    StressMonitor.Level.HIGH -> if (today) "Your body is under stress." else "A stressful day."
}

/** Runs to the screen's edges inside a page's side margins. */
fun Modifier.bleed(side: Dp = 16.dp) = layout { m, limits ->
    val s = side.roundToPx()
    val p = m.measure(limits.copy(minWidth = limits.maxWidth + 2 * s, maxWidth = limits.maxWidth + 2 * s))
    layout(limits.maxWidth, p.height) { p.place(-s, 0) }
}

@Composable private fun Pending(text: String) = Box(Modifier.padding(horizontal = 8.dp).padding(top = 8.dp)) { PendingNote(text) }

/** Three breathing dots while something slow is read. */
@Composable
fun Waiting(height: Dp, top: Dp = 0.dp) = Box(Modifier.fillMaxWidth().padding(top = top).height(height), Alignment.Center) {
    val a = if (LocalStill.current) 0.6f else rememberInfiniteTransition(label = "wait").animateFloat(0.25f, 0.9f, infiniteRepeatable(tween(700, easing = EaseInOut), RepeatMode.Reverse), label = "wait").value
    Box(Modifier.graphicsAlpha(a)) { WateenMark(26.dp, Palette.text2, ring = false) }
}

@Composable
fun DayArrow(icon: Icon, label: String, on: Boolean, tap: () -> Unit) = Box(Modifier.size(36.dp).tap(tr(label), on, onClick = tap), Alignment.Center) { Glyph(icon, 16.dp, if (on) Palette.text else Palette.text.alpha(0.3f), 2.2.dp) }

// The dial: 220 degrees whose ends sit just under the middle.

private const val FROM = 160.0
private const val SWEEP = 220.0
private val rim = listOf(0f to StressTint.low.light to hex(0x78ABE3), 0.16f to StressTint.low.light to hex(0x78ABE3), 0.20f to hex(0x4D93B8) to hex(0x6FB3D8), 0.25f to hex(0x3FA3AC) to hex(0x74C4CD), 0.30f to hex(0x2FA897) to hex(0x76D7C4),
    0.35f to hex(0x22A67E) to hex(0x6CE0B9), 0.40f to hex(0x1E9E5A) to hex(0x6FEFA6), 0.61f to hex(0x1E9E5A) to hex(0x6FEFA6), 0.66f to hex(0x5AA43A) to hex(0x90DD8B), 0.70f to hex(0x8AA22C) to hex(0xB0D17A), 0.75f to hex(0xB39A22) to hex(0xD4C769),
    0.80f to hex(0xC98E1F) to hex(0xE3B158), 0.85f to hex(0xD9821E) to hex(0xF5AB45), 1f to hex(0xD9821E) to hex(0xF5AB45))

@Composable
fun StressDial(value: Double?, caption: String?, personal: String?, calculating: Boolean = false) = LeftToRight {
    val outer = 114.dp
    val w = outer * 2 + 48.dp; val cx = w / 2; val cy = outer + 6.dp
    val dark = LocalDark.current
    val ink = Palette.text.now
    val still = LocalStill.current
    val goal = (value ?: 0.0).coerceIn(0.0, 3.0).toFloat()
    val shown by animateFloatAsState(goal, if (still) snap() else tween(400, easing = EaseInOut), label = "needle")
    val said = if (calculating) tr("Calculating") else value?.let { decimal(it) + "، " + tr(stressLook(it).first) } ?: tr("No reading yet")
    val name = tr("Stress")
    Box(Modifier.size(w, cy + 69.dp)) {
        Box(Modifier.matchParentSize().clearAndSetSemantics { contentDescription = "$name: $said" }) {
            Canvas(Modifier.matchParentSize()) {
                val c = Offset(cx.toPx(), cy.toPx())
                val colours = rim.map { (at, light) -> at.first to if (dark) light else at.second }
                val brush = Brush.sweepGradient(*colours.map { (it.first * SWEEP / 360).toFloat() to it.second }.toTypedArray(), 0.999f to colours.last().second, center = c)
                fun ring(radius: Float, width: Float, alpha: Float) = rotate(FROM.toFloat(), c) {
                    drawArc(brush, 0f, SWEEP.toFloat(), false, Offset(c.x - radius, c.y - radius), Size(radius * 2, radius * 2), alpha, Stroke(width))
                    for ((d, col) in listOf(0.0 to colours.first().second, SWEEP to colours.last().second)) {
                        val a = d * PI / 180
                        drawArc(col, (if (d == 0.0) 180.0 else SWEEP).toFloat(), 180f, true, Offset(c.x + radius * cos(a).toFloat() - width / 2, c.y + radius * sin(a).toFloat() - width / 2), Size(width, width), alpha)
                    }
                }
                val dim = if (value == null && !calculating) 0.35f else 1f
                val band = 12.2.dp.toPx(); val line = 3.2.dp.toPx(); val r = outer.toPx()
                ring(r - band / 2, band, 0.2f * dim)
                ring(r - line / 2, line, dim)
                if (value != null) rotate((FROM + SWEEP * shown / 3).toFloat(), c) {
                    val head = 8.3.dp.toPx(); val tail = 40.dp.toPx(); val thick = 8.dp.toPx()
                    val tip = c.x + r + 3.dp.toPx(); val from = tip - head - tail; val t = thick - 0.6.dp.toPx()
                    drawRect(Brush.horizontalGradient(listOf(ink.copy(alpha = 0f), ink.copy(alpha = 0.5f)), from, from + tail), Offset(from, c.y - t / 2), Size(tail, t))
                    drawRoundRect(ink, Offset(from + tail, c.y - thick / 2), Size(head, thick), CornerRadius(2.2.dp.toPx()))
                }
            }
            if (calculating) {
                val breathe = if (still) 0.9f else rememberInfiniteTransition(label = "calc").animateFloat(0.35f, 0.9f, infiniteRepeatable(tween(1100, easing = EaseInOut), RepeatMode.Reverse), label = "calc").value
                At(cx, cy - 30.dp) { Box(Modifier.graphicsAlpha(breathe)) { WateenMark(34.dp, Palette.text2, ring = false) } }
                At(cx, cy + 4.dp) { Caps(tr("Calculating"), 14.0, lines = 1) }
            } else {
                At(cx, cy - 21.dp) { W(value?.let { decimal(it) } ?: "—", 50.0, FontWeight.Bold, if (value == null) Palette.text3 else Palette.text, face = Face.NUMBER, lines = 1) }
                val look = value?.let { stressLook(it) }
                At(cx, cy + 25.dp) { Caps(tr(look?.first ?: "No reading yet"), 13.0, look?.second ?: Palette.text2, lines = 1) }
            }
            if (caption != null) At(cx, cy + 48.dp) { W(caption, 12.0, color = Tone(0x6B7177, 0x9DA1A4), lines = 1) }
            for ((v, x) in listOf(0.0 to cx - 90.5.dp, 3.0 to cx + 90.5.dp)) At(x, cy + 57.dp) { W(decimal(v), 15.0, FontWeight.SemiBold, Tone(0x8B9197, 0x676C70), face = Face.NUMBER, lines = 1) }
        }
        Box(Modifier.align(if (isArabic) Alignment.TopStart else Alignment.TopEnd).offset(if (isArabic) (-22).dp else 22.dp, 4.dp)) { InfoButton("stress", personal) }
    }
}

// The line

@Composable
private fun StressDayChart(span: StressSpan, now: Moment?, picked: StressPoint?, readout: Boolean, pick: (StressPoint?) -> Unit) = LeftToRight {
    val about = tr("Stress during the day") + ". " + span.levels(StressPart.TOTAL).let { if (it.total > 0) tr("%@ in high stress", duration(it.high, isArabic)) else "" }
    val valued = remember(span) { span.points.filter { it.value != null } }
    val ink = Palette.text.now; val sleep = Palette.sleep.now
    val line = StressTint.all.map { it.now }
    val arabic = isArabic
    Column(Modifier.fillMaxSize(), Arrangement.spacedBy(8.dp)) {
        BoxWithConstraints(Modifier.fillMaxWidth().weight(1f)) {
            val left = 34.dp; val top = 26.dp
            val w = maxWidth - left; val h = maxHeight - top
            val total = maxOf(1.0, span.end.since(span.start))
            fun x(t: Moment) = left + w * (t.since(span.start) / total).toFloat()
            fun y(v: Double) = top + h * (1 - v / 3).toFloat()
            val nights = span.sleep.map { maxOf(x(it.start), left) to minOf(x(it.endInclusive), maxWidth) }.filter { it.second > it.first }
            Box(Modifier.matchParentSize().clearAndSetSemantics { contentDescription = about }) {
                Canvas(Modifier.matchParentSize()) {
                    for ((a, b) in nights) {
                        drawRect(ink.copy(alpha = 0.06f), Offset(a.toPx(), top.toPx()), Size((b - a).toPx(), h.toPx()))
                        drawLine(sleep, Offset(a.toPx(), top.toPx()), Offset(b.toPx(), top.toPx()), 2.dp.toPx())
                    }
                    for (i in 0..3) drawLine(ink.copy(alpha = 0.1f), Offset(left.toPx(), y(i.toDouble()).toPx()), Offset(size.width, y(i.toDouble()).toPx()), 1.dp.toPx())
                    val p = Path(); var on = false
                    for (pt in span.points) {
                        val v = pt.value
                        if (v == null) { on = false; continue }
                        if (on) p.lineTo(x(pt.time).toPx(), y(v).toPx()) else { p.moveTo(x(pt.time).toPx(), y(v).toPx()); on = true }
                    }
                    val box = p.getBounds()
                    drawPath(p, Brush.verticalGradient(0f to line[2], 0.45f to line[1], 1f to line[0], startY = box.top, endY = maxOf(box.bottom, box.top + 1)), if (picked == null) 1f else 0.35f, Stroke(1.6.dp.toPx(), join = StrokeJoin.Round))
                    if (picked == null && now != null) {
                        val at = x(now).toPx()
                        drawLine(ink.copy(alpha = 0.8f), Offset(at, top.toPx()), Offset(at, size.height), 1.dp.toPx(), pathEffect = dashes(3.dp.toPx(), 3.dp.toPx()))
                        drawCircle(ink, 3.dp.toPx(), Offset(at, size.height))
                    }
                }
                for ((a, b) in nights) At((a + b) / 2, 8.dp) { Glyph(Icon.MOON, 15.dp, Palette.text) }
                for (i in 0..3) At(13.dp, y(i.toDouble())) { W(decimal(i.toDouble()), 11.0, FontWeight.SemiBold, Palette.text2, lines = 1) }
            }
            // The dial shows the reading while a finger is on the small chart.
            Scrub(remember(valued, maxWidth, maxHeight) { valued.map { x(it.time) to y(it.value!!) } }, maxHeight, top, { stressColor(valued[it].value!!, line) }, { pick(it?.let(valued::get)) }) { i ->
                if (readout) valued[i].let { Reading(decimal(it.value!!), timeText(it.readAt(span.end), arabic)) } else Reading(null, null)
            }
        }
        Row(Modifier.fillMaxWidth().padding(start = 22.dp), Arrangement.SpaceBetween) {
            for (i in 0..3) { val last = i == 3 && now != null; W(timeText(span.start + span.end.since(span.start) * i / 3, arabic), 11.5, if (last) FontWeight.Bold else FontWeight.Medium, if (last) Palette.text else Palette.text2, face = Face.NUMBER, lines = 1) }
        }
    }
}
private fun stressColor(v: Double, line: List<Color>) = line[StressMonitor.level(v).ordinal]

/** The same line, wider, to scroll through. */
@Composable
private fun StressZoom(span: StressSpan, now: Moment?, close: () -> Unit) = FullSheet {
    FixedSheet(close, 0.55f) {
        Box(Modifier.fillMaxWidth().padding(top = 16.dp).height(44.dp).padding(horizontal = 8.dp)) {
            Caps(tr("Stress"), 14.0, modifier = Modifier.align(Alignment.Center))
            Box(Modifier.align(Alignment.CenterEnd).height(44.dp).tap(onClick = close).padding(horizontal = 10.dp), Alignment.Center) { W(tr("Done"), 17.0, FontWeight.SemiBold, Palette.brand) }
        }
        var picked by remember { mutableStateOf<StressPoint?>(null) }
        LeftToRight {
            val scroll = remember { ScrollState(Int.MAX_VALUE) }
            Box(Modifier.fillMaxWidth().horizontalScroll(scroll).padding(start = 16.dp, end = 16.dp, top = 40.dp, bottom = 16.dp)) { Box(Modifier.size(1100.dp, 300.dp)) { StressDayChart(span, now, picked, true) { picked = it } } }
        }
    }
}

// The three parts

@Composable
private fun PartCard(part: StressPart, day: Moment, today: StressLevels?, before: StressLevels?) {
    Column(Modifier.fillMaxWidth().card().padding(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.width(20.dp), Alignment.Center) { Glyph(part.icon, 17.dp) }; Caps(tr(part.title), 12.5) }
        PartBody(part, day, today, before)
    }
}
@Composable
private fun PartBody(part: StressPart, day: Moment, today: StressLevels?, before: StressLevels?) {
    val go = LocalGo.current
    Column {
        FlowRow(Modifier.padding(top = 14.dp)) {
            Small((if (isArabic) tr("stress") + " " + dayTitle(day, true) else dayTitle(day, false) + " " + tr("stress")) + " ", Palette.text); Small(tr("vs. previous 7 days"), Palette.text2)
        }
        Column(Modifier.padding(top = 14.dp), Arrangement.spacedBy(5.dp)) { StackBar(today, StressTint.all, 11.dp); StackBar(before, StressTint.dim, 6.dp) }
        Row(Modifier.fillMaxWidth().padding(top = 18.dp)) { for (i in 0..2) Part(levelNames[i], today?.parts?.get(i), before?.parts?.get(i), StressTint.all[i], Modifier.weight(1f)) }
        W(tr(part.about), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 16.dp))
        Row(Modifier.padding(top = 6.dp).heightIn(min = 44.dp).tap { go("stressTrend/${part.name}") }, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Caps(tr("See trends"), 12.0); Glyph(Icon.ARROW, 15.dp, Palette.text, 1.8.dp) }
    }
}
@Composable private fun Small(text: String, tone: Tone) = if (isArabic) W(text, 13.0, FontWeight.Bold, tone, lines = 1) else W(text.uppercase(), 11.5, FontWeight.Bold, tone, tracking = 1.1, lines = 1)

@Composable
private fun Part(name: String, v: Double?, was: Double?, tone: Tone, modifier: Modifier) = Column(modifier, Arrangement.spacedBy(6.dp)) {
    W(v?.let(::clock) ?: "—", 22.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
    if (v != null && was != null && was > 0 && abs(v - was) >= 1) LeftToRight {
        Row(Modifier.height(22.dp).background(Palette.text.now.copy(alpha = 0.1f), RoundedCornerShape(5.dp)).padding(horizontal = 6.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
            Glyph(if (v > was) Icon.UP else Icon.DOWN, 8.dp, Palette.text); W(percent(abs(v - was) / was * 100), 12.5, FontWeight.SemiBold, face = Face.NUMBER, lines = 1)
        }
    } else Spacer(Modifier.height(22.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(10.dp).background(tone.now, RoundedCornerShape(1.dp))); Caps(tr(name), 11.5, Palette.text2, lines = 1) }
}

@Composable
private fun StackBar(l: StressLevels?, tones: List<Tone>, height: Dp) = LeftToRight {
    Row(Modifier.fillMaxWidth().height(height).clip(RoundedCornerShape(2.dp)), Arrangement.spacedBy(2.dp)) {
        if (l == null || l.total <= 0) Box(Modifier.fillMaxSize().background(Palette.text.now.copy(alpha = 0.08f)))
        else l.parts.forEachIndexed { i, v -> if (v > 0) Box(Modifier.weight(v.toFloat()).fillMaxHeight().background(tones[i].now)) }
    }
}

@Composable
private fun SessionCard(kind: BreathKind) {
    val go = LocalGo.current
    val ground = cardBottom.now
    Column(Modifier.size(160.dp, 196.dp).tap(tr(kind.title)) { go("breath/${kind.name}") }.card()) {
        Box(Modifier.fillMaxWidth().height(96.dp).background(Brush.verticalGradient(kind.art)), Alignment.Center) {
            Box(Modifier.matchParentSize().background(Brush.verticalGradient(0.5f to ground.copy(alpha = 0f), 1f to ground)))
            Glyph(kind.icon, 36.dp, always(0xFFFFFF, 0.85f), 1.2.dp)
        }
        Box(Modifier.height(10.dp).padding(start = 14.dp)) { Glyph(if (kind == BreathKind.ENERGISE) Icon.TURN_ON else Icon.TURN_BACK, 23.dp, Palette.text, 1.5.dp, Modifier.wrapContentHeight(unbounded = true).offset(y = (-9).dp)) }
        Caps(tr(kind.title), 12.5, modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 10.dp), lines = 2)
        W(tr(if (kind == BreathKind.ENERGISE) "Raises alertness" else "Lowers stress"), 14.0, color = Palette.text2, modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 6.dp))
    }
}

// Trends

@Composable
fun StressTrendPage(start: StressPart, source: StressSource) {
    var part by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(start) }
    var month by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var choosing by remember { mutableStateOf(false) }
    var read by remember { mutableStateOf<Pair<Boolean, List<StressSpan>>?>(null) }
    LaunchedEffect(source, month) { read = month to if (source.ready) source.days(if (month) 30 else 7) else emptyList() }
    val days = read?.takeIf { it.first == month }?.second
    val levels = remember(days, part) { days.orEmpty().map { it.levels(part) } }
    val high = levels.filter { it.total > 0 }.takeIf { it.isNotEmpty() }?.map { it.high }?.average()
    if (com.wateen.app.settings.LocalChoices.current.newDesign) InnerPage("Trend view") {
        Row(Modifier.padding(top = 12.dp).bleed().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) { for (p in StressPart.entries) PickChip(p.trend, p == part) { part = p } }
        Column(Modifier.padding(top = 10.dp), Arrangement.spacedBy(12.dp)) {
            Part {
                Segments(listOf(false to "Week", true to "Month"), month) { month = it }
                Column(Modifier.padding(top = 16.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(4.dp)) { Caps(tr("Avg. high stress"), 12.0, Palette.text2); HighTime(high, 46.0) }
                if (high != null) W(tr(if (month) "You spent an average of %@ a day in high stress this month." else "You spent an average of %@ a day in high stress this week.", duration(high, isArabic)), 15.5, color = Palette.body, modifier = Modifier.padding(top = 10.dp))
                Box(Modifier.padding(top = 18.dp, bottom = 16.dp)) { LevelKeys() }
                if (days == null) Waiting(260.dp) else ShareChart(days, levels)
            }
            Part { W(tr(part.about), 15.0, color = Palette.body) }
        }
    } else InnerPage("Trend view") {
        Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(18.dp)) {
            Box {
                Row(Modifier.fillMaxWidth().tap(tr(part.trend)) { choosing = !choosing }.card(10.dp).heightIn(min = 48.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                    Glyph(part.icon, 18.dp); Caps(tr(part.trend), 12.5, modifier = Modifier.weight(1f)); Glyph(Icon.CHEVRON_DOWN, 13.dp, Palette.text, 2.dp)
                }
            }
            if (choosing) Column(Modifier.fillMaxWidth().card()) {
                StressPart.entries.forEachIndexed { i, p ->
                    if (i > 0) Rule()
                    Row(Modifier.fillMaxWidth().tap(tr(p.trend)) { part = p; choosing = false }.heightIn(min = 46.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) { W(tr(p.trend), 16.0, modifier = Modifier.weight(1f)); if (p == part) Glyph(Icon.CHECK, 15.dp, Palette.brand, 2.dp) }
                }
            }
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.Bottom) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Caps(tr("Avg. high stress"), 11.0, Palette.text2)
                    HighTime(high, 34.0)
                }
                Segments(listOf(false to "W", true to "M"), month, Modifier.width(120.dp)) { month = it }
            }
            if (high != null) W(tr(if (month) "You spent an average of %@ a day in high stress this month." else "You spent an average of %@ a day in high stress this week.", duration(high, isArabic)), 15.0, color = Palette.text2)
            LevelKeys()
            if (days == null) Waiting(260.dp) else ShareChart(days, levels)
            W(tr(part.about), 15.0, color = Palette.text2)
        }
    }
}

@Composable
private fun HighTime(high: Double?, size: Double) = Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { W(high?.let(::clock) ?: "—", size, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1); W(tr("hr"), 15.0, FontWeight.SemiBold, Palette.text2, Modifier.alignByBaseline()) }
@Composable
private fun LevelKeys() = Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { for (i in 2 downTo 0) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(10.dp).background(StressTint.all[i].now, RoundedCornerShape(1.dp))); Caps(tr(levelNames[i]), 10.5) } }

/** One bar a day that adds up to 100%: low at the bottom, high on top. */
@Composable
private fun ShareChart(days: List<StressSpan>, levels: List<StressLevels>) = LeftToRight {
    val n = maxOf(days.size, 1)
    val arabic = isArabic
    val about = tr("Time in each stress level per day")
    val said = days.indices.filter { levels[it].total > 0 }.map { weekday(days[it].start, arabic, false) + " " + tr("%@ in high stress", duration(levels[it].high, arabic)) }.joinToString(", ")
    val ink = Palette.text.now
    val tones = StressTint.all.map { it.now }
    BoxWithConstraints(Modifier.fillMaxWidth().height(260.dp)) {
        val left = 36.dp; val h = maxHeight - 30.dp; val col = (maxWidth - left) / n
        fun x(i: Int) = left + col * (i + 0.5f)
        Box(Modifier.matchParentSize().clearAndSetSemantics { contentDescription = "$about. $said" }) {
            Canvas(Modifier.matchParentSize()) {
                val bar = minOf(16.dp.toPx(), col.toPx() * 0.62f)
                for (i in 0..4) (h * i / 4f).toPx().let { drawLine(ink.copy(alpha = 0.1f), Offset(left.toPx(), it), Offset(size.width, it), 1.dp.toPx()) }
                levels.forEachIndexed { i, l ->
                    if (l.total <= 0) return@forEachIndexed
                    var y = h.toPx()
                    l.parts.forEachIndexed { k, v -> val tall = (h.toPx() * v / l.total).toFloat(); y -= tall; val gap = if (k == 2) 0f else 1.dp.toPx(); if (tall > gap) drawRect(tones[k], Offset(x(i).toPx() - bar / 2, y + if (k == 0) 0f else 0f), Size(bar, tall - if (k > 0) 1.dp.toPx() else 0f)) }
                }
            }
            for (i in 0..4) At(16.dp, h * i / 4f) { W("${100 - i * 25}%", 10.5, FontWeight.SemiBold, Palette.text2, lines = 1) }
            days.forEachIndexed { i, d -> if (n <= 7 || i % 7 == (n - 1) % 7) At(x(i), h + 16.dp) { W(if (n <= 7) weekday(d.start, arabic, true) else dayMonth(d.start, arabic), 11.0, color = if (i == n - 1) Palette.text else Palette.text2, lines = 1) } }
        }
        Scrub(days.indices.map { if (levels[it].total > 0) x(it) to 0.dp else null }, h) { Reading(tr("%@ in high stress", duration(levels[it].high, arabic)), dayTitle(days[it].start, arabic)) }
    }
}
