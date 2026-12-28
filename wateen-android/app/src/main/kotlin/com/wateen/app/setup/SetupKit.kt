package com.wateen.app.setup

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.EaseInOut
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wateen.app.design.*
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// SetupKit.swift: setup in Home's look.

/** Home's grey button and field fill. */
internal val well = Tone(0xE4E7E9, 0x3E4143)
/** The chosen half of the language switch. */
internal val chosen = Tone(0xD5D9DC, 0x5A6065)
/** SwiftUI's spring(response: 0.5, dampingFraction: 0.88). */
internal fun <T> pageSpring() = spring<T>(0.88f, 158f)

@Composable
internal fun SetupWordmark() = LeftToRight {
    val name = tr("Wateen")
    Row(Modifier.clearAndSetSemantics { contentDescription = name }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        WateenMark(14.dp)
        WateenName(14.0)
    }
}

/** Back, the wordmark, and the ring with the step's number. */
@Composable
internal fun SetupTop(step: Int, steps: Int, back: () -> Unit) = Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
    Box(Modifier.size(34.dp).tap(tr("Back"), onClick = back).background(well.now, CircleShape), Alignment.Center) { Glyph(Icon.BACK, 13.5.dp, Palette.text, 1.8.dp) }
    SetupWordmark()
    val said = tr("Step %lld of %lld", step, steps)
    val part by animateFloatAsState(step.toFloat() / steps, if (LocalStill.current) tween(0) else pageSpring(), label = "step")
    val track = Palette.track.now
    val ink = Palette.text.now
    LeftToRight {
        Box(Modifier.size(34.dp).clearAndSetSemantics { contentDescription = said }, Alignment.Center) {
            Canvas(Modifier.fillMaxSize().padding(1.5.dp)) {
                drawCircle(track, style = Stroke(3.dp.toPx()))
                drawArc(ink, -90f, 360 * part, false, style = Stroke(3.dp.toPx(), cap = StrokeCap.Round))
            }
            W("$step", 13.0, FontWeight.Bold, face = Face.NUMBER)
        }
    }
}

/** Title, one line on why, then the step's cards. */
@Composable
internal fun SetupPage(title: String, subtitle: String, content: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(top = 30.dp, bottom = 20.dp)) {
        W(tr(title), 27.0, FontWeight.SemiBold, modifier = Modifier.semantics { heading() })
        W(tr(subtitle), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 7.dp), lineSpacing = 3.0)
        Column(Modifier.fillMaxWidth().padding(top = 22.dp), Arrangement.spacedBy(12.dp), content = content)
    }

/** Ink for the way forward, grey for everything else. */
@Composable
internal fun SetupButton(title: String, modifier: Modifier = Modifier, filled: Boolean = true, enabled: Boolean = true, height: Dp = 52.dp, onClick: () -> Unit) =
    Box(modifier.alpha(if (enabled) 1f else 0.4f).heightIn(min = height).tap(enabled = enabled, onClick = onClick).background(if (filled) Palette.ink.now else well.now, RoundedCornerShape(12.dp)).padding(horizontal = 12.dp), Alignment.Center) {
        Caps(tr(title), 12.0, if (filled) Palette.onInk else Palette.text, lines = 1, align = TextAlign.Center, shrinkTo = 0.7)
    }

@Composable
internal fun SetupCard(horizontal: Dp = 16.dp, top: Dp = 17.dp, bottom: Dp = top, content: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.fillMaxWidth().card().padding(horizontal = horizontal).padding(top = top, bottom = bottom), content = content)

@Composable
internal fun SetupNote(text: String) = W(text, 12.5, color = Palette.text3, modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp), lineSpacing = 2.0)

@Composable
internal fun Rule() = Box(Modifier.fillMaxWidth().height(0.67.dp).background(Palette.separator.now))

/** An icon on its tinted square, a capital title and a line under it. A band's own name is shown as it is ([ownTitle]). */
@Composable
internal fun SetupRow(icon: Icon, title: String, detail: String, modifier: Modifier = Modifier, color: Tone? = null, ownTitle: Boolean = false) =
    Row(modifier, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Box(Modifier.size(36.dp).background(color?.now?.copy(alpha = 0.15f) ?: well.now, RoundedCornerShape(8.dp)), Alignment.Center) { Glyph(icon, 20.dp, color ?: Palette.text2, 1.7.dp) }
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Caps(if (ownTitle) title else tr(title), 12.0)
            W(detail, 13.0, color = Palette.text2)
        }
    }

