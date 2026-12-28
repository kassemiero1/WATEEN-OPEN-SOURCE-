package com.wateen.app.pages

import android.app.Activity
import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.time.roundedInt
import kotlin.math.ceil
import kotlin.math.pow

// Guided breathing (BreathSession.swift, BreathLive.swift): calm, cyclic sighing, and wake-up with holds.

class BreathStep(val phase: Phase, val label: String, val seconds: Double, /** The circle at the step's end: 0.35 empty, 1 full. */ val size: Double, val rep: Int = 0, val round: Int = 0) {
    enum class Phase { IN, TOP_UP, OUT, HOLD }
    val warm get() = phase == Phase.IN || phase == Phase.TOP_UP
}

enum class BreathKind(val title: String, val about: String, val icon: Icon, val seconds: Double, val art: List<Color>, val hero: List<Color>, val steps: List<String>, val benefits: String) {
    CALM("Slow down", "Breathe in through the nose for 4 seconds, out slowly for 6. Slow breathing with longer exhales raises HRV and calms the nervous system.", Icon.WIND, 180.0, listOf(hex(0x9FB3C8), hex(0x3B4A5C)), listOf(hex(0x4E6A82), hex(0x2C3E4E)),
        listOf("Sit or lie comfortably and relax your shoulders.", "Breathe in through your nose as the circle grows, for 4 seconds.", "Breathe out slowly as it shrinks, for 6 seconds."),
        "Slow breathing with longer exhales lowers your heart rate and raises HRV, which helps your body switch from stress to rest."),
    SIGH("Sighing breath", "Two inhales through the nose (a full one, then a short top-up), then a long, slow exhale through the mouth. Studied as 'cyclic sighing' for daily stress.", Icon.LUNGS, 300.0, listOf(hex(0x8FA6B8), hex(0x2E4057)), listOf(hex(0x5D6F7E), hex(0x33424F)),
        listOf("Breathe in fully through your nose.", "Top up with a short second breath in.", "Let it all out slowly through your mouth."),
        "A few minutes of cyclic sighing a day has been shown to improve mood and lower breathing rate at rest more than meditation alone."),
    ENERGISE("Wake up", "Take 30 quick, full breaths, then breathe out and hold for 15 seconds. Repeat 3 times. Sit down: it can make you dizzy. Never do it in water, while driving or standing.", Icon.BOLT_HEART, 207.0, listOf(hex(0xE07A6C), hex(0x7A2E3A)), listOf(hex(0xB8323A), hex(0x5A1A22)),
        listOf("Take 30 quick, full breaths with the circle.", "Breathe out and hold for 15 seconds.", "Repeat for 3 rounds, then breathe normally."),
        "Fast breathing with holds raises your heart rate and adrenaline for a short time, which can make you feel more alert and focused.");

    /** The whole session, step by step. */
    val plan: List<BreathStep> get() {
        if (this == ENERGISE) return (1..3).flatMap { r ->
            (1..30).flatMap { n -> listOf(BreathStep(BreathStep.Phase.IN, "Breathe in", 0.9, 1.0, n, r), BreathStep(BreathStep.Phase.OUT, "Breathe out", 0.9, 0.45, n, r)) } + BreathStep(BreathStep.Phase.HOLD, "Breathe out and hold", 15.0, 0.35, round = r)
        }
        val cycle = if (this == CALM) listOf(BreathStep(BreathStep.Phase.IN, "Breathe in", 4.0, 1.0), BreathStep(BreathStep.Phase.OUT, "Breathe out", 6.0, 0.35))
        else listOf(BreathStep(BreathStep.Phase.IN, "Breathe in", 2.0, 0.8), BreathStep(BreathStep.Phase.TOP_UP, "In a little more", 1.0, 1.0), BreathStep(BreathStep.Phase.OUT, "Long breath out", 6.0, 0.35))
        val out = mutableListOf<BreathStep>(); var t = 0.0
        while (t < seconds) { out += cycle; t += cycle.sumOf { it.seconds } }
        return out
    }
}

