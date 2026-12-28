package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.wateen.app.age.*
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.labs.TubeRing
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.age.Healthspan
import com.wateen.shared.age.WateenAge
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.abs
import kotlin.math.roundToInt

// The new design's Health tab, after WHOOP's (NewHealth.swift). The numbers are the same ones the earlier layout shows.

object Grounds {
    val health = Tone(0xCFE6E6, 0x15474F)
    val labs = Tone(0xC6E9D8, 0x1D7D5B)
}

/** The page's light: a colour from the top corner. It stays put while the page scrolls. */
@Composable
fun BoxScope.CornerGround(color: Tone, shade: Boolean = false) {
    val c = color.now; val dark = shade && LocalDark.current
    Box(Modifier.matchParentSize().drawWithCache {
        val rtl = layoutDirection == LayoutDirection.Rtl; val r = 430.dp.toPx()
        val light = Brush.radialGradient(listOf(c.copy(alpha = 0.95f), c.copy(alpha = 0.45f), c.copy(alpha = 0f)), Offset(if (rtl) 0f else size.width, 0f), r)
        val dim = Brush.radialGradient(listOf(Color.Black.copy(alpha = 0.75f), Color.Transparent), Offset(if (rtl) size.width else 0f, 0f), 420.dp.toPx())
        onDrawBehind { if (dark) drawRect(dim); drawRect(light) }
    })
}

/** "slower vs. last week": a small coloured label with an arrow. [up] null: no change. */
@Composable
fun ChangeChip(text: String, up: Boolean?, good: Boolean, modifier: Modifier = Modifier) {
    val ink = if (up == null) Palette.text2 else if (good) Tone(0x0E8A4F, 0x19EC8A) else Tone(0xB56A10, 0xF5A73B)
    Row(modifier.background(ink.now.copy(alpha = 0.17f), RoundedCornerShape(4.dp)).heightIn(min = 22.dp).padding(horizontal = 7.dp), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) {
        if (up != null) Glyph(if (up) Icon.UP else Icon.DOWN, 8.dp, ink)
        W(text, 12.5, FontWeight.SemiBold, ink, lines = 1)
    }
}

/** Today's stress since you fell asleep, its high minutes, and a usual same weekday's by this time. */
class HighStress(val points: List<StressPoint>, val minutes: Double, val typical: Double?)

@Composable
fun NewHealthTop(t: Today?, vitals: List<Vital>, left: Int, now: Moment, stress: StressSource?) {
    val go = LocalGo.current; val choices = LocalChoices.current
    val recent = t?.oxygen?.takeIf { o -> Cal().let { c -> o.day >= c.startOfDay(now, -1) } }?.value
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        if (!choices.ageHidden) NewAge(LocalAge.current)
        LabsDoor { go("labs") }
        Monitor(vitals, recent, t, left) { go("vitals") }
        HighStressCard(t, left, now, stress) { go("stress") }
    }
}