/** Every choice in sight, the picked one in ink. Several rows when there are many. */
@Composable
internal fun <T> SetupChoices(options: List<T>, selected: T, perRow: Int = 4, title: @Composable (T) -> String, modifier: Modifier = Modifier, pick: (T) -> Unit) {
    val touch = LocalHapticFeedback.current
    Column(modifier.fillMaxWidth().background(well.now, RoundedCornerShape(10.dp)).padding(3.dp)) {
        for (row in options.chunked(perRow)) Row {
            for (o in row) {
                val on = o == selected
                Box(Modifier.weight(1f).heightIn(min = 36.dp).selectable(on, null, null, role = Role.RadioButton) { if (!on) { touch.performHapticFeedback(HapticFeedbackType.SegmentTick); pick(o) } }
                    .background(if (on) Palette.ink.now else Color.Transparent, RoundedCornerShape(8.dp)).padding(horizontal = 3.dp), Alignment.Center) {
                    W(title(o), 13.0, if (on) FontWeight.SemiBold else FontWeight.Medium, if (on) Palette.onInk else Palette.text2, lines = 2, align = TextAlign.Center, shrinkTo = 0.75)
                }
            }
        }
    }
}

/** A daily goal: its name, then minus, the value, plus. Holding repeats. */
@Composable
internal fun SetupGoal(icon: Icon, title: String, text: String, value: Double, range: ClosedFloatingPointRange<Double>, step: Double, change: (Double) -> Unit) {
    val name = tr(title)
    fun moved(by: Int) = (value + by * step).coerceIn(range)
    Row(Modifier.fillMaxWidth().card().padding(horizontal = 16.dp, vertical = 14.dp).clearAndSetSemantics {
        contentDescription = name; stateDescription = text
        progressBarRangeInfo = ProgressBarRangeInfo(value.toFloat(), range.start.toFloat()..range.endInclusive.toFloat())
        // TalkBack asks for a place on the range; go one step that way.
        setProgress { to -> val by = if (to > value) 1 else if (to < value) -1 else 0; val new = moved(by); if (new == value) false else { change(new); true } }
    }, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Box(Modifier.width(22.dp), Alignment.Center) { Glyph(icon, 19.dp, Palette.text2, 1.6.dp) }
        Caps(name, 12.0, modifier = Modifier.weight(1f), lines = 1, shrinkTo = 0.7)
        Key(Icon.MINUS, value > range.start) { change(moved(-1)) }
        Box(Modifier.width(84.dp), Alignment.Center) { W(text, 19.0, FontWeight.Bold, face = Face.NUMBER, lines = 1, shrinkTo = 0.7) }
        Key(Icon.PLUS, value < range.endInclusive) { change(moved(1)) }
    }
}

@Composable
private fun Key(icon: Icon, enabled: Boolean, act: () -> Unit) {
    val latest by rememberUpdatedState(act)
    val can by rememberUpdatedState(enabled)
    val touch = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    Box(Modifier.alpha(if (enabled) 1f else 0.4f).size(30.dp).pointerInput(Unit) {
        awaitEachGesture {
            awaitFirstDown()
            var held = false
            val repeat = scope.launch { delay(450); while (can) { held = true; latest(); touch.performHapticFeedback(HapticFeedbackType.SegmentTick); delay(100) } }
            val up = waitForUpOrCancellation()
            repeat.cancel()
            if (up != null && !held && can) { latest(); touch.performHapticFeedback(HapticFeedbackType.SegmentTick) }
        }
    }.background(well.now, RoundedCornerShape(8.dp)), Alignment.Center) { Glyph(icon, 14.5.dp, Palette.text, 1.6.dp) }
}

private val GAP = 9.dp

/**
 * A big number over a ruler that slides under a fixed needle. The value changes only when a finger moves the
 * ruler: showing the page never rewrites what was saved.
 */
