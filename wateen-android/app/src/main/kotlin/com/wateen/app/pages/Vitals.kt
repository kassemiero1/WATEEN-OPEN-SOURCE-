package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.shared.health.*
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt

// Health monitor (VitalsView.swift): live heart rate, then each night-time reading against your own range.

/** [oxygen] comes only from a WHOOP export, with the morning it belongs to. */
class VitalsReading(val vitals: List<Vital>, val nights: Int, val zones: HeartZones, val oxygen: Pair<Double, Moment>? = null) {
    companion object {
        fun of(t: Today, now: Moment, cal: com.wateen.shared.time.Cal, oxygen: Pair<Double, Moment>? = null) = VitalsReading(Vital.Kind.entries.map { Vital.of(it, t.nights, now, cal) },
            minOf(7, t.nights.count { !it.isImported && !it.lowQuality && it.restingHR != null && it.outOfBed >= cal.startOfDay(now, -29) }), t.zones, oxygen)
    }
}

val Vital.Kind.metric get() = when (this) { Vital.Kind.BREATHING -> TrendMetric.BREATHING; Vital.Kind.RESTING_HR -> TrendMetric.RESTING_HR; Vital.Kind.HRV -> TrendMetric.HRV; Vital.Kind.SKIN_TEMP -> TrendMetric.SKIN_TEMP }
fun Vital.Kind.number(v: Double) = when (this) { Vital.Kind.BREATHING -> decimal(v); Vital.Kind.SKIN_TEMP -> signed(v); else -> "${v.roundedInt()}" }

internal enum class Mark { TICK, WARN, NONE }
internal class Look(val mark: Mark, val ink: Tone, val fill: Tone)
private val fine = Look(Mark.TICK, Tone(0x13864E, 0x77EBAC), Tone(0xDDF3E7, 0x2D4B42))
private val unknown = Look(Mark.NONE, Palette.text, Palette.text.alpha(0.08f))
private fun warn(t: Tone) = Look(Mark.WARN, t, t.alpha(0.16f))

internal val Vital.look get() = when (status) {
    Vital.Status.CALIBRATING, Vital.Status.NONE -> unknown
    else -> if (severe) warn(Palette.alert) else if (concern) warn(Palette.caution) else fine
}
internal fun oxygenLook(v: Double?) = if (v == null) unknown else if (v < 90) warn(Palette.caution) else fine

private class Tile(val name: String, val icon: Icon, val number: String?, val unit: String, val vital: Vital?, val oxygen: Pair<Double, Moment>?, val about: String) {
    /** The name in full, for a row with room for it. */
    val title get() = vital?.kind?.metric?.title ?: name
    val look get() = vital?.look ?: oxygenLook(oxygen?.first)

    private fun ltr(s: String) = "\u2066$s\u2069"
    private fun num(v: Double?) = v?.let { vital!!.kind.number(it) }.orEmpty()
    val range @Composable get() = if (vital?.low == null || vital.high == null) "" else ltr(num(vital.low) + (if (vital.kind == Vital.Kind.SKIN_TEMP && !isArabic) " to " else " - ") + num(vital.high))
    @Composable fun chip(): String {
        val v = vital
        if (v == null) {
            val o = oxygen?.first ?: return tr("Not from the band")
            val normal = ltr("95% - 100%")
            return if (o >= 95) tr("within %@", normal) else if (o >= 90) tr("near %@", normal) else tr("low < %@", ltr("90%"))
        }
        return when (v.status) {
            Vital.Status.IN_RANGE -> tr("within %@", range)
            // Skin temperature names the whole range, as WHOOP does.
            Vital.Status.NEAR -> tr("near %@", if (v.kind == Vital.Kind.SKIN_TEMP) range else ltr(num(v.nearestEdge)))
            Vital.Status.ABOVE -> if (v.severe) tr("very elevated > %@", ltr(num(v.wideHigh))) else tr("high > %@", ltr(num(v.high)))
            Vital.Status.BELOW -> if (v.severe) tr("very low < %@", ltr(num(v.wideLow))) else tr("low < %@", ltr(num(v.low)))
            else -> tr("Calibrating range")
        }
    }
}

