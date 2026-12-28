package com.wateen.app.home

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.shared.health.StressMonitor
import com.wateen.shared.health.StressPoint
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.sqrt

// HomeCharts.swift: today's stress line, and the week of strain and recovery.

/** Word and colour of a stress level. */
fun stressLook(v: Double): Pair<String, Tone> = when (StressMonitor.level(v)) {
    StressMonitor.Level.LOW -> "Low" to Tone(0x4F86C6, 0x6FA8DC)
    StressMonitor.Level.MEDIUM -> "Medium" to Tone(0x1E9E5A, 0x6EEDA5)
    StressMonitor.Level.HIGH -> "High" to Tone(0xD9821E, 0xF5A73B)
}

/** When a reading was taken: its minute's end, or now while the minute is still filling. */
fun StressPoint.readAt(now: Moment): Moment = minOf(now, time + StressMonitor.STEP)

/** Today's stress readings, as of [now]. */
data class StressChart(val points: List<StressPoint>, val now: Moment)

/** One day of the week chart. */
data class WeekDay(val name: String, val number: String, val strain: Double?, val recovery: Int?, val today: Boolean)

@Composable
private fun ChartCard(title: String, trailing: @Composable () -> Unit, content: @Composable () -> Unit) =
    Column(Modifier.fillMaxWidth().card().padding(14.dp), Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { Caps(title, 12.0, spread = 0.12, lines = 1); trailing() }
        content()
    }

/** A quiet note where a chart has nothing to show yet. */
@Composable
fun PendingNote(text: String) = Row(Modifier.padding(top = 8.dp), Arrangement.spacedBy(8.dp)) {
    Glyph(Icon.WAVES, 22.dp, Palette.text3, 1.2.dp)
    W(text, 13.0, color = Palette.body)
}

/** Text centred on a point, whatever its size. */
@Composable
private fun At(x: Dp, y: Dp, anchor: Float = 0.5f, content: @Composable () -> Unit) = Box(Modifier.layout { m, _ ->
    val p = m.measure(androidx.compose.ui.unit.Constraints())
    layout(0, 0) { p.place((x.toPx() - p.width * anchor).toInt(), (y.toPx() - p.height / 2f).toInt()) }
}) { content() }

@Composable
fun StressCard(s: StressChart, nightsLeft: Int) {
    val points = remember(s) { s.points.filter { it.value != null } }
    var picked by remember(s) { mutableStateOf<StressPoint?>(null) }
    ChartCard(tr("Stress monitor"), { Glyph(Icon.FORWARD, 14.dp, weight = 1.9.dp) }) {
        val shown = picked ?: points.lastOrNull()
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
            val time = shown?.readAt(s.now)?.clock
            W(if (time == null) tr("No reading yet") else if (picked == null) tr("Last updated %@", time) else time, 14.0, color = Palette.text2, modifier = Modifier.weight(1f).alignByBaseline(), lines = 1)
            shown?.value?.let { v ->
                val (word, tone) = stressLook(v)
                Caps(tr(word), 12.0, tone, Modifier.alignByBaseline(), 0.12, lines = 1)
                W(one(v), 22.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1)
            }
        }
        if (points.size >= 2) StressLine(remember(points) { thinned(points) }, points, picked) { picked = it }
        else PendingNote(tr("Stress shows here once the band has a few minutes of still heart rate today."))
        if (nightsLeft > 0) Column(Modifier.fillMaxWidth().background(Palette.raised.now, RoundedCornerShape(12.dp)).padding(14.dp), Arrangement.spacedBy(10.dp)) {
            W(tr("Wear the band to sleep tonight to calibrate"), 15.0)
            Row(Modifier.widthIn(max = 220.dp), Arrangement.spacedBy(5.dp)) {
                for (i in 0..2) Box(Modifier.weight(1f).height(4.dp).background(if (i < 3 - nightsLeft) Palette.ai.now else Palette.text.now.copy(alpha = 0.18f), CircleShape))
            }
        }
    }
}

/** One point per 5 minutes once there are many: their mean, at the last one's time. */
internal fun thinned(points: List<StressPoint>): List<StressPoint> =
    if (points.size <= 300) points else points.groupBy { floor(it.time.t / 300) }.values.map { b -> StressPoint(b.last().time, b.mapNotNull { it.value }.average(), b.any { it.active }) }