@Composable
internal fun SetupRuler(title: String, unit: String?, range: IntRange, value: Int, change: (Int) -> Unit) {
    val name = tr(title)
    val said = "$value" + (unit?.let { " " + tr(it) } ?: "")
    SetupCard(0.dp, 17.dp, 12.dp) {
        Column(Modifier.clearAndSetSemantics {
            contentDescription = name; stateDescription = said
            progressBarRangeInfo = ProgressBarRangeInfo(value.toFloat(), range.first.toFloat()..range.last.toFloat())
            setProgress { to -> val new = (if (to > value) value + 1 else if (to < value) value - 1 else value).coerceIn(range); if (new == value) false else { change(new); true } }
        }) {
            Caps(name, 12.0, modifier = Modifier.padding(horizontal = 16.dp))
            LeftToRight {
                // The number stands 6 points up into the title's line.
                Box(Modifier.fillMaxWidth().height(38.dp).wrapContentHeight(Alignment.Bottom, unbounded = true).height(44.dp), Alignment.Center) {
                    NumberAndUnit(unit?.let { tr(it) }) { Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        W("$value", 44.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1)
                        if (unit != null) W(tr(unit), 20.0, FontWeight.Medium, Palette.text2, Modifier.alignByBaseline(), Face.NUMBER, lines = 1)
                    } }
                }
                Strip(range, value, Modifier.padding(top = 12.dp), change)
            }
        }
    }
}

@Composable
private fun Strip(range: IntRange, value: Int, modifier: Modifier, change: (Int) -> Unit) {
    val gap = with(LocalDensity.current) { GAP.toPx() }
    val at = remember { Animatable(value.coerceIn(range).toFloat()) }
    var moving by remember { mutableStateOf(false) }
    var last by remember { mutableStateOf(value) }
    val latest by rememberUpdatedState(change)
    val touch = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    // The value changed elsewhere (TalkBack): move there.
    LaunchedEffect(value) { if (!moving) { last = value; at.snapTo(value.coerceIn(range).toFloat()) } }
    fun tell() {
        val now = at.value.roundToInt().coerceIn(range)
        if (now != last) { last = now; touch.performHapticFeedback(HapticFeedbackType.SegmentTick); latest(now) }
    }
    val measure = rememberTextMeasurer(24)
    val color = Palette.text3.now
    val needle = Palette.activity.now
    val w = LocalWords.current
    val scale = LocalDensity.current.fontScale
    val style = TextStyle(color, (12 / scale).sp, FontWeight.Medium, fontFamily = if (w.arabic) FontFamily.Default else LocalFonts.current.number)
    Canvas(modifier.fillMaxWidth().height(44.dp).draggable(
        rememberDraggableState { d ->
            // Past either end it follows at a third, as on the iPhone.
            scope.launch {
                val over = at.value < range.first || at.value > range.last
                at.snapTo(at.value - d / gap * if (over) 0.33f else 1f); tell()
            }
        }, Orientation.Horizontal, startDragImmediately = moving,
        onDragStarted = { moving = true },
        onDragStopped = { v ->
            // How far the iPhone's fast deceleration carries it: a tenth of a second at this speed.
            val goal = (at.value - v / gap * 0.1f).roundToInt().coerceIn(range).toFloat()
            try { at.animateTo(goal, spring(1f, 180f), -v / gap) { tell() } } finally { moving = false }
        },
    ).graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
        drawContent()
        drawRect(Brush.horizontalGradient(0f to Color.Transparent, 0.22f to Color.Black, 0.78f to Color.Black, 1f to Color.Transparent), blendMode = BlendMode.DstIn)
        // The needle isn't faded, and stays put.
        drawRoundRect(needle, Offset(size.width / 2 - 1.5.dp.toPx(), 0f), Size(3.dp.toPx(), 24.dp.toPx()), CornerRadius(1.5.dp.toPx()))
    }) {
        val half = size.width / 2 / gap
        for (v in maxOf(range.first, floor(at.value - half).toInt() - 2)..minOf(range.last, ceil(at.value + half).toInt() + 2)) {
            val x = size.width / 2 + (v - at.value) * gap
            val big = v % 5 == 0
            drawRoundRect(color.copy(alpha = color.alpha * if (big) 1f else 0.6f), Offset(x - 0.75.dp.toPx(), 4.dp.toPx()), Size(1.5.dp.toPx(), (if (big) 18 else 11).dp.toPx()), CornerRadius(0.75.dp.toPx()))
            if (big) measure.measure(if (w.arabicDigits) arabicIndic("$v") else "$v", style).let { drawText(it, topLeft = Offset(x - it.size.width / 2f, 27.dp.toPx())) }
        }
    }
}