@Composable
private fun tiles(r: VitalsReading): List<Tile> {
    @Composable fun night(kind: Vital.Kind, name: String, icon: Icon, unit: String, about: String) = r.vitals.first { it.kind == kind }.let { v -> Tile(name, icon, v.latest?.let(kind::number), unit, v, null, about) }
    return listOf(
        night(Vital.Kind.BREATHING, "Respiratory rate", Icon.LUNGS, tr("rpm"), "Breaths per minute while you sleep, worked out from the rhythm in your heartbeats. It stays very steady from night to night, so even a small rise is worth noticing."),
        Tile("Blood oxygen (SpO₂)", Icon.OXYGEN, r.oxygen?.first?.let { "${it.roundedInt()}" }, "%", null, r.oxygen, "How much of your blood is carrying oxygen. Your band doesn't send this to Wateen, so it shows only from a Whoop data export."),
        night(Vital.Kind.RESTING_HR, "RHR", Icon.HEART_DOWN, tr("bpm"), "Your lowest steady heart rate while you sleep. A few beats above your normal can follow a hard day, a late meal, alcohol, stress or the start of an illness."),
        night(Vital.Kind.HRV, "HRV", Icon.PULSE, tr("ms"), "The tiny changes in time between heartbeats during sleep. Above your normal usually means your body has recovered well; below it means it's still under load."),
        night(Vital.Kind.SKIN_TEMP, "Skin temp (from baseline)", Icon.THERMOMETER, "°C", "Your wrist skin temperature during sleep, shown as the change from your own normal. A warm room, illness or your cycle can move it."),
    )
}

@Composable
fun VitalsPage(r: VitalsReading, bpm: Int?, start: List<Double> = emptyList(), report: () -> Unit) {
    val beats = remember { mutableStateListOf<Double>().apply { addAll(start) } }
    LaunchedEffect(bpm) { if (bpm != null) { beats += bpm.toDouble(); if (beats.size > 90) beats.removeRange(0, beats.size - 90) } }
    var open by remember { mutableStateOf<Int?>(null) }
    val all = tiles(r)
    val go = LocalGo.current
    if (com.wateen.app.settings.LocalChoices.current.newDesign) NewVitals(r, bpm, beats, all, report) { open = it } else InnerPage("Health monitor", side = 0.dp) {
        HeartRate(bpm, r.zones, beats)
        if (r.nights < 7 && r.vitals.any { it.low == null }) Learning(r.nights)
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 10.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                for (row in all.indices.chunked(2)) Row(Modifier.height(IntrinsicSize.Max), Arrangement.spacedBy(12.dp)) {
                    for (i in row) MonitorTile(all[i], Modifier.weight(1f).fillMaxHeight()) { open = i }
                    if (row.size == 1) Spacer(Modifier.weight(1f))
                }
            }
            Row(Modifier.padding(top = 39.dp).fillMaxWidth().height(54.dp).tap(onClick = report).card().padding(horizontal = 16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Glyph(Icon.SHARE, 20.dp, Palette.text3, 1.7.dp); Caps(tr("Share your health report"), 12.8) }
            W(tr("Printable one-page report of your last 30 days, for your doctor, coach or anyone you choose."), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 14.dp))
            val off = r.vitals.count { it.unusual }
            if (off >= 2) Box(Modifier.padding(top = 24.dp)) { NoticedCard("Worth a look") { Claimed(Claim.PATTERN, tr("%lld of your vitals are outside your usual range. When several move together it can mean your body is fighting something: rest and drink more today.", off)) } }
            W(tr("Wateen is not a medical device. Blood oxygen shows only when it came from a Whoop export, because the band doesn't share it with Wateen."), 12.0, color = Palette.text3, modifier = Modifier.padding(top = if (off >= 2) 12.dp else 24.dp))
        }
    }
    open?.let { i -> FullSheet { VitalCard(all[i], { open = null }) { open = null; go("trend/${it.name}") } } }
}

// The new design: what stands out first, then every reading on its own range.

