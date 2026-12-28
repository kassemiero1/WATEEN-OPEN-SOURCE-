package com.wateen.app.profile

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.shared.health.Badge
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.*

// AchievementCelebration.swift: a new achievement over Home, which stays behind, blurred.
// The medal spins in with rays, confetti and a tap you feel; several come one after another.

@Composable
fun Celebration(badges: List<Badge>, home: GraphicsLayer?, shown: (Badge) -> Unit, done: () -> Unit) {
    val light = !LocalDark.current; val still = LocalStill.current
    val share = LocalShareBadge.current; val feel = LocalHapticFeedback.current; val scope = rememberCoroutineScope()
    var index by remember { mutableIntStateOf(0) }
    var details by remember { mutableStateOf(false) }
    val b = badges[index]; val last = index == badges.lastIndex
    val cover = remember { Animatable(if (still) 1f else 0f) }
    val landed = remember { Animatable(if (still) 1f else 0f) }
    val shine = remember { Animatable(0f) }; val turn = remember { Animatable(0f) }; val fall = remember { Animatable(0f) }
    val calm = still || animationsOff()
    fun close() { scope.launch { cover.animateTo(0f, tween(220, easing = EaseIn)); done() } }
    androidx.activity.compose.BackHandler { if (details) details = false else close() }
    LaunchedEffect(index) {
        shown(b)
        if (still) return@LaunchedEffect
        landed.snapTo(0f); shine.snapTo(0f); fall.snapTo(0f)
        launch { cover.animateTo(1f, tween(300, easing = EaseOut)) }
        delay(180)
        feel.performHapticFeedback(HapticFeedbackType.Confirm)
        launch { landed.animateTo(1f, if (calm) tween(300) else spring(0.62f, 70f)) }
        if (calm) return@LaunchedEffect
        launch { fall.animateTo(4f, tween(4000, easing = LinearEasing)) }
        delay(650); shine.animateTo(1f, tween(900, easing = EaseInOut))
    }
    LaunchedEffect(Unit) { if (!calm) while (true) { turn.snapTo(0f); turn.animateTo(360f, tween(60_000, easing = LinearEasing)) } }

    val back = rememberGraphicsLayer()
    CompositionLocalProvider(LocalDark provides true) {
        val accent = BadgeLook.accent(b.category).now
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = cover.value }.clickable(null, null) {}.drawWithContent {
            drawRect(Color(0xFF101315))
            if (home != null && android.os.Build.VERSION.SDK_INT >= 31) { back.renderEffect = BlurEffect(30.dp.toPx(), 30.dp.toPx(), TileMode.Clamp); back.record { drawLayer(home) }; drawLayer(back) }
            drawRect(Color.Black.copy(alpha = if (light) 0.9f else 0.62f))
            drawRect(Brush.radialGradient(listOf(accent.copy(alpha = 0.5f), Color.Transparent), Offset(size.width / 2, size.height * 0.36f), 330.dp.toPx()), alpha = landed.value.coerceIn(0f, 1f))
            drawContent()
        }) {
            Column(Modifier.fillMaxSize().belowStatusBar().aboveNavigation().padding(horizontal = 24.dp).padding(bottom = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    Box(Modifier.size(44.dp).tap(tr("Close"), onClick = ::close).background(Color.White.copy(alpha = 0.14f), CircleShape), Alignment.Center) { Glyph(Icon.CLOSE, 17.dp, Palette.text, 2.2.dp) }
                    if (badges.size > 1) W(tr("%lld of %lld", index + 1, badges.size), 14.0, FontWeight.SemiBold, always(0xFFFFFF, 0.75f))
                }
                Spacer(Modifier.weight(1f))
                Medal(b, accent, landed, shine, turn)
                Column(Modifier.padding(top = 54.dp).graphicsLayer { alpha = landed.value.coerceIn(0f, 1f); if (!calm) translationY = (1 - landed.value) * 24.dp.toPx() }.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
                    Caps(tr("Achievement unlocked"), 13.0, BadgeLook.accent(b.category))
                    W(badgeTitle(b), 32.0, FontWeight.Bold, modifier = Modifier.semantics { heading() }, align = TextAlign.Center, lines = 2, shrinkTo = 0.7)
                    W(badgeDetail(b), 16.0, color = always(0xFFFFFF, 0.78f), align = TextAlign.Center)
                    Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                        Box(Modifier.height(30.dp).background(Color.White.copy(alpha = 0.16f), CircleShape).padding(horizontal = 12.dp), Alignment.Center) { W(tr(Metal.of(b).title), 13.0, FontWeight.SemiBold) }
                        if (b.kind == Badge.Kind.MILESTONES) W(tr("Next at %lld", b.next), 13.0, color = always(0xFFFFFF, 0.7f))
                    }
                }
                Spacer(Modifier.weight(1f))
                Column(Modifier.graphicsLayer { alpha = landed.value.coerceIn(0f, 1f) }, Arrangement.spacedBy(10.dp)) {
                    Row(Modifier.fillMaxWidth().height(56.dp).tap { share(b) }.background(Color.White, CircleShape), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                        Glyph(Icon.SHARE, 21.dp, always(0x000000), 2.dp); W(tr("Share achievement"), 17.0, FontWeight.SemiBold, always(0x000000))
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Quiet("See details") { details = true }
                        Quiet(if (last) "Done" else "Next") { if (last) close() else index++ }
                    }
                }
            }
            if (!calm) Confetti({ fall.value }, listOf(accent, hex(0xFFD35C), Color.White, BadgeLook.accent(Badge.Category.ACTIVITIES).now, hex(0xFF7A8C)))
        }
    }
    if (details) AchievementPage(b) { details = false }
}