class BreathResult(val before: Int?, val after: Int?, val seconds: Double)

private val white = always(0xFFFFFF)
private fun white(a: Float) = always(0xFFFFFF, a)
private val ground = Tone(0xF2F3F5, 0x101418)
private val startBlue = always(0x5AA9E6)
private val pale = always(0xD2D4D5)
private val warm = listOf(hex(0xFF4F6D), hex(0xFF8A3D))
private val cool = listOf(hex(0x6ED0E8), hex(0x3E9FD6))

private fun minutes(seconds: Double) = seconds.roundedInt().let { "%d:%02d".format(java.util.Locale.ROOT, it / 60, it % 60) }

@Composable
fun BreathPage(kind: BreathKind, bpm: Int?, start: BreathResult? = null) {
    var live by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf(start) }
    val choices = LocalChoices.current
    InnerPage("Session details", side = 24.dp, blurs = false, titleView = { Caps(tr("Session details"), 15.0, lines = 1) }, behind = {
        Box(Modifier.fillMaxSize().background(ground.now))
        Box(Modifier.fillMaxWidth().height(if (result == null) 520.dp else 640.dp).graphicsAlpha(0.9f).background(Brush.verticalGradient(kind.hero + ground.now)))
    }, bottom = {
        Box(Modifier.align(Alignment.BottomCenter).aboveNavigation().padding(horizontal = 40.dp).padding(bottom = 8.dp).fillMaxWidth().height(58.dp).tap { live = true }.background(ground.now, CircleShape).border(2.5.dp, startBlue.now, CircleShape), Alignment.Center) {
            Caps(tr(if (result != null) "Start again" else "Start exercise"), 15.0, startBlue)
        }
    }) {
        val title = tr(kind.title)
        W(if (isArabic) title else title.uppercase(), 30.0, FontWeight.Bold, white, Modifier.padding(top = 16.dp).semantics { heading() }, tracking = if (isArabic) 0.0 else 2.4)
        W(tr(kind.about), 15.0, color = white(0.78f), modifier = Modifier.padding(top = 22.dp))
        result?.let { LastSession(it) }
        // The header's own dark color in light mode, where the header has already faded to white behind the rows.
        val rowFill = if (LocalDark.current) Color.White.copy(alpha = 0.08f) else kind.hero[1].copy(alpha = 0.88f)
        Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(12.dp)) {
            val rows = when (kind) {
                BreathKind.CALM -> listOf(Triple("Breathing rate", tr("4s | 6s"), Icon.LUNGS), Triple("Duration", tr("%lld min", 3), Icon.STOPWATCH))
                BreathKind.SIGH -> listOf(Triple("Breathing rate", tr("2s+1s | 6s"), Icon.LUNGS), Triple("Duration", tr("%lld min", 5), Icon.STOPWATCH))
                BreathKind.ENERGISE -> listOf(Triple("Breathing reps", "30", Icon.LUNGS), Triple("Rounds", "3", Icon.SYNC))
            }
            for ((name, value, icon) in rows) Row(Modifier.fillMaxWidth().heightIn(min = 70.dp).background(rowFill, RoundedCornerShape(16.dp)).padding(horizontal = 22.dp, vertical = 8.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(52.dp)) { Glyph(icon, 25.dp, white(0.7f), 1.1.dp) }
                Caps(tr(name), 14.0, white, Modifier.weight(1f)); W(value, if ('\n' in value) 18.0 else 22.0, FontWeight.Bold, white, face = Face.NUMBER, lines = 2, align = TextAlign.End)
            }
        }
        W(tr("How to do it"), 21.0, FontWeight.Medium, modifier = Modifier.padding(top = 40.dp).semantics { heading() })
        kind.steps.forEachIndexed { i, s -> Row(Modifier.padding(top = 12.dp), Arrangement.spacedBy(12.dp)) { W("${i + 1}", 15.0, FontWeight.Bold, Palette.text2, Modifier.width(18.dp).alignByBaseline(), align = TextAlign.Center); W(tr(s), 15.0, color = Palette.body, modifier = Modifier.weight(1f).alignByBaseline()) } }
        W(tr("Benefits"), 21.0, FontWeight.Medium, modifier = Modifier.padding(top = 34.dp).semantics { heading() })
        W(tr(kind.benefits), 15.0, color = Palette.body, modifier = Modifier.padding(top = 12.dp))
        if (kind == BreathKind.ENERGISE) Row(Modifier.padding(top = 20.dp), Arrangement.spacedBy(8.dp)) { Glyph(Icon.WARNING, 17.dp, Palette.caution); W(tr("Sit or lie down. Never do it in water, while driving or standing."), 15.0) }
        Spacer(Modifier.height(70.dp))
    }
    if (live) FullSheet { BreathCover(kind, bpm) { r -> if (r != null) { result = r; choices.breathSessions++ }; live = false } }
}