/** Whole hours between two times, about four of them. */
internal fun hourTicks(start: Moment, end: Moment, cal: Cal): List<Moment> {
    val hours = end.since(start) / 3600
    val step = listOf(1, 2, 3, 4, 6, 12).firstOrNull { hours / it <= 4.5 } ?: 24
    val first = start + (3600 - (cal.minuteOfDay(start) % 60) * 60 - (start.t % 60))
    return generateSequence(first) { it + 3600.0 }.takeWhile { it <= end }.filter { cal.minuteOfDay(it) / 60 % step == 0 }.take(8).toList()
}

@Composable
private fun StressLine(line: List<StressPoint>, all: List<StressPoint>, picked: StressPoint?, pick: (StressPoint?) -> Unit) = LeftToRight {
    val about = tr("Stress through the day")
    BoxWithConstraints(Modifier.fillMaxWidth().height(130.dp).clearAndSetSemantics { contentDescription = about }) {
        val w = maxWidth - 20.dp
        val h = 110.dp
        val start = line.first().time
        val span = maxOf(60.0, line.last().time.since(start))
        fun x(t: Moment) = w * (t.since(start) / span).toFloat()
        fun y(v: Double) = h * (1 - v.coerceIn(0.0, 3.0) / 3).toFloat()
        val rule = Palette.separator.now
        val green = Palette.recoveryHigh.now
        val ink = Palette.text2.now
        val mark = picked?.value?.let { stressLook(it).second.now }
        val finger = Modifier.pointerInput(all) {
            fun at(px: Float) { val t = start + span * (px / w.toPx()).coerceIn(0f, 1f); pick(all.minByOrNull { abs(it.time.since(t)) }) }
            detectDragGesturesAfterLongPress({ at(it.x) }, { pick(null) }, { pick(null) }) { change, _ -> change.consume(); at(change.position.x) }
        }
        Canvas(Modifier.size(w, h).then(finger)) {
            for (i in 0..3) drawLine(rule, Offset(0f, y(i.toDouble()).toPx()), Offset(size.width, y(i.toDouble()).toPx()), 0.5.dp.toPx())
            val dots = line.map { Offset(x(it.time).toPx(), y(it.value ?: 0.0).toPx()) }
            val path = smooth(dots)
            val fill = Path().apply { addPath(path); lineTo(dots.last().x, size.height); lineTo(dots.first().x, size.height); close() }
            drawPath(fill, Brush.verticalGradient(listOf(green.copy(alpha = 0.35f), green.copy(alpha = 0f)), dots.minOf { it.y }, size.height))
            drawPath(path, green, style = Stroke(1.4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            if (picked != null && mark != null) {
                val on = line.minByOrNull { abs(it.time.since(picked.time)) }!!
                val c = Offset(x(on.time).toPx(), y(on.value ?: 0.0).toPx())
                drawLine(ink, Offset(c.x, 0f), Offset(c.x, size.height), 1.dp.toPx())
                drawCircle(mark, 5.dp.toPx(), c)
            }
        }
        for (i in 0..3) At(w + 12.dp, y(i.toDouble())) { W("$i", 10.0, color = Palette.text2, lines = 1) }
        val cal = Cal()
        for (t in hourTicks(start, line.last().time, cal)) At(x(t), h + 12.dp) { W(hour(t, isArabic), 10.0, color = Palette.text2, lines = 1) }
    }
}

/** A smooth line that never overshoots between points (monotone cubic, Fritsch-Carlson). */
private fun smooth(p: List<Offset>): Path {
    val path = Path().apply { moveTo(p[0].x, p[0].y) }
    if (p.size == 2) return path.apply { lineTo(p[1].x, p[1].y) }
    val n = p.size
    val d = FloatArray(n - 1) { val dx = p[it + 1].x - p[it].x; if (dx > 0) (p[it + 1].y - p[it].y) / dx else 0f }
    val m = FloatArray(n) { if (it == 0) d[0] else if (it == n - 1) d[n - 2] else if (d[it - 1] * d[it] <= 0) 0f else (d[it - 1] + d[it]) / 2 }
    for (i in d.indices) if (d[i] == 0f) { m[i] = 0f; m[i + 1] = 0f }
    for (i in d.indices) if (d[i] != 0f) {
        val a = m[i] / d[i]; val b = m[i + 1] / d[i]; val s = a * a + b * b
        if (s > 9) { val t = 3 / sqrt(s); m[i] = t * a * d[i]; m[i + 1] = t * b * d[i] }
    }
    for (i in d.indices) {
        val dx = (p[i + 1].x - p[i].x) / 3
        path.cubicTo(p[i].x + dx, p[i].y + m[i] * dx, p[i + 1].x - dx, p[i + 1].y - m[i + 1] * dx, p[i + 1].x, p[i + 1].y)
    }
    return path
}

@Composable
fun WeekCard(days: List<WeekDay>) = ChartCard(tr("Strain & recovery"), {
    Box(Modifier.size(20.dp), Alignment.Center) { Box(Modifier.size(17.dp).border(1.3.dp, Palette.text2.now, CircleShape), Alignment.Center) { Glyph(Icon.INFO, 14.dp, weight = 1.5.dp) } }
}) {
    if (days.all { it.strain == null && it.recovery == null }) return@ChartCard PendingNote(tr("Your week of strain and recovery fills in as you wear the band."))
    val about = tr("Strain and recovery for the last 7 days")
    LeftToRight {
        BoxWithConstraints(Modifier.fillMaxWidth().height(210.dp).clearAndSetSemantics { contentDescription = about }) {
            val left = 15.dp
            val h = 182.dp
            val step = (maxWidth - 30.dp - left) / 7
            fun x(i: Int) = left + step * (i + 0.5f)
            // 21 strain sits at 100%.
            fun y(percent: Double) = h * (1 - percent / 100).toFloat()
            val strain = days.mapIndexedNotNull { i, d -> d.strain?.let { i to it / 21 * 100 } }
            val recovery = days.mapIndexedNotNull { i, d -> d.recovery?.let { i to it.toDouble() } }
            val rule = Palette.separator.now
            val shade = Palette.text.now.copy(alpha = 0.07f)
            val blue = Palette.activity.now
            val grey = Palette.text3.now
            val tints = recovery.map { Palette.recovery(it.second.toInt()).now }
            val rows = listOf(0.0, 33.3, 66.6, 100.0)
            Canvas(Modifier.fillMaxSize()) {
                for (r in rows) drawLine(rule, Offset(left.toPx(), y(r).toPx()), Offset((left + step * 7).toPx(), y(r).toPx()), 0.5.dp.toPx())
                days.indexOfFirst { it.today }.takeIf { it >= 0 }?.let { drawRect(shade, Offset((x(it) - step * 0.35f).toPx(), 0f), androidx.compose.ui.geometry.Size((step * 0.7f).toPx(), h.toPx())) }
                fun line(points: List<Pair<Int, Double>>, color: androidx.compose.ui.graphics.Color) {
                    val dots = points.map { Offset(x(it.first).toPx(), y(it.second).toPx()) }
                    dots.zipWithNext { a, b -> drawLine(color, a, b, 2.dp.toPx(), StrokeCap.Round) }
                }
                line(strain, blue)
                for ((i, v) in strain) drawCircle(blue, 4.dp.toPx(), Offset(x(i).toPx(), y(v).toPx()))
                line(recovery, grey)
                recovery.forEachIndexed { k, (i, v) -> drawCircle(tints[k], 4.dp.toPx(), Offset(x(i).toPx(), y(v).toPx())) }
            }
            for ((i, v) in strain) At(x(i), y(v) - 14.7.dp) { W(one(v / 100 * 21), 11.0, FontWeight.Bold, Palette.activity, lines = 1) }
            for ((i, v) in recovery) At(x(i), y(v) + 14.7.dp) { W("${v.toInt()}%", 11.0, FontWeight.Bold, lines = 1) }
            for (r in rows) {
                At(left - 4.3.dp, y(r), 1f) { W("${(r / 100 * 21).roundedInt()}", 10.0, FontWeight.Bold, Palette.activity, lines = 1) }
                val p = r.roundedInt()
                At(left + step * 7 + 4.dp, y(r), 0f) { W("$p%", 10.0, FontWeight.Bold, Palette.recovery(p), lines = 1) }
            }
            days.forEachIndexed { i, d ->
                val weight = if (d.today) FontWeight.Bold else FontWeight.Normal
                val tone = if (d.today) Palette.text else Palette.text3
                At(x(i), h + 10.dp) { W(d.name, 10.0, weight, tone, lines = 1) }
                At(x(i), h + 22.dp) { W(d.number, 10.0, weight, tone, lines = 1) }
            }
        }
    }
}
