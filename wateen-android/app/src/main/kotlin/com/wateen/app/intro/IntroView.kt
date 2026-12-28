package com.wateen.app.intro

import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitHorizontalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.age.AgeOrb
import com.wateen.app.design.*
import com.wateen.app.pages.FullSheet
import com.wateen.app.settings.LocalChoices
import kotlinx.coroutines.launch
import kotlin.math.abs

private val white = always(0xFFFFFF)
private fun white(o: Float) = Tone(0xFFFFFF, 0xFFFFFF, o, o)
private fun rgb(c: Int, o: Float = 1f) = Color(0xFF000000 or c.toLong()).copy(alpha = o)

/** Off in pictures, so a page is drawn without its introduction over it. */
val LocalIntros = staticCompositionLocalOf { false }

/** Shows a feature's introduction the first time its screen opens. */
@Composable
fun FeatureIntro(set: IntroSet) {
    if (!LocalIntros.current) return
    val choices = LocalChoices.current
    var show by remember { mutableStateOf(!choices.on(set.seen)) }
    if (show) FullSheet { IntroView(set) { choices.turn(set.seen, true); show = false } }
}

/**
 * A feature's introduction, laid out like WHOOP's Healthspan one: one big moving picture, a few words, and a
 * round arrow whose ring fills page by page. Pages slide sideways and follow the finger. Always dark.
 */
@Composable
fun IntroView(set: IntroSet, start: Int = 0, close: () -> Unit) = CompositionLocalProvider(LocalDark provides true) {
    val cards = set.cards
    var index by rememberSaveable { mutableIntStateOf(start) }
    val last = index == cards.lastIndex
    // How far the pages stand from page 0, in pages, toward the next one.
    val place = remember { Animatable(index.toFloat()) }
    val scope = rememberCoroutineScope()
    val still = LocalStill.current
    val feel = LocalHapticFeedback.current
    val side = if (isArabic) -1f else 1f
    fun settle(speed: Float = 0f) { scope.launch { if (still) place.animateTo(index.toFloat(), tween(150)) else place.animateTo(index.toFloat(), spring(0.95f, 195f), speed) } }
    fun go(step: Int, speed: Float = 0f) { index = (index + step).coerceIn(0, cards.lastIndex); feel.performHapticFeedback(HapticFeedbackType.SegmentTick); settle(speed) }
    BackHandler { if (index == 0) close() else go(-1) }
    Column(Modifier.fillMaxSize().clickable(null, null) {}.drawBehind {
        drawRect(Brush.verticalGradient(listOf(rgb(0x20272C), rgb(0x12171A), rgb(0x0B0E10))))
        drawRect(Brush.radialGradient(listOf(rgb(set.colors.first, 0.16f), Color.Transparent), Offset(size.width / 2, size.height * 0.36f), 330.dp.toPx()))
    }.belowStatusBar().aboveNavigation()) {
        Row(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 4.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Box(Modifier.size(48.dp).tap(tr(if (index == 0) "Close" else "Back")) { if (index == 0) close() else go(-1) }, Alignment.Center) { Glyph(if (index == 0) Icon.CLOSE else Icon.BACK, 18.dp, white, 2.2.dp) }
            Box(Modifier.heightIn(min = 48.dp).widthIn(min = 48.dp).tap(onClick = close), Alignment.Center) { Caps(tr("Skip"), 13.0, white(0.75f)) }
        }
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().clipToBounds().pointerInput(cards.size) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                val speed = VelocityTracker()
                val from = place.value; var x = 0f; val wide = size.width.toFloat()
                fun follow() {
                    // Nothing further that way: it gives a little and springs back.
                    val on = from - x * side / wide
                    val to = if (on < 0) on * 0.25f else if (on > cards.lastIndex) cards.lastIndex + (on - cards.lastIndex) * 0.25f else on
                    scope.launch { place.snapTo(to) }
                }
                val first = awaitHorizontalTouchSlopOrCancellation(down.id) { c, over -> c.consume(); x += over } ?: return@awaitEachGesture
                follow()
                horizontalDrag(first.id) { c -> speed.addPosition(c.uptimeMillis, c.position); x += c.positionChange().x; c.consume(); follow() }
                val v = speed.calculateVelocity().x
                val flung = x + v * 0.2f
                val far = (abs(x) > wide * 0.3f || abs(flung) > wide * 0.55f) && x * flung > 0
                val step = if (x * side < 0) 1 else -1
                if (far && index + step in cards.indices) go(step, -v * side / wide) else settle()
            }
        }) {
            val wide = maxWidth
            for (i in cards.indices) if (abs(i - index) <= 1) key(i) {
                // A page a finger is pulling in moves as soon as it shows.
                val seen by remember { derivedStateOf { abs(i - place.value) < 0.999f } }
                // The pages either side are ready before they slide in.
                Box(Modifier.fillMaxSize().graphicsLayer { translationX = (i - place.value) * wide.toPx() * side }.then(if (i == index) Modifier else Modifier.clearAndSetSemantics {})) { IntroPage(cards[i], set.colors, i == index || seen) }
            }
        }
        val label = tr(if (last) set.last else if (index == 0) "Get started" else "Next")
        val ring by animateFloatAsState((index + 1f) / cards.size, if (still) tween(0) else spring(0.95f, 195f), label = "ring")
        val warm by animateFloatAsState(if (index == 0) 1f else 0f, label = "warm")
        val green by animateFloatAsState(if (last) 1f else 0f, label = "green")
        Row(Modifier.fillMaxWidth().tap(label) { if (last) close() else go(1) }.padding(start = 24.dp, end = 24.dp, top = 8.dp, bottom = 14.dp), Arrangement.spacedBy(16.dp, Alignment.End), Alignment.CenterVertically) {
            Caps(label, 14.0, white)
            Box(Modifier.size(62.dp).drawBehind {
                val r = size.minDimension / 2
                drawCircle(Color.White.copy(alpha = 0.16f), r, style = Stroke(3.dp.toPx()))
                rotate(-90f) { drawArc(Brush.sweepGradient(listOf(rgb(0xC23BE0), rgb(0xFF8FA0))), 0f, 360 * ring.coerceIn(0f, 1f), false, style = Stroke(3.dp.toPx(), cap = StrokeCap.Round)) }
                drawCircle(Brush.linearGradient(listOf(rgb(0xFF8FA0), rgb(0xC23BE0)), Offset.Zero, Offset(size.width, size.height)), r, alpha = warm)
                drawCircle(rgb(0x19EC8A), r, alpha = green)
            }, Alignment.Center) { Glyph(if (last) Icon.CHECK else Icon.ARROW, 21.dp, if (last) always(0x000000) else white, 2.4.dp) }
        }
    }
}

