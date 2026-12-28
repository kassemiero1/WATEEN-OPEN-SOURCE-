package com.wateen.app.age

import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.shared.age.WateenAgeResult
import kotlin.math.*

// AgeOrb.swift: black glass with a glowing rim and dust inside it.
// Purple while locked, grey before the reveal, green younger, blue on track, gold older.

/** Top and bottom of the rim line, of the glow inside it, and of the dust. */
class OrbLook(val rim: Pair<Color, Color>, val glow: Pair<Color, Color>, val dust: Pair<Color, Color>) {
    private constructor(vararg c: Long) : this(hex(c[0]) to hex(c[1]), hex(c[2]) to hex(c[3]), hex(c[4]) to hex(c[5]))
    fun toward(o: OrbLook, k: Float): OrbLook {
        fun m(a: Pair<Color, Color>, b: Pair<Color, Color>) = mix(a.first, b.first, k) to mix(a.second, b.second, k)
        return OrbLook(m(rim, o.rim), m(glow, o.glow), m(dust, o.dust))
    }
    companion object {
        val older = OrbLook(0xB8701F, 0xE0AE34, 0x74420F, 0x8E6F1D, 0xEDBB62, 0xFFE07A)
        val younger = OrbLook(0x1FA86C, 0x35E69A, 0x0C5638, 0x178055, 0x4FE3A0, 0x8CFFC9)
        val onTrack = OrbLook(0x4A8FCB, 0x3FD0BC, 0x224E78, 0x1F7A6E, 0x86C6FF, 0x7DF0DC)
        val locked = OrbLook(0xB53BE0, 0xD85BFF, 0x4C1766, 0x6A2488, 0xD98CFF, 0xF0B4FF)
        val hidden = OrbLook(0x74787E, 0xA9ADB3, 0x3A3D42, 0x484C51, 0xC4C8CD, 0xE8EAEC)
        /** Under a quarter of a year either way reads as the same age, as the words do. */
        fun of(gap: Double) = if (gap <= -0.25) younger else if (gap < 0.25) onTrack else older
        /** Plain steps between the colours' own numbers, as on the iPhone. */
        private fun mix(a: Color, b: Color, k: Float) = Color(a.red + (b.red - a.red) * k, a.green + (b.green - a.green) * k, a.blue + (b.blue - a.blue) * k)
        internal fun between(p: Pair<Color, Color>, k: Float) = mix(p.first, p.second, k)
    }
}

private fun rnd(i: Int): Double { val x = sin(i * 12.9898 + 4.1) * 43758.5453; return x - floor(x) }
private fun ease(x: Double): Double { val u = x.coerceIn(0.0, 1.0); return u * u * (3 - 2 * u) }

/** The dust and the moving edge. The orb is a circle of radius 1 round (0, 0). */
class OrbField(private val n: Int) {
    private val px = DoubleArray(n); private val py = DoubleArray(n); private val vx = DoubleArray(n); private val vy = DoubleArray(n)
    /** Where each speck rests, how far it floats in, how lit it is. */
    private val home = DoubleArray(n); private val pull = DoubleArray(n); private val lit = DoubleArray(n)
    private var wobble = 0.0
    private var touching = false
    private var fx = 0.0; private var fy = 0.0; private var fvx = 0.0; private var fvy = 0.0
    private var last: Double? = null
    private var time = 0.0
    private var look: OrbLook? = null

    init {
        for (i in 0 until n) {
            val g = rnd(i) * 6.28319
            home[i] = if (rnd(i + 900) < 0.2) 0.45 + 0.4 * rnd(i + 300) else 0.97 - 0.27 * rnd(i + 300) * rnd(i + 500)
            pull[i] = if (rnd(i + 700) < 0.35) 0.25 + 0.6 * rnd(i + 800) else 0.0
            val r = 0.15 + 0.5 * rnd(i + 100)
            px[i] = sin(g) * r; py[i] = -cos(g) * r
        }
    }

    private fun edge(g: Double, t: Double) =
        1 + wobble * (0.40 * sin(3 * g + 0.35 * t) + 0.34 * sin(5 * g - 0.28 * t + 1.3) + 0.34 * sin(8 * g + 0.2 * t + 2.1) + 0.18 * sin(2 * g - 0.15 * t))