@Composable
private fun LastSession(r: BreathResult) = Column(Modifier.padding(top = 26.dp), Arrangement.spacedBy(12.dp)) {
    Caps(tr("Last session"), 12.0, white(0.8f))
    fun beats(b: Int?): String = b?.toString() ?: "—"
    Row(Modifier.height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
        for ((v, name) in listOf(minutes(r.seconds) to "Duration", (r.before?.let { tr("%@ bpm", beats(it)) } ?: "—") to "Heart rate before", (r.after?.let { tr("%@ bpm", beats(it)) } ?: "—") to "Heart rate after"))
            Column(Modifier.weight(1f).fillMaxHeight().heightIn(min = 78.dp).background(Color.White.copy(alpha = 0.08f), RoundedCornerShape(14.dp)).padding(horizontal = 6.dp, vertical = 8.dp), Arrangement.spacedBy(6.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                W(v, 22.0, FontWeight.Bold, white, face = Face.NUMBER, lines = 1, shrinkTo = 0.7); Caps(tr(name), 9.5, white(0.7f), lines = 2, align = TextAlign.Center)
            }
    }
    if (r.before == null) W(tr("Wear your band to see your heart rate before and after."), 13.0, color = white(0.7f))
}

/** The whole screen, always dark. Wake up shows its safety page first. [end] gets nothing when it was thrown away. */
@Composable
fun BreathCover(kind: BreathKind, bpm: Int?, end: (BreathResult?) -> Unit) = CompositionLocalProvider(LocalDark provides true) {
    var on by remember { mutableStateOf(kind != BreathKind.ENERGISE) }
    Box(Modifier.fillMaxSize().background(Color.Black).clickable(null, null) {}) { if (on) BreathLive(kind, bpm, end = end) else { BackHandler { end(null) }; BreathSafety(kind, { on = true }) { end(null) } } }
}

private const val OUTER = 167.0
private const val MIDDLE = 134.0
private const val INNER = 63.0

/** [at] freezes it at a second, for pictures. */
@Composable
fun BreathLive(kind: BreathKind, bpm: Int?, at: Double? = null, card: Boolean = false, end: (BreathResult?) -> Unit) {
    val plan = remember { kind.plan }
    val starts = remember { plan.runningFold(0.0) { t, s -> t + s.seconds } }
    var t by remember { mutableDoubleStateOf(at ?: 0.0) }
    var asking by remember { mutableStateOf(card) }
    val before = remember { bpm }
    val beat by rememberUpdatedState(bpm)
    val feel = LocalHapticFeedback.current
    val view = LocalView.current
    fun finish(save: Boolean) { if (save) feel.performHapticFeedback(HapticFeedbackType.Confirm); end(if (save) BreathResult(before, beat, minOf(t, starts.last())) else null) }
    val i = (starts.indexOfLast { it <= t }).coerceIn(0, plan.lastIndex)
    val step = plan[i]
    if (at == null) {
        DisposableEffect(Unit) {
            val window = (view.context as? Activity)?.window
            view.keepScreenOn = true; window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            onDispose { view.keepScreenOn = false; window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
        }
        LaunchedEffect(Unit) {
            var last = withFrameNanos { it }
            while (t < starts.last()) withFrameNanos { now -> if (!asking) t += (now - last) / 1e9; last = now }
            finish(true)
        }
        LaunchedEffect(i) { feel.performHapticFeedback(HapticFeedbackType.SegmentTick) }
    }
    BackHandler { asking = !asking }
    val still = LocalStill.current && at == null
    val from = if (i > 0) plan[i - 1].size else 0.35
    val p = ((t - starts[i]) / step.seconds).coerceIn(0.0, 1.0)
    val eased = if (p < 0.5) 2 * p * p else 1 - (-2 * p + 2).pow(2) / 2
    val size = if (still) 0.6 else from + (step.size - from) * eased
    val left = maxOf(0, ceil(starts[i] + step.seconds - t).toInt())
    val heat by animateFloatAsState(if (step.warm) 1f else 0f, if (at != null) androidx.compose.animation.core.snap() else androidx.compose.animation.core.tween(350), label = "heat")
    BoxWithConstraints(Modifier.fillMaxSize().belowStatusBar().aboveNavigation()) {
        val u = minOf(maxWidth.value / 402, maxHeight.value / 778).toDouble()
        Box(Modifier.fillMaxWidth().height(60.dp)) {
            Column(Modifier.align(Alignment.Center), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
                Caps(tr(kind.title), 11.0, white)
                W(if (kind == BreathKind.ENERGISE) tr("Round %@", "${maxOf(1, step.round)}/3") else minutes(ceil(maxOf(0.0, starts.last() - t))), 13.0, FontWeight.SemiBold, white(0.6f), face = Face.NUMBER, tracking = if (isArabic) 0.0 else 1.1, lines = 1)
            }
            Box(Modifier.align(Alignment.CenterStart).padding(start = 8.dp).size(44.dp).tap(tr("End session")) { asking = true }, Alignment.Center) { Glyph(Icon.CLOSE, 16.dp, white, 2.2.dp) }
        }
        val box = (2 * OUTER * u + 60).dp
        Box(Modifier.offset(y = maxHeight * 0.409f - box / 2).fillMaxWidth(), Alignment.TopCenter) {
            Box(Modifier.size(box), Alignment.Center) {
                Canvas(Modifier.fillMaxSize()) {
                    fun px(v: Double) = (v * u).dp.toPx()
                    for (r in listOf(OUTER, MIDDLE, INNER)) drawCircle(Color.White.copy(alpha = 0.28f), px(r), style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, pathEffect = dashes(0.1.dp.toPx(), 7.dp.toPx())))
                    val r = px(INNER + (size - 0.35) / 0.65 * (OUTER - INNER))
                    val a = lerp(cool[0], warm[0], heat); val b = lerp(cool[1], warm[1], heat)
                    val glow = 26.dp.toPx()
                    drawCircle(Brush.radialGradient((r - glow * 0.3f) / (r + glow) to a.copy(alpha = 0f), r / (r + glow) to a.copy(alpha = 0.30f), 1f to a.copy(alpha = 0f), center = center, radius = r + glow), r + glow)
                    drawCircle(Color.Black, r)
                    drawCircle(Brush.radialGradient(listOf(Color.Black, b.copy(alpha = 0.18f), a.copy(alpha = 0.38f)), center, r), r)
                    drawCircle(Brush.verticalGradient(listOf(a, b), center.y - r, center.y + r), r, style = Stroke(3.dp.toPx()))
                }
                val number = if (step.phase == BreathStep.Phase.HOLD || still && kind != BreathKind.ENERGISE) left else if (kind == BreathKind.ENERGISE) 31 - step.rep else null
                if (number != null) W("$number", 36.0, FontWeight.Bold, white, face = Face.NUMBER, lines = 1)
            }
        }
        val said = tr(step.label)
        Column(Modifier.offset(y = maxHeight * 0.767f - 30.dp).padding(start = 26.5.dp).heightIn(min = 60.dp).clearAndSetSemantics { liveRegion = LiveRegionMode.Polite; if (step.seconds >= 2) contentDescription = said }, Arrangement.spacedBy(14.dp, Alignment.CenterVertically)) {
            if (kind == BreathKind.ENERGISE && step.phase != BreathStep.Phase.HOLD) { Told("Breathe in", warm[1], step.phase == BreathStep.Phase.IN); Told("Breathe out", cool[0], step.phase == BreathStep.Phase.OUT) }
            else Told(step.label, if (step.warm) warm[1] else cool[0], true)
        }
    }
    if (asking) FinishCard({ asking = false }, ::finish)
}

@Composable
private fun Told(text: String, color: Color, on: Boolean) = Row(Modifier.graphicsAlpha(if (on) 1f else 0.38f), Arrangement.spacedBy(9.5.dp), Alignment.CenterVertically) { Box(Modifier.size(11.dp).border(2.dp, color, CircleShape)); W(tr(text), 20.0, color = white) }

@Composable
private fun FinishCard(stay: () -> Unit, end: (Boolean) -> Unit) = Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.62f)).clickable(null, null, onClick = stay), Alignment.Center) {
    Column(Modifier.padding(horizontal = 28.dp).fillMaxWidth().background(hex(0x1B2025), RoundedCornerShape(20.dp)).clickable(null, null) {}.padding(start = 20.dp, end = 20.dp, top = 6.dp, bottom = 22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.align(Alignment.End).size(44.dp).tap(tr("Keep going"), onClick = stay), Alignment.Center) { Glyph(Icon.CLOSE, 14.dp, white, 2.2.dp) }
        Caps(tr("Finish session"), 15.0, white, Modifier.padding(bottom = 26.dp).semantics { heading() })
        Box(Modifier.fillMaxWidth().height(52.dp).tap { end(true) }.background(Color.White, CircleShape), Alignment.Center) { Caps(tr("End & save"), 14.0, always(0x000000)) }
        Box(Modifier.padding(top = 12.dp).fillMaxWidth().height(52.dp).tap { end(false) }.border(1.5.dp, Color.White.copy(alpha = 0.85f), CircleShape), Alignment.Center) { Caps(tr("Discard session"), 14.0, white) }
    }
}