@Composable
private fun IntroPage(card: IntroCard, colors: Pair<Int, Int>, current: Boolean) = Column(Modifier.fillMaxSize()) {
    BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().clearAndSetSemantics {}, Alignment.Center) {
        val side = minOf(maxWidth - 24.dp, maxHeight, 400.dp)
        if (card.scene != null) LiveScene(card.scene, colors, current, Modifier.size(side))
        else Column(Modifier, Arrangement.spacedBy(26.dp), Alignment.CenterHorizontally) {
            AgeOrb(minOf(300.dp, side * 0.82f), card.orb!!, (card.under as? Under.Pace)?.pace ?: 1.1, touchable = true)
            when (val u = card.under) { Under.Nothing -> {}; is Under.Gap -> GapLine(u.place); is Under.Pace -> PaceLine(u.pace) }
        }
    }
    // One height for all pages, so the words don't jump as they slide.
    Column(Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, top = 12.dp).heightIn(min = 142.dp), Arrangement.spacedBy(10.dp)) {
        W(tr(card.title), if (card.body == null) 24.0 else 26.0, FontWeight.SemiBold, white, Modifier.semantics { heading() })
        if (card.body != null) W(tr(card.body), 16.0, color = white(0.7f), lineSpacing = 3.0)
    }
}

/** A card's picture on its own, for small places. */
@Composable
fun IntroArt(card: IntroCard, colors: Pair<Int, Int>, side: Dp) = if (card.scene != null) LiveScene(card.scene, colors, true, Modifier.size(side)) else AgeOrb(side * 0.9f, card.orb!!)

