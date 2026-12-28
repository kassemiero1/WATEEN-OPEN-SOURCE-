package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.shared.time.Moment
import kotlin.math.abs

/** Puts text's centre at a point of a chart; [anchor] 0 starts there, 1 ends there. */
@Composable
fun At(x: Dp, y: Dp, anchor: Float = 0.5f, content: @Composable () -> Unit) = Box(Modifier.layout { m, _ ->
    val p = m.measure(androidx.compose.ui.unit.Constraints())
    layout(0, 0) { p.place((x.toPx() - p.width * anchor).toInt(), (y.toPx() - p.height / 2f).toInt()) }
}) { content() }

/** What a chart shows while a finger is on it. */
class Reading(val value: String?, val detail: String?)

/**
 * WHOOP's way through a chart: press, then slide. A dashed line, a dot and the reading follow the finger; letting go ends it.
 * A very short hold comes first, so a quick swipe still scrolls the page. [points] without a reading are skipped.
 */
@Composable
fun BoxWithConstraintsScope.Scrub(points: List<Pair<Dp, Dp>?>, bottom: Dp, top: Dp = 0.dp, color: (Int) -> Color? = { null }, picked: ((Int?) -> Unit)? = null, ticks: Boolean = true, reading: @Composable (Int) -> Reading) {
    var at by remember(points.size) { mutableStateOf<Int?>(null) }
    val feel = LocalHapticFeedback.current
    fun set(i: Int?) { if (i != at) { if (i != null && (ticks || at == null)) feel.performHapticFeedback(HapticFeedbackType.SegmentTick); at = i; picked?.invoke(i) } }
    Box(Modifier.matchParentSize().pointerInput(points) {
        fun near(px: Float): Int? = points.indices.filter { points[it] != null }.minByOrNull { abs(points[it]!!.first.toPx() - px) }
        awaitEachGesture {
            val down = awaitFirstDown()
            val moved = withTimeoutOrNull(70) {
                while (true) { val e = awaitPointerEvent(); val c = e.changes.first(); if (!c.pressed || (c.position - down.position).getDistance() > 10.dp.toPx()) break }
                true
            }
            if (moved == true) return@awaitEachGesture
            set(near(down.position.x))
            while (true) {
                val c = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                if (!c.pressed) break
                c.consume(); set(near(c.position.x))
            }
            set(null)
        }
    })
    val i = at ?: return
    val (x, y) = points.getOrNull(i) ?: return
    val ink = Palette.text.now
    val ground = cardBottom.now
    val dot = color(i)
    Canvas(Modifier.matchParentSize()) {
        drawLine(ink.copy(alpha = 0.75f), Offset(x.toPx(), top.toPx()), Offset(x.toPx(), bottom.toPx()), 1.2.dp.toPx(), pathEffect = dashes(3.dp.toPx(), 3.dp.toPx()))
        if (dot != null) { val c = Offset(x.toPx(), y.toPx()); drawCircle(ground, 6.5.dp.toPx(), c); drawCircle(dot, 4.5.dp.toPx(), c) }
    }
    val r = reading(i)
    if (r.value == null && r.detail == null) return
    val wide = maxWidth
    Box(Modifier.layout { m, _ ->
        val p = m.measure(androidx.compose.ui.unit.Constraints())
        val half = p.width / 2f
        val cx = x.toPx().coerceIn(half, maxOf(half, wide.toPx() - half))
        layout(0, 0) { p.place((cx - half).toInt(), (top - 44.dp).roundToPx()) }
    }) {
        val shape = RoundedCornerShape(8.dp)
        Column(Modifier.background(ground.copy(alpha = 0.92f), shape).border(1.dp, ink.copy(alpha = 0.12f), shape).padding(horizontal = 9.dp, vertical = 5.dp), Arrangement.spacedBy(1.dp), Alignment.CenterHorizontally) {
            r.value?.let { W(it, 17.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }
            r.detail?.let { W(it, 11.5, FontWeight.Medium, Palette.text2, lines = 1) }
        }
    }
}

val cardTop = Tone(0xFFFFFF, 0x2E3338)
val cardBottom = Tone(0xFFFFFF, 0x222529)

/** The next of 1, 2, 5 and 10 (and their tenfolds) at or over [v], for an axis. */
fun roundStep(v: Double): Double { val p = Math.pow(10.0, kotlin.math.floor(kotlin.math.log10(v))); return listOf(1.0, 2.0, 5.0, 10.0).first { it * p >= v * 0.999 } * p }

fun dashes(on: Float, off: Float) = PathEffect.dashPathEffect(floatArrayOf(on, off))

private val plotHeight = 200.dp

/** The frame of a week's chart: grid, days, today's column. [plot] draws; [labels] places text at column centres. */
@Composable
private fun WeekFrame(days: List<Moment>, about: String, read: List<String?>, plot: DrawScope.((Int) -> Float) -> Unit, labels: @Composable ((Int) -> Dp) -> Unit) = LeftToRight {
    val ink = Palette.text.now
    BoxWithConstraints(Modifier.fillMaxWidth().height(plotHeight + 50.dp)) {
        val col = maxWidth / 7
        fun x(i: Int) = col * (i + 0.5f)
        Box(Modifier.matchParentSize().clearAndSetSemantics { contentDescription = about }) {
            Canvas(Modifier.matchParentSize()) {
                drawRoundRect(ink.copy(alpha = 0.09f), Offset((x(6) - 15.dp).toPx(), 0f), Size(30.dp.toPx(), size.height), CornerRadius(6.dp.toPx()))
                for (i in 0..4) { val y = plotHeight.toPx() * i / 4; drawLine(ink.copy(alpha = 0.1f), Offset(0f, y), Offset(size.width, y), 1.dp.toPx()) }
                plot { i -> x(i).toPx() }
            }
            labels(::x)
            days.forEachIndexed { i, d ->
                val tone = if (i == 6) Palette.text else Palette.text2
                At(x(i), plotHeight + 17.dp) { W(weekday(d, isArabic, true), if (isArabic) 11.0 else 13.0, color = tone, lines = 1) }
                At(x(i), plotHeight + 36.dp) { W(dayNumber(d), 12.0, FontWeight.SemiBold, tone, lines = 1) }
            }
        }
        Scrub(days.indices.map { i -> if (read.getOrNull(i) == null) null else x(i) to 0.dp }, plotHeight) { Reading(read[it], dayTitle(days[it], isArabic)) }
    }
}

@Composable
private fun spoken(days: List<Moment>, read: List<String?>) = days.indices.mapNotNull { i -> read.getOrNull(i)?.let { weekday(days[i], isArabic, false) + " " + it } }.joinToString(", ")

/** One bar a day. No [max]: a quarter over the highest. */
@Composable
fun WeekBars(days: List<Moment>, max: Double?, values: List<Double?>, format: (Double) -> String, tint: @Composable (Int, Double) -> Color = { _, _ -> Palette.sleep.now }) {
    val top = max ?: maxOf(60.0, (values.filterNotNull().maxOrNull() ?: 60.0) * 1.25)
    fun h(v: Double) = plotHeight * (minOf(v, top) / top).toFloat()
    val read = values.map { it?.let(format) }
    val tints = values.mapIndexed { i, v -> v?.let { tint(i, it) } }
    WeekFrame(days, spoken(days, read), read, { x ->
        values.forEachIndexed { i, v -> if (v != null) { val t = maxOf(1f, h(v).toPx()); drawRoundRect(tints[i]!!, Offset(x(i) - 7.5.dp.toPx(), plotHeight.toPx() - t), Size(15.dp.toPx(), t), CornerRadius(2.dp.toPx())) } }
    }) { x -> values.forEachIndexed { i, v -> if (v != null) At(x(i), plotHeight - h(v) - 12.dp) { W(read[i]!!, 13.0, FontWeight.SemiBold, tint = tints[i], face = Face.NUMBER, lines = 1) } } }
}

/** Lines with rings on the days. [above]: labels over the points and a soft fill under the first line. */
@Composable
fun WeekLines(days: List<Moment>, series: List<Pair<List<Double?>, Color>>, above: Boolean = false, format: (Double) -> String) {
    val all = series.flatMap { it.first.filterNotNull() }
    val lo = (all.minOrNull() ?: 0.0) * 0.85
    val hi = (all.maxOrNull() ?: 1.0) * 1.08
    fun y(v: Double) = plotHeight * (1 - (v - lo) / maxOf(1.0, hi - lo)).toFloat()
    val read = days.indices.map { i -> series.mapNotNull { it.first.getOrNull(i)?.let(format) }.joinToString(" · ").ifEmpty { null } }
    val hole = cardBottom.now
    WeekFrame(days, spoken(days, read), read, { x ->
        series.forEachIndexed { s, (line, color) ->
            val dots = line.mapIndexedNotNull { i, v -> v?.let { Offset(x(i), y(it).toPx()) } }
            if (above && s == 0 && dots.size > 1) {
                val floor = plotHeight.toPx()
                val fill = Path().apply { moveTo(dots.first().x, floor); dots.forEach { lineTo(it.x, it.y) }; lineTo(dots.last().x, floor); close() }
                drawPath(fill, Brush.verticalGradient(listOf(color.copy(alpha = 0.16f), color.copy(alpha = 0.02f)), dots.minOf { it.y }, floor))
            }
            dots.zipWithNext { a, b -> drawLine(color.copy(alpha = 0.7f), a, b, 2.dp.toPx()) }
            for (d in dots) { drawCircle(hole, 5.5.dp.toPx(), d); drawCircle(color, 5.5.dp.toPx(), d, style = Stroke(2.5.dp.toPx())) }
        }
    }) { x -> series.forEachIndexed { s, (line, color) -> line.forEachIndexed { i, v -> if (v != null) At(x(i), y(v) + if (s == 0 && !above) 18.dp else (-18).dp) { W(format(v), 13.0, FontWeight.SemiBold, tint = color, face = Face.NUMBER, lines = 1) } } } }
}

/** Stacked bars, bottom first. [shares] stretches each to full height. */
@Composable
fun WeekStacks(days: List<Moment>, stacks: List<List<Pair<Double, Color>>?>, shares: Boolean = false, labelTone: Tone = Palette.text, label: (List<Pair<Double, Color>>) -> String) {
    val top = maxOf(60.0, (stacks.mapNotNull { s -> s?.sumOf { it.first } }.maxOrNull() ?: 60.0) * 1.2)
    fun h(s: List<Pair<Double, Color>>) = if (shares) plotHeight * 0.9f else plotHeight * (s.sumOf { it.first } / top).toFloat()
    val read = stacks.map { it?.let(label) }
    WeekFrame(days, spoken(days, read), read, { x ->
        stacks.forEachIndexed { i, s ->
            if (s == null) return@forEachIndexed
            val sum = maxOf(1.0, s.sumOf { it.first })
            var y = plotHeight.toPx()
            for ((v, c) in s) {
                val part = h(s).toPx() * (v / sum).toFloat()
                drawRect(c, Offset(x(i) - 7.5.dp.toPx(), y - part + 0.75.dp.toPx()), Size(15.dp.toPx(), maxOf(0f, part - 1.5.dp.toPx())))
                y -= part
            }
        }
    }) { x -> stacks.forEachIndexed { i, s -> if (s != null) At(x(i), plotHeight - h(s) - 12.dp) { W(read[i]!!, 13.0, FontWeight.Bold, labelTone, face = Face.NUMBER, lines = 1) } } }
}

/** Bars from bed to wake on a clock, with both times written. Minutes count from 6 PM. */
@Composable
fun WeekFloat(days: List<Moment>, nights: List<Pair<Moment, Moment>?>) {
    val cal = remember { com.wateen.shared.time.Cal() }
    fun min(m: Moment) = ((cal.minuteOfDay(m) - 18 * 60 + 1440) % 1440).toDouble()
    val lo = (nights.filterNotNull().minOfOrNull { min(it.first) } ?: 240.0) - 60
    val hi = (nights.filterNotNull().maxOfOrNull { min(it.second) } ?: 780.0) + 60
    fun y(m: Moment) = plotHeight * ((min(m) - lo) / maxOf(1.0, hi - lo)).toFloat()
    val read = nights.map { it?.let { (a, b) -> shortTime(a) + " – " + shortTime(b) } }
    val c = Palette.sleep.now
    WeekFrame(days, spoken(days, read), read, { x ->
        nights.forEachIndexed { i, n -> if (n != null) { val t = y(n.first).toPx(); drawRoundRect(c, Offset(x(i) - 7.5.dp.toPx(), t), Size(15.dp.toPx(), maxOf(2.dp.toPx(), y(n.second).toPx() - t)), CornerRadius(2.dp.toPx())) } }
    }) { x ->
        nights.forEachIndexed { i, n -> if (n != null) {
            At(x(i), y(n.first) - 12.dp) { W(shortTime(n.first), 12.5, FontWeight.SemiBold, Palette.sleep, lines = 1) }
            At(x(i), y(n.second) + 12.dp) { W(shortTime(n.second), 12.5, FontWeight.SemiBold, Palette.sleep, lines = 1) }
        } }
    }
}