/** The three scores, as Home shows them. Nulls draw the empty rings of a first day. */
@Composable
internal fun SetupRings(sleep: Double?, recovery: Double?, strain: Double?, modifier: Modifier) =
    Row(modifier.fillMaxWidth().padding(horizontal = 18.dp).clearAndSetSemantics {}, Arrangement.SpaceBetween) {
        for ((title, value, color) in listOf(Triple("Sleep", sleep, Palette.sleep), Triple("Recovery", recovery, Palette.recoveryHigh), Triple("Strain", strain, Palette.activity)))
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(13.dp)) {
                Box(Modifier.padding(3.dp)) { Dial(value, color, 76.dp, 6.dp) { if (value == null) W("—", 27.0, FontWeight.Bold, Palette.text3, face = Face.NUMBER) } }
                Caps(tr(title), 11.4)
            }
    }

private val inkCurve = CubicBezierEasing(0.45f, 0f, 0.25f, 1f)

/** Welcome: the ring and its mark draw themselves, then the name is inked in the way it is written. */
@Composable
internal fun SetupLockup() = Column(horizontalAlignment = Alignment.CenterHorizontally) {
    val still = LocalStill.current
    val drawn = remember { Animatable(if (still) 1f else 0f) }
    val ink = remember { Animatable(if (still) 1f else 0f) }
    val tagline = remember { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(Unit) {
        launch { drawn.animateTo(1f, tween(1100, easing = EaseInOut)) }
        launch { ink.animateTo(1f, tween(1000, 700, inkCurve)) }
        launch { tagline.animateTo(1f, tween(500, 1400, EaseOut)) }
    }
    val c = Palette.text.now; val arabic = isArabic
    Canvas(Modifier.size(74.dp)) {
        val s = size.width
        val inset = s * 0.06f
        drawArc(c, -90f, 360 * drawn.value, false, Offset(inset, inset), Size(s - 2 * inset, s - 2 * inset), style = Stroke(s * 0.045f, cap = StrokeCap.Round))
        val box = s * 0.62f
        translate((s - box) / 2 + s * 0.01f, (s - box) / 2 + s * 0.03f) {
            val part = Path()
            PathMeasure().apply { setPath(wateenPath(box / 100, arabic), false) }.let { it.getSegment(0f, it.length * drawn.value, part, true) }
            drawPath(part, c, style = Stroke(s * 0.068f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
    val name = tr("Wateen")
    WateenName(if (arabic) 46.0 else 36.0, modifier = Modifier.padding(top = if (arabic) 8.dp else 20.dp, bottom = if (arabic) 0.dp else 12.dp).semantics { heading(); contentDescription = name }
        .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
            drawContent()
            // وتين is written from the right, WATEEN from the left.
            val x = size.width * if (arabic) 1 - 1.1f * ink.value else 1.1f * ink.value - 0.1f
            drawRect(Brush.horizontalGradient(if (arabic) listOf(Color.Transparent, Color.Black) else listOf(Color.Black, Color.Transparent), x, x + size.width * 0.1f), blendMode = BlendMode.DstIn)
        })
    W(tr("Understand your body. Own your day."), 16.0, FontWeight.Medium, Palette.text2, Modifier.padding(top = 6.dp).alpha(tagline.value), align = TextAlign.Center)
}

/** Two or more words in a pill, the chosen one filled: language and digits. */
@Composable
internal fun Pill(options: List<Triple<String, String?, Boolean>>, width: Dp, pick: (Int) -> Unit) =
    Row(Modifier.background(well.now, CircleShape).padding(3.dp), Arrangement.spacedBy(4.dp)) {
        options.forEachIndexed { i, (word, said, on) ->
            val fill by animateColorAsState(if (on) chosen.now else chosen.now.copy(alpha = 0f), if (LocalStill.current) tween(0) else spring(0.8f, 322f), label = "pill")
            Box(Modifier.widthIn(min = width).heightIn(min = 36.dp).semantics { if (said != null) contentDescription = said }.selectable(on, null, null, role = Role.RadioButton) { pick(i) }.background(fill, CircleShape), Alignment.Center) {
                W(word, 15.0, FontWeight.SemiBold, if (on) Palette.text else Palette.text2, asTyped = true)
            }
        }
    }
