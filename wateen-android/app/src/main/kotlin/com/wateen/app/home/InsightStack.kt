package com.wateen.app.home

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.layout.layout
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.wateen.app.design.*
import com.wateen.shared.health.InsightCard
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlinx.coroutines.launch

/**
 * The cards under the rings (InsightStack.swift): the top one slides away with the finger while the next, already
 * waiting under it, grows into its place; the check stays put and counts down; "You're all set." draws itself at the end.
 */
@Composable
fun InsightStack(s: HomeState, refreshing: Boolean, dismiss: (String) -> Unit, modifier: Modifier) {
    val cards = s.insights
    if (cards.isEmpty()) return
    val still = LocalStill.current
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current.density
    val touch = LocalHapticFeedback.current
    // Cards on their way out keep their own place until they're removed.
    var leaving by remember { mutableStateOf(emptySet<String>()) }
    val moves = remember { mutableMapOf<String, Animatable<Float, *>>() }
    // Every card is as tall as the tallest.
    val heights = remember { mutableStateMapOf<String, Int>() }
    val here = cards.filter { it.id !in leaving }
    val finished = here.isEmpty()

    fun fly(id: String, way: Int) {
        if (id in leaving) return
        val last = here.size == 1
        leaving = leaving + id
        scope.launch {
            if (!still) moves[id]?.animateTo(way * 520 * density, tween(380, easing = FastOutSlowInEasing))
            // "You're all set." stays a moment before the page closes up.
            if (last && !still) Animatable(0f).animateTo(1f, tween(1100))
            dismiss(id); moves.remove(id); leaving = leaving - id
        }
    }

    val left = if (here.size > 1) tr("%lld more insights after this one", here.size - 1) else ""
    val remove = tr("Dismiss")
    Box(modifier.fillMaxWidth().padding(bottom = 8.dp * (here.size - 1).coerceIn(0, 2))) {
        if (finished) AllSet(Modifier.matchParentSize())
        cards.forEachIndexed { order, card ->
            val at = here.indexOf(card)
            if (at > 2) return@forEachIndexed
            key(card.id) {
                val dx = remember { Animatable(0f).also { moves[card.id] = it } }
                val depth by animateFloatAsState(maxOf(0, at).toFloat(), if (still) snap() else tween(380, easing = FastOutSlowInEasing), label = "depth")
                Box(Modifier.zIndex(-order.toFloat()).graphicsLayer {
                    translationX = dx.value; translationY = depth * 8.dp.toPx()
                    scaleX = 1 - 0.06f * depth; scaleY = scaleX; transformOrigin = TransformOrigin(0.5f, 1f)
                }.draggable(rememberDraggableState { d -> scope.launch { dx.snapTo(dx.value + d) } }, Orientation.Horizontal, enabled = at == 0, onDragStopped = { v ->
                    val far = abs(dx.value) > 100 * density || abs(dx.value + v * 0.25f) > 260 * density
                    if (far) fly(card.id, if (dx.value > 0) 1 else -1) else dx.animateTo(0f, spring(0.8f, 400f))
                }).then(if (at == 0) Modifier.semantics { customActions = listOf(CustomAccessibilityAction(remove) { fly(card.id, -1); true }); if (left.isNotEmpty()) contentDescription = left } else Modifier.clearAndSetSemantics {})) {
                    Insight(card, s, minOf(1f, depth), cards.maxOf { heights[it.id] ?: 0 }) { if (heights[card.id] != it) heights[card.id] = it }
                }
            }
        }
        Column(Modifier.align(Alignment.TopEnd).zIndex(2f).padding(10.dp).size(if (finished) 46.dp else 36.dp, if (finished) 46.dp else 56.dp)
            .tap(tr("Mark as read"), !finished) { here.firstOrNull()?.let { touch.performHapticFeedback(HapticFeedbackType.Confirm); fly(it.id, -1) } }
            .background(if (finished) doneBrush else Brush.linearGradient(Palette.text.now.copy(alpha = 0.09f).let { listOf(it, it) }), RoundedCornerShape(8.dp)),
            Arrangement.spacedBy(6.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            if (refreshing && !finished) Box(Modifier.size(22.dp), Alignment.Center) {
                WateenMark(13.dp)
                val c = Palette.text.now
                Turning { Canvas(Modifier.size(22.dp)) { drawArc(c, -90f, 100f, false, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round)) } }
            } else Glyph(Icon.CHECK, 18.dp, if (finished) white else Palette.text, 2.2.dp)
            if (!finished) W("${here.size}", 13.0, FontWeight.SemiBold, lines = 1)
        }
    }
}