@Composable
private fun animationsOff() = android.provider.Settings.Global.getFloat(androidx.compose.ui.platform.LocalContext.current.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f

@Composable
private fun RowScope.Quiet(label: String, tap: () -> Unit) = Box(Modifier.weight(1f).height(52.dp).tap(onClick = tap).background(Color.White.copy(alpha = 0.14f), CircleShape), Alignment.Center) { W(tr(label), 16.0, FontWeight.SemiBold) }

@Composable
private fun Medal(b: Badge, accent: Color, landed: Animatable<Float, *>, shine: Animatable<Float, *>, turn: Animatable<Float, *>) = Box(Modifier.fillMaxWidth().height(230.dp).drawBehind {
    val a = landed.value.coerceIn(0f, 1f)
    if (a > 0) rotate(turn.value) { drawPath(rays(center, 290.dp.toPx()), Brush.radialGradient(0.2f to accent.copy(alpha = 0.55f), 1f to Color.Transparent, center = center, radius = 290.dp.toPx()), a) }
}, Alignment.Center) {
    Box(Modifier.graphicsLayer {
        val v = landed.value; val s = 0.15f + 0.85f * v
        scaleX = s; scaleY = s; rotationY = -540f * (1 - v); cameraDistance = 12f
    }, Alignment.Center) {
        // A glint crosses the medal once it lands.
        Box(Modifier.requiredSize(330.dp).graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
            drawContent()
            if (shine.value > 0f && shine.value < 1f) rotate(24f) {
                val w = 70.dp.toPx(); val x = center.x - w / 2 + (-260 + 520 * shine.value).dp.toPx(); val h = 420.dp.toPx()
                drawRect(Brush.horizontalGradient(listOf(Color.Transparent, Color.White.copy(alpha = 0.75f), Color.Transparent), x, x + w), Offset(x, center.y - h / 2), Size(w, h), blendMode = BlendMode.SrcAtop)
            }
        }, Alignment.Center) { BadgePicture(b, 3f) }
        if (b.kind != Badge.Kind.STATE) W(grouped(b.reached.toDouble()), 78.0, FontWeight.Bold, always(0xFFFFFF), Modifier.offset(y = 101.dp).wrapContentSize(unbounded = true).graphicsLayer { val s = 0.4f + 0.6f * landed.value; scaleX = s; scaleY = s; alpha = landed.value.coerceIn(0f, 1f) },
            Face.NUMBER, lines = 1, shadow = Shadow(Color.Black.copy(alpha = 0.75f), Offset(0f, 5f), 18f))
    }
}

private class Piece(i: Int, r: kotlin.random.Random) {
    private val a = r.nextDouble(2 * PI); private val v = r.nextDouble(90.0, 420.0)
    val vx = cos(a) * v; val vy = sin(a) * v - 260; val spin = r.nextDouble(2.0, 9.0); val size = r.nextDouble(5.0, 11.0); val tilt = r.nextDouble(2 * PI); val color = i; val round = i % 5 == 0
}

/** Paper thrown from the medal, falling for four seconds. */
@Composable
private fun Confetti(time: () -> Float, colors: List<Color>) {
    val pieces = remember { kotlin.random.Random.Default.let { r -> List(90) { Piece(it, r) } } }
    Canvas(Modifier.fillMaxSize()) {
        val t = time().toDouble()
        if (t <= 0 || t >= 4) return@Canvas
        val drag = (1 - exp(-1.4 * t)) / 1.4; val dp = 1.dp.toPx(); val fade = ((4 - t) / 1.2).coerceIn(0.0, 1.0).toFloat()
        for (p in pieces) translate(size.width / 2 + (p.vx * drag * dp).toFloat(), size.height * 0.36f + ((p.vy * drag + 95 * t * t) * dp).toFloat()) {
            rotate(Math.toDegrees(p.tilt + p.spin * t * 0.6).toFloat(), Offset.Zero) { scale(1f, maxOf(0.15, abs(cos(p.spin * t + p.tilt))).toFloat(), Offset.Zero) {
                val s = (p.size * dp).toFloat(); val c = colors[p.color % colors.size]; val at = Offset(-s / 2, -s * 0.3f)
                if (p.round) drawOval(c, at, Size(s, s), fade) else drawRoundRect(c, at, Size(s, s * 0.6f), CornerRadius(1.2f * dp), alpha = fade)
            } }
        }
    }
}