@Composable
fun BreathSafety(kind: BreathKind, start: () -> Unit, close: () -> Unit) = Column(Modifier.fillMaxSize().belowStatusBar().aboveNavigation()) {
    Box(Modifier.fillMaxWidth().height(50.dp)) {
        Caps(tr(kind.title), 11.0, white, Modifier.align(Alignment.Center))
        Box(Modifier.align(Alignment.CenterStart).padding(start = 8.dp).size(44.dp).tap(tr("Close"), onClick = close), Alignment.Center) { Glyph(Icon.CLOSE, 16.dp, white, 2.2.dp) }
    }
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(start = 24.dp, end = 24.dp, bottom = 30.dp)) {
        Box(Modifier.fillMaxWidth().padding(top = 40.dp), Alignment.Center) { Glyph(Icon.MEDITATE, 130.dp, always(0x6ED0E8), 2.4.dp) }
        W(tr("Sit or lie down first"), 24.0, FontWeight.SemiBold, white, Modifier.padding(top = 36.dp).semantics { heading() })
        W(tr("Fast breathing can make you light-headed or give you pins and needles. Find a safe place to sit or lie down, and stop and breathe normally if you feel unwell."), 15.0, color = pale, modifier = Modifier.padding(top = 12.dp))
        Caps(tr("Disclaimer"), 13.0, white, Modifier.padding(top = 34.dp).semantics { heading() })
        W(tr("Never do this in or near water, while driving, or standing up. If you are pregnant or have epilepsy, a heart condition or high blood pressure, ask your doctor first. This is not medical advice."), 15.0, color = pale, modifier = Modifier.padding(top = 10.dp))
    }
    Box(Modifier.padding(horizontal = 24.dp).padding(bottom = 8.dp).fillMaxWidth().height(56.dp).tap(onClick = start).background(Color.White, CircleShape), Alignment.Center) { Caps(tr("Start session"), 15.0, always(0x000000)) }
}