private val white = Tone(0xFFFFFF, 0xFFFFFF)
private val doneBrush = Brush.linearGradient(listOf(hex(0x8A5CFF), hex(0x5AB8F5)))
/** Solid: the card colour is see-through in dark mode and the card below would show. */
private val cardFill = Tone(0xFFFFFF, 0x2A2E31)
/** A card still waiting underneath, so its edge shows. */
private val underFill = Tone(0xEFF1F3, 0x222629)

@Composable
private fun Insight(card: InsightCard, s: HomeState, depth: Float, tallest: Int, measured: (Int) -> Unit) {
    val w = LocalWords.current
    fun words(key: String) = if (card.arg.isEmpty()) w.tr(key) else w.tr(key, card.arg)
    Row(Modifier.fillMaxWidth().background(lerp(cardFill.now, underFill.now, depth), RoundedCornerShape(14.dp)).layout { row, limits ->
        val p = row.measure(limits.copy(minHeight = 0))
        measured(p.height)
        val h = maxOf(p.height, tallest)
        layout(p.width, h) { p.place(0, (h - p.height) / 2) }
    }.padding(start = 16.dp, top = 16.dp, end = 54.dp, bottom = 16.dp).graphicsLayer { alpha = 1 - 0.6f * depth },
        Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
            W(words(card.title), 17.0, FontWeight.SemiBold)
            W(words(card.body), 15.0, color = Palette.body)
            linkOf(card.id)?.let { (page, title) ->
                val go = com.wateen.app.pages.LocalGo.current; val open = androidx.compose.ui.platform.LocalUriHandler.current; val learn = com.wateen.app.pages.Learn.of(androidx.compose.ui.platform.LocalContext.current)
                Row(Modifier.padding(top = 6.dp).heightIn(min = 24.dp).tap(enabled = depth == 0f) { if (page == "article") learn.today(com.wateen.shared.time.Moment.now())?.let { runCatching { open.openUri(it.address) } } else go(page) }, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                    Caps(tr(title), 12.0, Palette.brand); Glyph(Icon.ARROW, 14.dp, Palette.brand, 2.2.dp)
                }
            }
        }
        Box(Modifier.size(74.dp, 58.dp).clearAndSetSemantics {}, Alignment.Center) { Picture(card.id, s) }
    }
}

/** The page a card opens, and what its link says (InsightLook). */
private fun linkOf(id: String): Pair<String, String>? = when (id) {
    "first-green", "green-twice", "red", "bounce", "three-red", "trend-up", "hard-on-red" -> "recovery" to "See recovery"
    "first-night", "need-met", "debt-cleared", "debt-down", "short-night", "deep-up", "rem-up", "on-schedule", "efficient", "restless", "ramadan-sleep", "nap" -> "sleep" to "See sleep"
    "late-night", "plan-tonight" -> "alarm" to "Open Sleep planner"
    "first-big-day", "optimal-strain", "over-target", "quiet-days", "zones-hard", "zones-150", "strain-record", "strain-target", "first-workout" -> "strain" to "See strain"
    "10k", "walk" -> "trend/STEPS" to "See your trend"
    "hrv-high", "hrv-low" -> "trend/HRV" to "See your trend"
    "rhr-up", "rhr-down" -> "trend/RESTING_HR" to "See your trend"
    "resp-up" -> "trend/BREATHING" to "See your trend"
    "vitals-normal" -> "vitals" to "See your vitals"
    "calm-day", "stress-long" -> "stress" to "See stress"
    "age-update" -> "age" to "See your Wateen Age"
    "water-5", "protein" -> null
    "journal" -> "journal" to "Open Journal"
    "charge" -> "device" to "See your band"
    "streak", "streak-risk", "streak-near" -> "profile" to "See your progress"
    "one-week" -> "trends" to "See your trend"
    "article" -> "article" to "Read more"
    else -> "calibration" to "See your progress"
}