/** Every scene opens this far in: the first moments of most barely stir, which read as a picture standing still. */
private const val HEAD_START = 0.25

/** Plays one scene from the moment its page arrives. */
@Composable
private fun LiveScene(id: String, colors: Pair<Int, Int>, running: Boolean, modifier: Modifier) {
    val still = LocalStill.current
    val pen = remember { Pen() }
    var t by remember { mutableDoubleStateOf(if (still) 2.6 else HEAD_START) }
    LaunchedEffect(running, still) {
        if (still || !running) return@LaunchedEffect
        var last = withFrameNanos { it }
        while (true) withInfiniteAnimationFrameNanos { t += (it - last) / 1e9; last = it }
    }
    // The scenes read left to right in both languages, as the app's charts do.
    Canvas(modifier.clipToBounds()) { with(pen) { scene(id, t, if (still) 1.0 else minOf(1.0, t / 1.1), colors) } }
}

/** Green to orange: younger, on track, older. */
@Composable
private fun GapLine(place: Double) = LeftToRight { Column(Modifier.width(260.dp), Arrangement.spacedBy(10.dp)) {
    Canvas(Modifier.fillMaxWidth().height(18.dp)) {
        val h = 5.dp.toPx(); val c = Offset(size.width * place.toFloat(), center.y)
        drawRoundRect(Brush.horizontalGradient(listOf(rgb(0x19EC8A), rgb(0x4AA8FF), rgb(0xFFDE4A), rgb(0xFF9250))), Offset(0f, center.y - h / 2), Size(size.width, h), CornerRadius(h))
        drawCircle(Color.White, 9.dp.toPx(), c); drawCircle(Color.Black.copy(alpha = 0.35f), 9.dp.toPx(), c, style = Stroke(1.dp.toPx()))
    }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { W(tr("Younger"), 13.0, FontWeight.Medium, white(0.6f)); W(tr("Older"), 13.0, FontWeight.Medium, white(0.6f)) }
} }

/** The Pace of Aging ticks, with this page's pace lit. */
@Composable
private fun PaceLine(pace: Double) = LeftToRight { Column(Modifier.width(260.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
    Canvas(Modifier.fillMaxWidth().height(32.dp)) {
        val at = Math.round((pace + 1) * 10).toInt(); val w = 2.4.dp.toPx(); val m = 2.dp.toPx()
        for (i in 0..40) {
            val near = abs(i - at)
            val h = (when (near) { 0 -> 30; 1 -> 24; 2 -> 20; else -> 16 }).dp.toPx()
            drawRoundRect(Color.White.copy(alpha = if (near == 0) 1f else if (near < 3) 0.6f else 0.25f), Offset(m + (size.width - 2 * m) * i / 40 - w / 2, (size.height - h) / 2), Size(w, h), CornerRadius(w / 2))
        }
    }
    W(decimal(pace) + "x", 20.0, FontWeight.Bold, white, face = Face.NUMBER)
} }

/** The Stress page's cards that say how it works, until they're hidden. */
@Composable
fun HowItWorks(edges: @Composable (@Composable () -> Unit) -> Unit) {
    val choices = LocalChoices.current
    if (choices.howHidden) return
    Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(16.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Caps(tr("How it works"), 12.5, Palette.ai)
            Row(Modifier.heightIn(min = 44.dp).tap(tr("Hide")) { choices.howHidden = true }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Caps(tr("Hide"), 12.0); Glyph(Icon.CLOSE, 13.dp, Palette.text, 2.2.dp) }
        }
        edges { for (c in IntroSet.SM.cards.drop(1).dropLast(1)) HowCard(c) }
    }
}

@Composable
private fun HowCard(card: IntroCard) = Column(Modifier.size(240.dp, 300.dp).card(12.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(12.dp)).semantics(mergeDescendants = true) {}) {
    Box(Modifier.size(240.dp, 150.dp).background(Brush.verticalGradient(listOf(rgb(0x1F2A30), rgb(0x0F1518)))), Alignment.Center) { IntroArt(card, IntroSet.SM.colors, 144.dp) }
    Caps(tr(card.title), 12.5, modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 14.dp))
    if (card.body != null) W(tr(card.body), 14.0, color = Palette.body, modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 8.dp))
}