    private fun step(dt: Double, t: Double) {
        val inward = maxOf(0.0, sin(t * 0.62)).pow(3)
        val damp = 1 - minOf(0.9, 2.6 * dt)
        for (i in 0 until n) {
            val x = px[i]; val y = py[i]
            val r = maxOf(0.001, sqrt(x * x + y * y))
            val ux = x / r; val uy = y / r
            val seed = rnd(i + 40)
            var ax = 0.25 * sin(t * 0.9 + seed * 40 + y * 5)
            var ay = 0.25 * cos(t * 0.8 + seed * 70 + x * 5)
            var held = 0.0
            if (touching) {
                val dx = x - fx; val dy = y - fy
                val l = maxOf(0.02, sqrt(dx * dx + dy * dy))
                held = ease(1.15 - l / 1.1)
                val out = (0.17 + 0.36 * rnd(i + 60) - l) * 20 * held
                ax += dx / l * out - dy / l * 4.5 * held + fvx * 2.2 * held
                ay += dy / l * out + dx / l * 4.5 * held + fvy * 2.2 * held
            }
            lit[i] += (held - lit[i]) * minOf(1.0, dt * if (touching) 3.0 else 0.8)
            val rest = home[i] * (1 - inward * pull[i])
            val hold = (rest - r) * 5 * (1 - 0.88 * held)
            // Each speck keeps to its own part of the rim, so they spread out evenly again.
            val own = sin(rnd(i) * 6.28319 + t * 0.03 - atan2(x, -y)) * 1.7 * (1 - held)
            val turn = 0.12 * sin(t * 0.21 + seed * 6.28) + 0.05 + own
            ax += ux * hold - uy * turn
            ay += uy * hold + ux * turn
            vx[i] = (vx[i] + ax * dt) * damp
            vy[i] = (vy[i] + ay * dt) * damp
            px[i] = x + vx[i] * dt
            py[i] = y + vy[i] * dt
            val now = sqrt(px[i] * px[i] + py[i] * py[i])
            val most = 0.975 * edge(atan2(px[i], -py[i]), t)
            if (now > most) { px[i] = px[i] / now * most; py[i] = py[i] / now * most; vx[i] *= 0.6; vy[i] *= 0.6 }
        }
        fvx *= damp; fvy *= damp
    }

    /** A finger at (x, y) of the unit circle. */
    fun touch(x: Double, y: Double) {
        if (touching) { fvx = ((x - fx) * 40).coerceIn(-6.0, 6.0); fvy = ((y - fy) * 40).coerceIn(-6.0, 6.0) }
        fx = x; fy = y; touching = true
    }
    fun release() { touching = false }

    /** Moves on to [now], in seconds. [still] shows it settled, without motion. */
    fun move(now: Double, target: OrbLook, most: Double, still: Boolean) {
        if (still) {
            if (time == 0.0) { wobble = most; for (k in 0 until 240) step(1.0 / 60, k / 60.0 + 5.4); time = 9.4 }
            wobble = most; look = target
            return
        }
        var dt = (now - (last ?: now)).coerceIn(0.0, 0.05)
        last = now; time += dt
        // A true circle at first, then the edge comes alive.
        wobble += (most * ease((time - 0.6) / 2.4) - wobble) * minOf(1.0, dt * 2)
        look = look?.toward(target, minOf(1.0, dt * 2.2).toFloat()) ?: target
        while (dt > 0.0001) { val d = minOf(dt, 1.0 / 60); step(d, time); dt -= d }
    }

    fun DrawScope.paint() {
        val l = look ?: return
        val r = size.minDimension / 2 * 0.92f
        val mid = Offset(size.width / 2, size.height / 2)
        fun down(p: Pair<Color, Color>) = Brush.verticalGradient(listOf(p.first, p.second), mid.y - r, mid.y + r)
        val steps = if (r > 60.dp.toPx()) 144 else 72
        val shape = Path()
        for (i in 0 until steps) {
            val g = i / steps.toDouble() * 6.28319; val e = edge(g, time) * r
            val x = mid.x + (sin(g) * e).toFloat(); val y = mid.y - (cos(g) * e).toFloat()
            if (i == 0) shape.moveTo(x, y) else shape.lineTo(x, y)
        }
        shape.close()
        drawPath(shape, down(l.glow))
        // Black glass in the middle, clearing towards the rim.
        drawPath(shape, Brush.radialGradient(0.44f to Color.Black, 0.6f to Color.Black.copy(alpha = 0.86f), 0.82f to Color.Black.copy(alpha = 0.36f), 1f to Color.Black.copy(alpha = 0f), center = mid, radius = r))
        val scale = maxOf(0.42f, r / 170.dp.toPx())
        for (i in 0 until n) {
            val z = rnd(i + 600); val soft = i % 9 == 0
            val dot = (if (soft) 2.6 + 2.6 * z else 0.55 + 2.7 * z * z * z) * (1 + 1.1 * lit[i]) * scale
            val tone = OrbLook.between(l.dust, ((py[i] + 1) / 2).coerceIn(0.0, 1.0).toFloat())
            drawCircle(tone, dot.dp.toPx(), Offset(mid.x + (px[i] * r).toFloat(), mid.y + (py[i] * r).toFloat()), alpha = (if (soft) 0.3 + 0.25 * lit[i] else 0.65 + 0.35 * lit[i]).toFloat())
        }
        drawPath(shape, down(l.rim), style = Stroke(maxOf(1f, 1.8f * scale).dp.toPx(), join = StrokeJoin.Round))
    }
}