/** The small picture on a card, drawn from the person's own numbers where there are any. */
@Composable
private fun Picture(id: String, s: HomeState) = when (id) {
    "first-green", "green-twice", "red", "bounce", "three-red", "trend-up", "hard-on-red" ->
        Ring((s.recovery ?: 100) / 100f, (s.recovery ?: 100).let { if (it >= 67) Palette.recoveryHigh else if (it >= 34) Palette.recoveryMid else Palette.recoveryLow }, s.recovery?.let { "$it%" })
    "first-big-day", "optimal-strain", "over-target", "quiet-days", "zones-hard", "zones-150", "strain-record", "strain-target" ->
        Ring(((s.strain ?: 0.0) / 21).toFloat(), Palette.activity, s.strain?.let { "${(it * 10).roundedInt() / 10.0}" })
    "first-night", "need-met", "debt-cleared", "debt-down", "short-night", "deep-up", "rem-up", "on-schedule", "efficient", "restless", "ramadan-sleep" -> Bars(s.nightHours)
    "late-night", "plan-tonight" -> Badge(Icon.MOON_STARS, Palette.sleep)
    "nap" -> Badge(Icon.ARMCHAIR, Palette.sleep)
    "first-workout" -> Badge(Icon.RUN, Palette.activity)
    "10k", "walk" -> Badge(Icon.WALK, Palette.activity)
    "hrv-high", "hrv-low", "rhr-up", "rhr-down" -> Beat()
    "resp-up" -> Badge(Icon.LUNGS, Palette.water)
    "vitals-normal" -> Badge(Icon.SEAL, Palette.mint)
    "calm-day", "stress-long" -> StressBars()
    "charge" -> Badge(Icon.BATTERY_LOW, Palette.alert)
    "streak", "streak-risk", "streak-near" -> Badge(Icon.FLAME_LINE, Palette.streak)
    "age-update" -> { val a = com.wateen.app.age.LocalAge.current?.age; com.wateen.app.age.AgeOrb(58.dp, if (a == null || !com.wateen.app.settings.LocalChoices.current.ageRevealed) com.wateen.app.age.OrbLook.hidden else com.wateen.app.age.OrbLook.of(a.gap)) }
    "water-5" -> Badge(Icon.DROP_FILL, Palette.water)
    "protein" -> Badge(Icon.FORK, Palette.nutrition)
    "journal" -> Badge(Icon.CHECKLIST, Palette.mint)
    "article" -> com.wateen.app.pages.Learn.of(androidx.compose.ui.platform.LocalContext.current).today(com.wateen.shared.time.Moment.now())?.let { Box(Modifier.background(Color.Transparent, RoundedCornerShape(10.dp)).then(Modifier.graphicsLayer { clip = true; shape = RoundedCornerShape(10.dp) })) { com.wateen.app.pages.Art(it.art, 74.dp, 58.dp) } } ?: Unit
    "one-week" -> Badge(Icon.BARS, Palette.brand)
    else -> Badge(Icon.SPARKLES, Palette.ai)
}

@Composable
private fun Badge(icon: Icon, color: Tone) {
    val c = color.now
    Box(Modifier.size(58.dp).background(Brush.radialGradient(listOf(c.copy(alpha = 0.28f), c.copy(alpha = 0.06f))), CircleShape), Alignment.Center) { Glyph(icon, 26.dp, color, 1.9.dp) }
}