@Composable
private fun NewAge(h: Healthspan?) = Column(horizontalAlignment = Alignment.CenterHorizontally) {
    val go = LocalGo.current; val open = LocalChoices.current.ageRevealed; val r = h?.age
    Box(Modifier.fillMaxWidth(), Alignment.Center) {
        AgeOrb(236.dp, if (r == null) OrbLook.locked else if (open) OrbLook.of(r.gap) else OrbLook.hidden, if (open) r?.pace ?: 1.0 else 1.0, touchable = true) {
            if (r == null) Glyph(Icon.LOCK, 30.dp, always(0xFFFFFF, 0.85f)) else if (open) AgeWords(r, 40.0)
        }
    }
    val fill = Palette.card.now; val edge = Palette.text.now
    // The card grows out of the page under the orb: no edge at the top, whole at the bottom.
    Column(Modifier.fillMaxWidth().tap { go("age") }.drawWithCache {
        val round = CornerRadius(14.dp.toPx()); val line = 1.dp.toPx()
        val body = Brush.verticalGradient(listOf(fill.copy(alpha = 0f), fill)); val rim = Brush.verticalGradient(0.3f to edge.copy(alpha = 0f), 1f to edge.copy(alpha = 0.14f))
        onDrawBehind { drawRoundRect(body, cornerRadius = round); drawRoundRect(rim, Offset(line / 2, line / 2), Size(size.width - line, size.height - line), round, style = Stroke(line)) }
    }.padding(start = 14.dp, end = 14.dp, top = 18.dp, bottom = 14.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(14.dp)) {
        @Composable fun button(words: String, fill: Color, ink: Tone) = Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).background(fill, RoundedCornerShape(8.dp)), Alignment.Center) { Caps(tr(words), 13.0, ink) }
        if (r != null && open) { PaceGauge(r.pace, r.days, h.weeks.getOrNull(1)?.age?.pace); button("Go to Wateen Age", Palette.text.now.copy(alpha = 0.1f), Palette.text) }
        else if (r != null) { W(tr("Ready to view your Wateen Age?"), 20.0, FontWeight.SemiBold); W(tr("See how your habits are shaping your long-term health."), 15.0, color = Palette.body); button("Reveal Wateen Age", hex(0x19EC8A), always(0x000000)) }
        else {
            val days = h?.averages?.days ?: 0
            Caps(tr("Unlock Wateen Age"), 15.0)
            W(tr("%lld more days to unlock your Wateen Age.", maxOf(0, WateenAge.MIN_DAYS - days)), 15.0, color = Palette.body)
            Box(Modifier.fillMaxWidth().height(6.dp).background(Palette.raised.now, CircleShape)) { Box(Modifier.fillMaxWidth(minOf(1f, days / WateenAge.MIN_DAYS.toFloat())).fillMaxHeight().background(hex(0xC85BE0), CircleShape)) }
        }
    }
}

@Composable
private fun DoorTitle(name: String) = Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { Caps(tr(name), 14.0); Glyph(Icon.FORWARD, 14.dp, Palette.text2, 1.9.dp) }

@Composable
private fun LabsDoor(tap: () -> Unit) {
    val glow = Grounds.labs.now
    Column(Modifier.fillMaxWidth().tap(onClick = tap).card(14.dp).drawBehind {
        drawRect(Brush.radialGradient(listOf(glow.copy(alpha = 0.95f), glow.copy(alpha = 0.25f), glow.copy(alpha = 0f)), Offset(if (layoutDirection == LayoutDirection.Rtl) 0f else size.width, 0f), 210.dp.toPx()))
    }.padding(18.dp).semantics(mergeDescendants = true) {}) {
        DoorTitle("Lab results")
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(12.dp)) {
                W(tr("Get deeper health insights by adding your lab results from doctor visits to your band data."), 15.0, color = Palette.body)
                val blue = Tone(0x2F6FD0, 0x6FA8FF)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { Caps(tr("Get started"), 13.0, blue); Glyph(Icon.ARROW, 15.dp, blue, 2.dp) }
            }
            TubeRing(Modifier.size(104.dp, 112.dp))
        }
    }
}

/** A chip's tick, warning or dot in a small square. */
@Composable
private fun Square(look: Look, side: Double, fill: Color = look.fill.now) = Box(Modifier.size(side.dp).background(fill, RoundedCornerShape((side / 5).dp)), Alignment.Center) {
    when (look.mark) {
        Mark.TICK -> Glyph(Icon.CHECK, (side * 0.55).dp, look.ink, 2.2.dp)
        Mark.WARN -> W("!", side * 0.62, FontWeight.Bold, look.ink, face = Face.NUMBER, lines = 1)
        Mark.NONE -> Box(Modifier.size(6.dp).background(Palette.text3.now, CircleShape))
    }
}