/** [pace] of aging, -1 to 3: how uneven the edge gets; 1 while it isn't known. [touchable]: the dust follows a finger. */
@Composable
fun AgeOrb(size: Dp, look: OrbLook, pace: Double = 1.0, touchable: Boolean = false, modifier: Modifier = Modifier, over: @Composable BoxScope.() -> Unit = {}) {
    val field = remember { OrbField(if (size > 150.dp) 190 else 80) }
    val still = LocalStill.current
    val uneven = 0.008 + 0.085 * ((pace + 1) / 4).coerceIn(0.0, 1.0).pow(1.6)
    var now by remember { mutableDoubleStateOf(0.0) }
    // The small ones move at half the rate.
    LaunchedEffect(still, size) { if (!still) while (true) withInfiniteAnimationFrameNanos { val t = it / 1e9; if (size > 150.dp || t - now > 1 / 31.0) now = t } }
    val feel = LocalHapticFeedback.current
    val shade = if (LocalDark.current) 0.75f else 0.22f
    val finger = if (!touchable) Modifier else Modifier.pointerInput(Unit) {
        val r = minOf(this.size.width, this.size.height) / 2 * 0.92
        fun at(p: Offset) = field.touch((p.x - this.size.width / 2) / r, (p.y - this.size.height / 2) / r)
        awaitEachGesture {
            // A quick swipe still scrolls the page; resting a finger holds the page while it moves the dust.
            val down = awaitFirstDown(requireUnconsumed = false); at(down.position)
            val left = withTimeoutOrNull(120) {
                while (true) { val c = awaitPointerEvent().changes.first(); if (!c.pressed || (c.position - down.position).getDistance() > viewConfiguration.touchSlop) break }
                true
            }
            if (left == null) {
                feel.performHapticFeedback(HapticFeedbackType.SegmentTick)
                while (true) { val c = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break; if (!c.pressed) break; c.consume(); at(c.position) }
            }
            field.release()
        }
    }
    Box(modifier.size(size), Alignment.Center) {
        Canvas(Modifier.fillMaxSize().then(finger).drawBehind {
            val c = Offset(this.size.width / 2, this.size.height * 0.52f); val far = this.size.width * 0.62f
            drawCircle(Brush.radialGradient(0.52f to Color.Black.copy(alpha = shade), 0.64f to Color.Black.copy(alpha = shade * 0.82f), 0.76f to Color.Black.copy(alpha = shade * 0.5f), 0.88f to Color.Black.copy(alpha = shade * 0.16f), 1f to Color.Transparent, center = c, radius = far), far, c)
        }) { field.move(now, look, uneven, still); with(field) { paint() } }
        over()
    }
}

/** "2.5 years younger". */
@Composable @ReadOnlyComposable
fun gapText(gap: Double): String = if (abs(gap) < 0.25) tr("Same as your age") else tr(if (gap < 0) "%@ years younger" else "%@ years older", decimal(abs(gap)))

private val dim = Tone(0xFFFFFF, 0xFFFFFF, 0.62f, 0.62f)
private val white = Tone(0xFFFFFF, 0xFFFFFF)
private val pale = Tone(0xA9E8E4, 0xA9E8E4)

/** The age, its name and the gap, as they sit in the orb. */
@Composable
fun AgeWords(r: WateenAgeResult, size: Double = 54.0, gap: Boolean = true) = Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy((size * 0.06).dp), Alignment.CenterHorizontally) {
    W(decimal(r.age), size, FontWeight.Bold, white, face = Face.NUMBER, lines = 1)
    Caps(tr("Wateen Age"), maxOf(9.0, size * 0.24), dim, lines = 1)
    if (gap) W(gapText(r.gap), maxOf(12.0, size * 0.28), FontWeight.Medium, pale, Modifier.padding(top = 3.dp), lines = 1)
}