@Composable
private fun Ring(share: Float, color: Tone, text: String?) {
    val c = color.now; val track = Palette.track.now
    Box(Modifier.size(52.dp), Alignment.Center) {
        Canvas(Modifier.size(47.dp)) {
            drawCircle(track, style = Stroke(5.dp.toPx()))
            drawArc(c, -90f, 360 * share.coerceIn(0.01f, 1f), false, style = Stroke(5.dp.toPx(), cap = StrokeCap.Round))
        }
        if (text != null) W(text, 15.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
    }
}

/** The last seven nights, last night bright. */
@Composable
private fun Bars(hours: List<Double>) {
    val shown = hours.takeLast(7).ifEmpty { listOf(6.0, 7.0, 5.5, 7.5, 6.5, 7.0, 8.0) }
    val top = maxOf(8.0, shown.max())
    val c = Palette.sleep.now
    Canvas(Modifier.size(52.dp, 48.dp)) {
        val step = size.width / shown.size
        shown.forEachIndexed { i, h ->
            val x = (i + 0.5f) * step; val w = 6.dp.toPx(); val high = maxOf(w, (h / top).toFloat() * size.height)
            drawLine(c.copy(alpha = if (i == shown.lastIndex) 1f else 0.4f), Offset(x, size.height - w / 2), Offset(x, size.height - high + w / 2), w, StrokeCap.Round)
        }
    }
}

@Composable
private fun Beat() {
    val c = Palette.heartRate.now
    Canvas(Modifier.size(74.dp, 40.dp)) {
        val p = Path()
        listOf(0f to .55f, .25f to .55f, .33f to .4f, .42f to .65f, .52f to .02f, .62f to .98f, .7f to .55f, .8f to .42f, .88f to .55f, 1f to .55f)
            .forEachIndexed { i, (x, y) -> if (i == 0) p.moveTo(x * size.width, y * size.height) else p.lineTo(x * size.width, y * size.height) }
        drawPath(p, c, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

@Composable
private fun StressBars() {
    val colors = listOf(Palette.water.now, Palette.caution.now, Palette.heartRate.now)
    val kind = listOf(0, 0, 1, 1, 2, 1, 0, 1, 0); val tall = listOf(10, 16, 26, 34, 46, 30, 18, 24, 12)
    Canvas(Modifier.size(68.dp, 48.dp)) {
        for (i in tall.indices) {
            val x = (2 + i * 8).dp.toPx(); val h = (tall[i] - 4).dp.toPx() / 2; val y = size.height / 2
            drawLine(colors[kind[i]], Offset(x, y - h), Offset(x, y + h), 4.dp.toPx(), StrokeCap.Round)
        }
    }
}

/** "You're all set.": a circle and a check that draw themselves. */
@Composable
fun AllSet(modifier: Modifier) {
    val still = LocalStill.current
    val drawn = remember { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(Unit) { drawn.animateTo(1f, tween(800, easing = FastOutSlowInEasing)) }
    val c = Palette.text2.now
    Column(modifier, Arrangement.spacedBy(14.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Canvas(Modifier.size(46.dp)) {
            drawArc(c, -90f, 360 * minOf(1f, drawn.value * 1.1f), false, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round))
            val k = ((drawn.value - 0.6f) / 0.4f).coerceIn(0f, 1f)
            val a = Offset(size.width * .30f, size.height * .50f); val b = Offset(size.width * .44f, size.height * .64f); val e = Offset(size.width * .70f, size.height * .36f)
            fun part(from: Offset, to: Offset, x: Float) = from + (to - from) * x
            if (k > 0) drawLine(c, a, part(a, b, minOf(1f, k * 3)), 2.5.dp.toPx(), StrokeCap.Round)
            if (k > 1 / 3f) drawLine(c, b, part(b, e, (k - 1 / 3f) * 1.5f), 2.5.dp.toPx(), StrokeCap.Round)
        }
        W(tr("You're all set."), 18.0, FontWeight.Medium, Palette.text3)
    }
}
