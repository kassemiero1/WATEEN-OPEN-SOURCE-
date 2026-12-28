package com.wateen.app.labs

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import com.wateen.app.design.*
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

// The lab pages' drawings (LabArt.swift).

/** A ring of ticks with a colour for each share of them; the rest stay faint. */
@Composable
fun TickDial(modifier: Modifier, parts: List<Pair<Int, Tone>> = emptyList(), ticks: Int = 72) {
    val colors = parts.map { it.first to it.second.now }; val faint = Palette.text.now.copy(alpha = 0.1f); val total = parts.sumOf { it.first }
    Canvas(modifier) {
        val r = size.minDimension / 2; val long = r * 0.1f; val wide = r * 0.036f
        for (i in 0 until ticks) {
            // The share of the ring this tick falls in.
            var left = total * (i + 0.5) / ticks; var color: Color? = null
            for ((n, c) in colors) if (color == null) { if (left < n) color = c else left -= n }
            withTransform({ rotate(i * 360f / ticks, center) }) { drawRoundRect(color ?: faint, Offset(center.x - wide / 2, center.y - r), Size(wide, long), CornerRadius(wide * 0.3f)) }
        }
    }
}

/** x, y from the middle in tenths of the width, size, and whether it's pale. */
private val drops = listOf(floatArrayOf(-2f, -1.5f, 3.4f, 0f), floatArrayOf(-2.6f, -0.2f, 5.4f, 1f), floatArrayOf(-1.5f, -0.9f, 4f, 0f), floatArrayOf(-1.9f, 0.6f, 2.6f, 0f), floatArrayOf(0.4f, -2.4f, 2.4f, 1f),
    floatArrayOf(2.1f, -1.9f, 3f, 1f), floatArrayOf(1.9f, -1f, 3.4f, 0f), floatArrayOf(1.7f, 0.9f, 5.4f, 0f), floatArrayOf(0.9f, 1.9f, 4.6f, 1f), floatArrayOf(0.6f, 2.7f, 2.8f, 0f))

/** A test tube with drops around it, inside a tilted ring of results. */
@Composable
fun TubeRing(modifier: Modifier) = LeftToRight {
    val dark = LocalDark.current; val green = Tone(0x12B56C, 0x19EC8A).now; val teal = hex(0x6FA3AE); val amber = hex(0xF09A2A)
    val glass = if (dark) Color.White else hex(0x2B3036)
    Canvas(modifier) {
        val w = minOf(size.width / 0.9f, size.height)
        // The ring lies back: narrower across, and turned half a radian.
        fun on(a: Double, r: Float, dy: Float): Offset { val x = cos(a).toFloat() * r * 0.76f; val y = sin(a).toFloat() * r; return Offset(center.x + x * 0.878f - y * 0.479f, center.y + x * 0.479f + y * 0.878f + dy) }
        val n = 60
        for (dim in listOf(true, false)) { val dy = if (dim) w * 0.018f else 0f
            for (i in 0 until n) {
                val a = i / n.toDouble() * 2 * PI - PI / 2; val b = a + 2 * PI / n * 0.78
                val p = Path().apply { on(a, w * 0.5f, dy).let { moveTo(it.x, it.y) }; for (o in listOf(on(b, w * 0.5f, dy), on(b, w * 0.455f, dy), on(a, w * 0.455f, dy))) lineTo(o.x, o.y); close() }
                drawPath(p, if (dim) Color.Black.copy(alpha = 0.35f) else if (i >= n - 9) teal else if (i >= n - 13) amber else green)
            } }
        for ((x, y, s, pale) in drops) { val d = s * w / 112; drawOval(if (pale > 0) glass.copy(alpha = 0.75f) else green, Offset(center.x + x * w / 10 - d / 2, center.y + y * w / 10 - d * 0.4f), Size(d, d * 0.8f)) }
        withTransform({ translate(center.x, center.y); rotate(26f, Offset.Zero) }) {
            val tube = Rect(Offset(-w * 0.05f, -w * 0.2f), Size(w * 0.1f, w * 0.46f)); val round = CornerRadius(w * 0.05f)
            drawRoundRect(Brush.horizontalGradient(listOf(glass.copy(alpha = 0.38f), glass.copy(alpha = 0.14f)), tube.left, tube.right), tube.topLeft, tube.size, round)
            drawRoundRect(glass.copy(alpha = 0.22f), Offset(tube.left + w * 0.012f, -w * 0.05f), Size(w * 0.076f, w * 0.298f), CornerRadius(w * 0.038f))
            drawRoundRect(glass.copy(alpha = 0.55f), tube.topLeft, tube.size, round, style = Stroke(density))
            drawRoundRect(if (dark) hex(0x3E4348) else hex(0x5A6168), Offset(-w * 0.066f, -w * 0.27f), Size(w * 0.132f, w * 0.1f), CornerRadius(w * 0.025f))
        }
    }
}

/** A clipboard with two results ticked off. */
@Composable
fun ReportBoard(modifier: Modifier) = LeftToRight {
    val green = Tone(0x12B56C, 0x19EC8A).now
    Canvas(modifier) {
        val w = minOf(size.width, size.height * 0.82f)
        withTransform({ translate(center.x, center.y); rotate(9f, Offset.Zero) }) {
            val at = Offset(-w * 0.42f, -w * 0.5f); val s = Size(w * 0.84f, w * 1.06f); val round = CornerRadius(w * 0.06f)
            drawRoundRect(Color.Black.copy(alpha = 0.3f), at + Offset(w * 0.03f, w * 0.03f), s, round)
            drawRoundRect(Brush.verticalGradient(listOf(hex(0x6A7075), hex(0x4A4F54)), at.y, at.y + s.height), at, s, round)
            drawRoundRect(hex(0x3A3F44), at + Offset(w * 0.07f, w * 0.09f), Size(s.width - w * 0.14f, s.height - w * 0.18f), CornerRadius(w * 0.03f))
            drawRoundRect(hex(0x2B2F33), Offset(-w * 0.16f, -w * 0.57f), Size(w * 0.32f, w * 0.13f), CornerRadius(w * 0.04f))
            for (i in 0..3) {
                val y = -w * 0.27f + i * w * 0.17f; val ink = if (i < 2) green else hex(0x767C82)
                drawCircle(ink, w * 0.035f, Offset(-w * 0.235f, y), style = Stroke(w * 0.022f))
                drawRoundRect(ink, Offset(-w * 0.13f, y - w * 0.018f), Size(w * (if (i % 2 == 0) 0.36f else 0.28f), w * 0.036f), CornerRadius(w * 0.018f))
            }
        }
    }
}