@Composable
private fun Monitor(vitals: List<Vital>, oxygen: Double?, t: Today?, left: Int, tap: () -> Unit) {
    fun of(k: Vital.Kind) = vitals.first { it.kind == k }.look
    val all = listOf(Triple("Resp", Icon.LUNGS, of(Vital.Kind.BREATHING)), Triple("SpO₂", Icon.OXYGEN, oxygenLook(oxygen)), Triple("RHR", Icon.HEART_DOWN, of(Vital.Kind.RESTING_HR)),
        Triple("HRV", Icon.PULSE, of(Vital.Kind.HRV)), Triple("Temp", Icon.THERMOMETER, of(Vital.Kind.SKIN_TEMP)))
    val read = all.count { it.third.mark != Mark.NONE }; val good = all.count { it.third.mark == Mark.TICK }
    Column(Modifier.fillMaxWidth().tap(onClick = tap).card(14.dp).padding(18.dp), Arrangement.spacedBy(18.dp)) {
        DoorTitle("Health monitor")
        Row(verticalAlignment = Alignment.CenterVertically) {
            for ((i, m) in all.withIndex()) {
                if (i > 0) Box(Modifier.size(1.dp, 84.dp).background(Palette.separator.now))
                val label = tr(m.first); val state = tr(when (m.third.mark) { Mark.NONE -> "No reading yet"; Mark.TICK -> "Within range"; Mark.WARN -> "Out of range" })
                Column(Modifier.weight(1f).clearAndSetSemantics { contentDescription = label; stateDescription = state }, Arrangement.spacedBy(11.dp), Alignment.CenterHorizontally) {
                    Box(Modifier.size(30.dp, 28.dp), Alignment.Center) { Glyph(m.second, 23.dp, Palette.text2, 1.4.dp) }
                    Caps(label, 11.5, lines = 1, shrinkTo = 0.7)
                    Square(m.third, 24.0)
                }
            }
        }
        if (read > 0) Row(Modifier.fillMaxWidth().background(well.now, RoundedCornerShape(10.dp)).heightIn(min = 44.dp).padding(horizontal = 12.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            if (good == read) Square(Look(Mark.TICK, Palette.onInk, Tone(0x13A866, 0x19EC8A)), 22.0) else Square(Look(Mark.WARN, always(0x000000), Palette.caution), 22.0)
            W(tr("%lld/%lld metrics within range", good, read), 15.0)
        }
        if (left > 0) Column(Modifier.fillMaxWidth().background(well.now, RoundedCornerShape(10.dp)).padding(16.dp), Arrangement.spacedBy(14.dp)) {
            W(if (left == 1) tr("Wear the band to sleep for 1 more night to unlock.") else tr("Wear the band to sleep for %lld more nights to unlock.", left), 16.0)
            val had = t?.baseline?.nights ?: 0
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) { for (i in 0 until minOf(14, left + had)) Box(Modifier.weight(1f).height(5.dp).background(if (i < had) hex(0xC85BE0) else Palette.raised.now, CircleShape)) }
        }
    }
}
/** Darker than the card it sits in. */
internal val well = Tone(0x000000, 0x000000, 0.05f, 0.25f)