@Composable
private fun NewVitals(r: VitalsReading, bpm: Int?, beats: List<Double>, all: List<Tile>, report: () -> Unit, open: (Int) -> Unit) = InnerPage("Health monitor") {
    val out = all.filter { it.look.mark == Mark.WARN }
    val (says, line) = vitalsSays(out.map { tr(it.title) }, all.any { it.number != null }, r.vitals.all { it.low == null }, LocalWords.current)
    Says(says, line)
    Column(Modifier.padding(top = 22.dp), Arrangement.spacedBy(12.dp)) {
        LiveCard(bpm, r.zones, beats)
        if (r.nights < 7 && r.vitals.any { it.low == null }) Learning(r.nights, 0.dp, 0.dp)
        Column(Modifier.fillMaxWidth().card(18.dp).padding(horizontal = 16.dp, vertical = 4.dp)) { all.forEachIndexed { i, t -> if (i > 0) Rule(); RangeRow(t) { open(i) } } }
        val off = r.vitals.count { it.unusual }
        if (off >= 2) NoticedCard("Worth a look") { Claimed(Claim.PATTERN, tr("%lld of your vitals are outside your usual range. When several move together it can mean your body is fighting something: rest and drink more today.", off)) }
        Row(Modifier.fillMaxWidth().tap(tr("Share your health report"), onClick = report).card(18.dp).padding(16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Glyph(Icon.SHARE, 21.dp, Palette.text2, 1.7.dp)
            Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { W(tr("Share your health report"), 16.0, FontWeight.SemiBold); W(tr("Printable one-page report of your last 30 days, for your doctor, coach or anyone you choose."), 13.0, color = Palette.text2) }
            Glyph(Icon.FORWARD, 13.dp, Palette.text3, 2.dp)
        }
        W(tr("Wateen is not a medical device. Blood oxygen shows only when it came from a Whoop export, because the band doesn't share it with Wateen."), 12.0, color = Palette.text3, modifier = Modifier.padding(horizontal = 4.dp))
    }
}

/** [out]: the readings outside their range on the side that matters. */
internal fun vitalsSays(out: List<String>, any: Boolean, learning: Boolean, w: Words): kotlin.Pair<String, String?> = when {
    !any -> w.tr("No night yet") to w.tr("Sleep with the band on to see your readings.")
    out.isNotEmpty() -> w.tr("Outside your usual range") to out.joinToString(if (w.arabic) "، " else ", ")
    learning -> w.tr("Getting to know you") to w.tr("Wateen is learning what's usual for you.")
    else -> w.tr("Nothing stands out") to w.tr("Last night's readings, each against your own nights.")
}

/** Your heart rate now, its line since the page opened, and the zone it's in. */
@Composable
private fun LiveCard(bpm: Int?, zones: HeartZones, beats: List<Double>) = Part {
    val zone = bpm?.let { zones.zone(it.toDouble()) }
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.SpaceBetween, Alignment.CenterVertically) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) { Glyph(Icon.HEART, 16.dp, Palette.heartRate); W(tr("Heart rate"), 14.0, FontWeight.SemiBold, Palette.text2, lines = 1) }
            NumberAndUnit(tr("bpm")) { Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                W(bpm?.toString() ?: "—", 46.0, FontWeight.Bold, if (bpm == null) Palette.text3 else Palette.text, Modifier.alignByBaseline(), Face.NUMBER, lines = 1); W(tr("bpm"), 15.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1)
            } }
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(9.dp)) {
            W(tr("Zone %lld", zone?.let { it + 1 } ?: 0), 15.0, FontWeight.SemiBold, lines = 1)
            LeftToRight { Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) { for (i in 0..4) Box(Modifier.size(20.dp, 5.dp).background(if (zone != null && i <= zone) zoneTints[i] else Palette.track.now, CircleShape)) } }
        }
    }
    if (beats.size > 1) LiveLine(beats, Modifier.padding(top = 12.dp).fillMaxWidth().height(90.dp))
    else W(tr("Your heart rate shows here while the band is on."), 14.0, color = Palette.text2, modifier = Modifier.padding(top = 10.dp))
}

/** A reading, and where it sits on your own range. */
@Composable
private fun RangeRow(t: Tile, tap: () -> Unit) = Column(Modifier.fillMaxWidth().tap(tr(t.name), onClick = tap).padding(vertical = 14.dp), Arrangement.spacedBy(10.dp)) {
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Box(Modifier.width(24.dp), Alignment.Center) { Glyph(t.icon, 20.dp, Palette.text2, 1.5.dp) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            W(tr(t.title), 16.0, FontWeight.SemiBold, lines = 1, shrinkTo = 0.7)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { ChipMark(t.look); W(t.chip(), 13.0, color = when (t.look.mark) { Mark.TICK -> t.look.ink; Mark.WARN -> Palette.text; Mark.NONE -> Palette.text2 }, lines = 1, shrinkTo = 0.8) }
        }
        NumberAndUnit(t.unit.takeIf { t.number != null }) { Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            W(t.number ?: "—", 27.0, FontWeight.Bold, if (t.number == null) Palette.text3 else Palette.text, Modifier.alignByBaseline(), Face.NUMBER, lines = 1)
            if (t.number != null) W(t.unit, 13.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1)
        } }
        Glyph(Icon.FORWARD, 12.dp, Palette.text3, 2.dp)
    }
    val v = t.vital?.latest ?: t.oxygen?.first; val low = if (t.vital == null) 95.0 else t.vital.low; val high = if (t.vital == null) 100.0 else t.vital.high
    if (v != null && low != null && high != null) RangeBar(v, low, high, t.look.ink, if (t.vital == null) 100.0 else null)
}

