package com.wateen.app

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.wateen.app.design.LocalStill
import com.wateen.app.design.LocalFonts
import com.wateen.app.design.NAME_ASPECT
import com.wateen.app.design.isArabic
import com.wateen.app.design.wateenName
import com.wateen.app.design.wateenPath

private const val WRITTEN = 1.75f
private const val SHOWN = 2.1f
/** The first time there is nothing saved to open on: the word waits this long at most for the first numbers. */
private const val LONGEST = 8f

/**
 * Covers the app while it opens (LaunchCover.swift, from WHOOP's own): the ring runs round and closes while the و writes
 * itself, the ring fades, and the و slides aside to begin وتين; in English the W fades and WATEEN is written. Drawn from the clock, so a busy moment skips frames.
 */
@Composable
fun LaunchCover(ready: Boolean, done: () -> Unit) {
    val still = LocalStill.current; val has by rememberUpdatedState(ready)
    var at by remember { mutableFloatStateOf(if (still) 10f else 0f) }
    val shown = remember { Animatable(1f) }
    LaunchedEffect(Unit) {
        val start = withFrameNanos { it }; var now = 0f
        while (now < SHOWN || (!has && now < LONGEST)) { now = withFrameNanos { (it - start) / 1e9f }; if (!still && at < SHOWN) at = now }
        shown.animateTo(0f, tween(250, easing = LinearEasing)); done()
    }
    Box(Modifier.fillMaxSize().graphicsLayer { alpha = shown.value }.background(Color.Black).clickable(null, null) {}.clearAndSetSemantics { contentDescription = "Wateen" }) { LaunchMark { at } }
}

/** One moment of the opening, in the middle of the screen. */
@Composable
fun LaunchMark(at: () -> Float) {
    val measurer = rememberTextMeasurer(); val family = LocalFonts.current.logo; val arabic = isArabic
    Canvas(Modifier.fillMaxSize()) {
        val t = at(); val d = 90.dp.toPx(); val box = d * 0.62f; val mid = center
        fun part(from: Float, to: Float) = ((t - from) / (to - from)).coerceIn(0f, 1f).let { it * it * (3 - 2 * it) }
        val left = mid.x + d * 0.01f + (if (arabic) 41.dp.toPx() * part(1.15f, 1.45f) else 0f) - box / 2; val top = mid.y + d * 0.03f - box / 2
        fun mark(to: Float, opacity: Float) {
            val drawn = Path()
            PathMeasure().run { setPath(wateenPath(box / 100, arabic), false); getSegment(0f, length * to, drawn) }
            drawn.translate(Offset(left, top))
            drawPath(drawn, Color.White.copy(alpha = opacity), style = Stroke(d * 0.068f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
        fun ring(from: Float, to: Float, opacity: Float) = drawArc(Color.White.copy(alpha = opacity), from * 360 - 90, (to - from) * 360, false, mid - Offset(d * 0.44f, d * 0.44f), Size(d * 0.88f, d * 0.88f), style = Stroke(d * 0.045f, cap = StrokeCap.Round))

        // The start screen's faint ring (the same in both languages) gives way to the one being drawn.
        val faint = 0.16f * (1 - part(0f, 0.3f))
        if (faint > 0.001f) { ring(0f, 1f, faint) }
        // The head runs twice round while the tail runs once, so the ring closes at the top.
        val run = part(0.05f, 1.05f)
        if (run > 0) ring(run, run * 2, 1 - part(1.1f, 1.3f))
        val written = part(0.3f, 1f)
        val kept = if (arabic) 1f else 1 - part(1.2f, 1.45f)
        if (written > 0 && kept > 0) mark(written, kept)

        val letters = part(1.4f, WRITTEN)
        if (letters <= 0) return@Canvas
        if (!arabic) {
            val h = 28.dp.toPx(); val wide = h * NAME_ASPECT; val soft = 40.dp.toPx() * 100 / h; val edge = -soft + (616 + soft) * letters
            return@Canvas wateenName(Brush.horizontalGradient(listOf(Color.White, Color.Transparent), edge, edge + soft), Offset(mid.x - wide / 2, mid.y - h / 2), h)
        }
        // Not scaled with the phone's text size: it must fit the drawn و.
        val word = measurer.measure("تين", TextStyle(Color.White, 62.dp.toSp(), androidx.compose.ui.text.font.FontWeight.Bold, fontFamily = family))
        val w = word.size.width.toFloat(); val x = mid.x - 15.dp.toPx() - w / 2; val y = top + 32.dp.toPx() - word.firstBaseline
        val area = Rect(x - 4.dp.toPx(), y, x + w + 4.dp.toPx(), y + word.size.height)
        // Written from right to left.
        drawIntoCanvas { it.saveLayer(area, Paint()) }
        drawText(word, topLeft = Offset(x, y))
        val fade = 40.dp.toPx(); val edge = area.right - (area.width + fade) * letters
        drawRect(Brush.horizontalGradient(listOf(Color.Transparent, Color.White), edge, edge + fade), area.topLeft, area.size, blendMode = BlendMode.DstIn)
        drawIntoCanvas { it.restore() }
    }
}