@Composable
private fun HighStressCard(t: Today?, left: Int, now: Moment, source: StressSource?, tap: () -> Unit) {
    var read by remember { mutableStateOf<HighStress?>(null) }
    // Read again when the band's data changes.
    LaunchedEffect(t) { if (source != null && source.ready) read = source.high() }
    val s = read; val last = s?.points?.lastOrNull()?.time
    val more = t?.stress?.points.orEmpty().filter { last == null || it.time > last }
    val points = s?.points.orEmpty() + more
    val minutes = (s?.minutes ?: 0.0) + StressDay(more).highMinutes
    Column(Modifier.fillMaxWidth().tap(onClick = tap).card(14.dp).padding(18.dp), Arrangement.spacedBy(20.dp)) {
        DoorTitle("Stress monitor")
        if (points.any { it.value != null }) Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.width(138.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(5.dp)) {
                Caps(tr("Today's high stress"), 11.5, Palette.text2)
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) { W(clock(minutes), 30.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1); W(tr("hr"), 16.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1) }
                s?.typical?.let { usual ->
                    val up = if (abs(minutes - usual) < 1) null else minutes > usual
                    val said = tr(if (up == null) "About the same as a typical %@" else if (up) "Higher than on a typical %@" else "Lower than on a typical %@", weekday(now, isArabic, false))
                    ChangeChip(tr("vs. typical %@", weekday(now, isArabic, true)), up, up != true, Modifier.clearAndSetSemantics { contentDescription = said })
                }
            }
            StressSpark(points, Modifier.weight(1f).height(96.dp))
        } else PendingNote(tr("Stress shows here once the band has a few minutes of still heart rate today."))
        if (left > 0) Column(Modifier.fillMaxWidth().background(Palette.raised.now, RoundedCornerShape(12.dp)).padding(14.dp), Arrangement.spacedBy(10.dp)) {
            W(tr("Wear the band to sleep tonight to calibrate"), 15.0)
            Row(Modifier.widthIn(max = 220.dp), Arrangement.spacedBy(5.dp)) { for (i in 0..2) Box(Modifier.weight(1f).height(4.dp).background(if (i < 3 - left) Palette.ai.now else Palette.text.now.copy(alpha = 0.18f), CircleShape)) }
        }
    }
}

/** The day's stress as one small line, blue when low to orange when high, ending now. */
@Composable
private fun StressSpark(points: List<StressPoint>, modifier: Modifier) = LeftToRight {
    val high = StressTint.high.now; val mid = StressTint.medium.now; val low = StressTint.low.now
    val ink = Palette.text.now; val grey = Palette.text2.now; val halo = Palette.pageBottom.now.copy(alpha = 0.7f)
    Canvas(modifier.clearAndSetSemantics {}.graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithCache {
        // The oldest readings fade in from the words beside them.
        val fade = Brush.horizontalGradient(0f to Color.Black.copy(alpha = 0.35f), 0.16f to Color.Black)
        onDrawWithContent { drawContent(); drawRect(fade, blendMode = BlendMode.DstIn) }
    }) {
        val first = points.firstOrNull()?.time ?: return@Canvas; val last = points.lastOrNull { it.value != null } ?: return@Canvas
        val span = last.time.since(first).coerceAtLeast(60.0); val w = size.width - 7.dp.toPx(); val top = 6.dp.toPx(); val h = size.height - 12.dp.toPx()
        fun at(p: StressPoint, v: Double) = Offset(w * (p.time.since(first) / span).toFloat(), top + h * (1 - v.coerceIn(0.0, 3.0) / 3).toFloat())
        for (i in 0..3) drawRect(ink.copy(alpha = 0.1f), Offset(0f, top + h * i / 3 - 0.4.dp.toPx()), Size(w, 0.8.dp.toPx()))
        // One point for every few minutes: the card is too narrow for more.
        val step = maxOf(1, points.size / 160); val line = Path(); var on = false; var before: Moment? = null
        for (i in points.indices step step) {
            val block = points.subList(i, minOf(points.size, i + step)); val values = block.mapNotNull { it.value }
            if (values.isEmpty()) { on = false; continue }
            before?.let { b -> if (points[i].time.since(b) > step * 60 + 600) on = false }
            val p = at(points[i], values.average())
            if (on) line.lineTo(p.x, p.y) else { line.moveTo(p.x, p.y); on = true }
            before = block.last().time
        }
        drawPath(line, Brush.verticalGradient(0f to high, 0.5f to mid, 0.9f to low, startY = top, endY = top + h), style = Stroke(1.6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        val end = at(last, last.value ?: 0.0)
        drawLine(grey, Offset(end.x, 0f), Offset(end.x, size.height), 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
        drawCircle(halo, 7.dp.toPx(), end); drawCircle(ink, 5.dp.toPx(), end)
    }
}