/** The usual range as the bright part of a line, with last night's reading as a dot. */
@Composable
private fun RangeBar(v: Double, low: Double, high: Double, ink: Tone, most: Double?) = LeftToRight {
    val wide = maxOf(high - low, 0.1); val from = minOf(low - wide * 0.8, v - wide * 0.15); val to = most ?: maxOf(high + wide * 0.8, v + wide * 0.15)
    val track = Palette.track.now; val usual = Palette.text.now.copy(alpha = 0.26f); val dot = ink.now; val edge = cardBottom.now
    Canvas(Modifier.fillMaxWidth().height(14.dp).clearAndSetSemantics {}) {
        fun x(a: Double) = (7.dp.toPx() + (size.width - 14.dp.toPx()) * ((a - from) / (to - from)).toFloat())
        val h = 6.dp.toPx(); val y = (size.height - h) / 2; val round = androidx.compose.ui.geometry.CornerRadius(h / 2)
        drawRoundRect(track, Offset(0f, y), androidx.compose.ui.geometry.Size(size.width, h), round)
        drawRoundRect(usual, Offset(x(low), y), androidx.compose.ui.geometry.Size(maxOf(h, x(high) - x(low)), h), round)
        val at = Offset(x(v), size.height / 2); drawCircle(edge, 7.dp.toPx(), at); drawCircle(dot, 5.dp.toPx(), at)
    }
}

private val lineBlue = hex(0x3D8FE0)

@Composable
private fun HeartRate(bpm: Int?, zones: HeartZones, beats: List<Double>) {
    val zone = bpm?.let { zones.zone(it.toDouble()) }
    val ink = Palette.text.now
    Box(Modifier.fillMaxWidth().drawWithContent {
        val canvas = drawContext.canvas
        canvas.saveLayer(Rect(Offset.Zero, size), Paint())
        var x = 0f; while (x <= size.width) { drawLine(ink.copy(alpha = 0.05f), Offset(x, 0f), Offset(x, size.height), 1.dp.toPx()); x += 14.6.dp.toPx() }
        var y = 0f; while (y <= size.height) { drawLine(ink.copy(alpha = 0.05f), Offset(0f, y), Offset(size.width, y), 1.dp.toPx()); y += 14.6.dp.toPx() }
        drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color.Black, Color.Black, Color.Transparent)), blendMode = BlendMode.DstIn)
        canvas.restore()
        drawContent()
    }.padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 16.dp)) {
        LiveLine(beats, Modifier.padding(start = 64.dp, top = 8.dp).fillMaxWidth().height(120.dp))
        Column(Modifier.semantics(mergeDescendants = true) {}) {
            Caps(tr("Heart rate"), 12.5)
            Glyph(Icon.HEART, 21.dp, always(0x3D8FE0), modifier = Modifier.padding(top = 8.dp))
            W(bpm?.toString() ?: "—", 34.0, FontWeight.Bold, if (bpm == null) Palette.text3 else Palette.text, Modifier.padding(top = 2.dp), Face.NUMBER, lines = 1)
            Caps(tr("bpm"), 10.5, Palette.text2)
            W(tr("Zone %lld", zone?.let { it + 1 } ?: 0), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 8.dp))
            Row(Modifier.padding(top = 7.dp), Arrangement.spacedBy(2.dp)) { for (i in 0..4) Box(Modifier.size(20.dp, 2.dp).background(if (zone != null && i <= zone) zoneTints[i] else Palette.track.now, CircleShape)) }
        }
    }
}

/** Beats received while the page is open, the newest at the right. */
@Composable
private fun LiveLine(beats: List<Double>, modifier: Modifier) {
    val grey = Palette.text2.now
    val per = tr("bpm")
    Box(modifier.drawWithContent {
        val canvas = drawContext.canvas
        canvas.saveLayer(Rect(Offset(0f, -60.dp.toPx()), Offset(size.width, size.height)), Paint())
        drawContent()
        val fade = arrayOf(0f to Color.Transparent, 0.22f to Color.Black, 1f to Color.Black)
        drawRect(Brush.horizontalGradient(*fade), Offset(0f, -60.dp.toPx()), androidx.compose.ui.geometry.Size(size.width, size.height + 60.dp.toPx()), blendMode = BlendMode.DstIn)
        canvas.restore()
    }) {
        LeftToRight {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val w = maxWidth - 10.dp; val h = maxHeight
                // At least 60 bpm tall, centred on the beats: a beat or two of change stays a near-flat line.
                val least = beats.minOrNull() ?: 60.0; val most = beats.maxOrNull() ?: 100.0
                val half = maxOf(30.0, (most - least) / 2 + 10); val low = (least + most) / 2 - half; val high = (least + most) / 2 + half
                val dots: List<Pair<Dp, Dp>> = beats.mapIndexed { i, v -> (if (beats.size == 1) w else w * (i / (beats.size - 1f))) to h * (1 - (v - low) / maxOf(1.0, high - low)).toFloat() }
                Canvas(Modifier.matchParentSize()) {
                    drawLine(grey, Offset(w.toPx(), 0f), Offset(w.toPx(), size.height), 1.dp.toPx(), pathEffect = dashes(3.dp.toPx(), 4.dp.toPx()))
                    val at = dots.map { Offset(it.first.toPx(), it.second.toPx()) }
                    if (at.size > 1) {
                        val line = Path().apply { moveTo(at[0].x, at[0].y); at.drop(1).forEach { lineTo(it.x, it.y) } }
                        drawPath(Path().apply { addPath(line); lineTo(at.last().x, size.height); lineTo(at[0].x, size.height); close() }, Brush.verticalGradient(listOf(lineBlue.copy(alpha = 0.35f), lineBlue.copy(alpha = 0f)), at.minOf { it.y }, size.height))
                        drawPath(line, lineBlue, style = Stroke(2.5.dp.toPx(), join = StrokeJoin.Round))
                    }
                    at.lastOrNull()?.let { drawCircle(Color.Black.copy(alpha = 0.35f), 7.5.dp.toPx(), it); drawCircle(Color.White, 4.dp.toPx(), it) }
                }
                Scrub(dots, h, color = { lineBlue }, ticks = false) { i -> Reading("${beats[i].roundedInt()} $per", null) }
            }
        }
    }
}

@Composable
private fun Learning(nights: Int, side: Dp = 16.dp, top: Dp = 24.dp) = Column(Modifier.padding(horizontal = side).padding(top = top).fillMaxWidth().background(Tone(0xF1E6F4, 0x352A3B).now, RoundedCornerShape(16.dp)).padding(horizontal = 16.dp, vertical = 18.dp), Arrangement.spacedBy(16.dp)) {
    W(tr("Wear your band to sleep %lld more nights to calibrate.", maxOf(0, 7 - nights)), 15.0)
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { for (i in 0..6) Box(Modifier.weight(1f).height(4.dp).background(if (i < nights) hex(0xC456D8) else Palette.text.now.copy(alpha = 0.18f), CircleShape)) }
}

@Composable
private fun MonitorTile(t: Tile, modifier: Modifier, tap: () -> Unit) = Column(modifier.heightIn(min = 125.dp).tap(tr(t.name), onClick = tap).card(16.dp).padding(10.dp)) {
    Row(Modifier.heightIn(min = 20.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Box(Modifier.size(21.dp, 20.dp), Alignment.CenterStart) { Glyph(t.icon, 18.dp, Palette.text2, 1.4.dp) }; Caps(tr(t.name).replace("(from ", "(from\u00A0"), 9.7, Palette.text2, Modifier.weight(1f)) }
    Spacer(Modifier.heightIn(min = 8.dp).weight(1f))
    NumberAndUnit(t.unit.takeIf { t.number != null }) {
        Row(Modifier.fillMaxWidth(), if (isArabic && !(t.number != null && arabicUnit(t.unit))) Arrangement.spacedBy(4.dp, Alignment.End) else Arrangement.spacedBy(4.dp)) {
            W(t.number ?: "--", 34.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1)
            if (t.number != null) if (t.unit == "%") W(t.unit, 20.0, FontWeight.SemiBold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1) else W(t.unit, 15.0, modifier = Modifier.alignByBaseline(), lines = 1)
            if (t.number != null) t.oxygen?.let { W(dayMonth(it.second, isArabic), 11.0, color = Palette.text3, modifier = Modifier.padding(start = 4.dp).alignByBaseline(), lines = 1) }
        }
    }
    Spacer(Modifier.height(8.dp))
    Row(Modifier.height(18.dp).background(t.look.fill.now, RoundedCornerShape(4.dp)).padding(horizontal = 5.dp), Arrangement.spacedBy(5.5.dp), Alignment.CenterVertically) { ChipMark(t.look); W(t.chip(), 10.75, FontWeight.SemiBold, t.look.ink, face = Face.NUMBER, lines = 1, shrinkTo = 0.8) }
}

@Composable
private fun ChipMark(l: Look) = when (l.mark) {
    Mark.TICK -> l.ink.now.let { c -> LeftToRight { Canvas(Modifier.size(7.dp, 5.5.dp)) { drawPath(Path().apply { moveTo(0f, size.height * 0.55f); lineTo(size.width * 0.36f, size.height); lineTo(size.width, 0f) }, c, style = Stroke(1.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)) } } }
    Mark.WARN -> W("!", 10.75, FontWeight.Bold, l.ink, face = Face.NUMBER, lines = 1)
    Mark.NONE -> Box(Modifier.size(5.dp).background(l.ink.now, CircleShape))
}

private val cardGround = Tone(0xFFFFFF, 0x2A2E32)

/** What a tile means and where last night sat. */
@Composable
private fun VitalCard(t: Tile, close: () -> Unit, trend: (TrendMetric) -> Unit) {
    androidx.activity.compose.BackHandler(onBack = close)
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.6f)).clickable(null, null, onClick = close), Alignment.Center) {
        Column(Modifier.padding(horizontal = 26.dp).widthIn(max = 340.dp).fillMaxWidth().background(cardGround.now, RoundedCornerShape(16.dp)).clickable(null, null) {}.padding(start = 20.dp, end = 20.dp, bottom = 24.dp)) {
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
                Glyph(t.icon, 32.dp, Palette.text2, 1.5.dp, Modifier.padding(top = 24.dp))
                Box(Modifier.offset(x = 12.dp).size(44.dp).tap(tr("Close"), onClick = close), Alignment.Center) { Glyph(Icon.CLOSE, 15.dp, Palette.text, 2.1.dp) }
            }
            Row(Modifier.padding(top = 14.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp)) {
                Box(Modifier.size(22.dp).background(t.look.fill.now, RoundedCornerShape(4.dp)), Alignment.Center) { ChipMark(t.look) }
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { Caps(tr(t.name), 12.0); if (t.vital?.kind == Vital.Kind.BREATHING) ClaimChip(Claim.ESTIMATE) }
                    Caps(t.chip(), 12.0, Palette.text2)
                }
            }
            W(tr(t.about), 15.5, modifier = Modifier.padding(top = 10.dp), lineSpacing = 3.0)
            val v = t.vital
            val told = if (v == null) t.oxygen?.let { tr("From your Whoop export, %@. Most people sit at 95%% to 100%%.", dayMonthYear(it.second, isArabic)) }
            else when (v.status) {
                Vital.Status.IN_RANGE -> tr("Last night was within your usual range (%@).", t.range)
                Vital.Status.NEAR -> tr("Last night was just outside your usual range (%@).", t.range)
                Vital.Status.ABOVE -> tr("Last night was above your usual range (%@).", t.range)
                Vital.Status.BELOW -> tr("Last night was below your usual range (%@).", t.range)
                else -> tr("Your range is learned after 7 nights with the band in the last 30 days. Then each morning shows whether last night was below, within or above it.")
            }
            if (told != null) W(told, 15.5, modifier = Modifier.padding(top = 16.dp), lineSpacing = 3.0)
            W(tr("This is not a medical device. Talk to a doctor before making medical decisions."), 12.0, color = Palette.text2, modifier = Modifier.padding(top = 14.dp))
            if (v != null) OutlineButton("Open trend view", Modifier.padding(top = 20.dp)) { trend(v.kind.metric) }
        }
    }
}
