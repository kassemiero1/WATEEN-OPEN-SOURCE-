package com.wateen.app.alarm

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.FullSheet
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.intake.SleepPlan
import com.wateen.shared.time.Moment
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// BreathingCheckView.swift: three slow breaths prove you're awake. Hold while you breathe in, let go to breathe out.
// Or, if you picked something by your sink, wash your face and scan it.

private val violet = listOf(hex(0xFF5ED9), hex(0xC04BE0), hex(0x8A5CFF))
private const val ROUNDS = 3
private const val BREATH = 4000

enum class CheckStep(val label: String) { READY("Hold"), IN("Breathe in"), OUT("Breathe out"), DONE("") }

@Composable
fun WakeCheck(closable: Boolean, plan: () -> SleepPlan, soften: (Boolean) -> Unit, done: () -> Unit, close: () -> Unit, start: () -> Unit, first: CheckStep = CheckStep.READY) {
    var step by remember { mutableStateOf(first) }
    fun finish() { if (step != CheckStep.DONE) { step = CheckStep.DONE; done() } }
    // Going back doesn't end a real alarm.
    BackHandler { if (step == CheckStep.DONE) start() else if (closable) close() }
    val dark = LocalDark.current
    Box(Modifier.fillMaxSize().background(Palette.background.now)) {
        Glow(if (step == CheckStep.DONE) listOf(hex(0x3CCFC4), hex(0x9278FF), hex(0xFF8C7A)) else listOf(hex(0xA98BFF), hex(0x4A9BFF)), (if (dark) 0.55f else 0.28f) * if (step == CheckStep.DONE) 1f else 0.7f)
        Crossfade(step == CheckStep.DONE, animationSpec = tween(500), label = "check") { if (it) Morning(remember { plan() }, start) else Breaths(step, { step = it }, closable, soften, ::finish, close) }
    }
}

/** Soft lights behind the top (AtmosphereGlow). */
@Composable
private fun Glow(colors: List<Color>, strength: Float) = LeftToRight {
    Canvas(Modifier.fillMaxWidth().height(400.dp).graphicsAlpha(strength)) {
        val h = 520.dp.toPx(); val w = size.width
        val spots = listOf(floatArrayOf(0.25f, 0.45f, 0.40f, 0.45f), floatArrayOf(0.78f, 0.35f, 0.38f, 0.40f), floatArrayOf(0.55f, 0.75f, 0.30f, 0.30f))
        for ((c, s) in colors.zip(spots)) {
            val at = Offset(s[0] * w, s[1] * h - 120.dp.toPx())
            val r = maxOf(s[2] * w, s[3] * h) * 0.7f + 14.dp.toPx()
            drawCircle(Brush.radialGradient(0f to c.copy(alpha = 0.94f), 0.3f to c.copy(alpha = 0.66f), 0.65f to c.copy(alpha = 0.27f), 0.88f to c.copy(alpha = 0.06f), 1f to c.copy(alpha = 0f), center = at, radius = r), r, at)
        }
    }
}

@Composable
private fun Breaths(step: CheckStep, go: (CheckStep) -> Unit, closable: Boolean, soften: (Boolean) -> Unit, finish: () -> Unit, close: () -> Unit) {
    val sink = LocalChoices.current.sinkCode
    val scope = rememberCoroutineScope()
    val feel = LocalHapticFeedback.current
    val size = remember { Animatable(0.55f) }
    var move by remember { mutableStateOf<Job?>(null) }
    var completed by remember { mutableIntStateOf(0) }
    var began by remember { mutableLongStateOf(0L) }
    var hint by remember { mutableStateOf("Press and hold the circle, and breathe in") }
    var scanning by remember { mutableStateOf(false) }
    val now by rememberUpdatedState(step)
    fun glide(to: Float, ms: Int) { move?.cancel(); move = scope.launch { size.animateTo(to, tween(ms, easing = FastOutSlowInEasing)) } }
    fun next(s: CheckStep) { go(s); feel.performHapticFeedback(HapticFeedbackType.SegmentTick) }

    fun press() {
        if (now != CheckStep.READY) return
        soften(true); next(CheckStep.IN); began = android.os.SystemClock.elapsedRealtime()
        hint = "Keep holding while you breathe in"; glide(1f, BREATH)
    }
    fun release() {
        if (now != CheckStep.IN) return
        if (android.os.SystemClock.elapsedRealtime() - began < BREATH - 300) {
            next(CheckStep.READY); soften(false)
            hint = "A little longer. Hold for the whole breath in"; glide(0.55f, 600)
            return
        }
        next(CheckStep.OUT); hint = "Let go and breathe out slowly"; glide(0.55f, BREATH)
        scope.launch {
            delay(BREATH.toLong())
            if (now != CheckStep.OUT) return@launch
            completed++
            if (completed >= ROUNDS) finish() else { next(CheckStep.READY); soften(false); hint = "Again: hold and breathe in" }
        }
    }

    Column(Modifier.fillMaxSize().belowStatusBar().aboveNavigation().padding(horizontal = 22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth()) {
            Column(Modifier.fillMaxWidth().padding(top = 48.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                W(tr("Wake-up check"), 34.0, FontWeight.Bold, align = TextAlign.Center)
                W(tr("Three slow breaths to stop the alarm"), 15.0, color = Palette.text2, align = TextAlign.Center)
            }
            if (closable) Box(Modifier.align(Alignment.TopEnd).size(44.dp).tap(tr("Close"), onClick = close), Alignment.Center) { Glyph(Icon.CLOSE, 17.dp, Palette.text, 2.2.dp) }
        }
        Spacer(Modifier.weight(1f))
        val name = tr("Breathing circle. %@", tr(hint))
        Box(Modifier.size(280.dp).pointerInput(Unit) {
            awaitEachGesture { awaitFirstDown(); press(); waitForUpOrCancellation(); release() }
        }.clearAndSetSemantics {
            contentDescription = name; role = Role.Button
            // TalkBack: one tap runs a whole guided breath.
            onClick { if (now == CheckStep.READY) { press(); scope.launch { delay(BREATH.toLong()); release() } }; true }
        }, Alignment.Center) {
            Canvas(Modifier.fillMaxSize()) {
                val r = this.size.width / 2
                val all = Offset(this.size.width, this.size.height)
                drawCircle(Brush.linearGradient(violet.map { it.copy(alpha = 0.18f) }, Offset.Zero, all), r)
                val s = r * size.value
                val glow = s + 46.dp.toPx()
                drawCircle(Brush.radialGradient(0f to violet[1].copy(alpha = 0.45f), (s - 30.dp.toPx()) / glow to violet[1].copy(alpha = 0.42f), s / glow to violet[1].copy(alpha = 0.22f), 1f to violet[1].copy(alpha = 0f), radius = glow), glow)
                drawCircle(Brush.linearGradient(violet, center - Offset(s, s), center + Offset(s, s)), s)
            }
            W(tr(step.label), 20.0, FontWeight.SemiBold, always(0xFFFFFF))
        }
        Row(Modifier.padding(top = 28.dp), Arrangement.spacedBy(10.dp)) {
            for (i in 0 until ROUNDS) Box(Modifier.size(12.dp).then(if (i < completed) Modifier.background(Brush.horizontalGradient(violet), CircleShape) else Modifier.background(Palette.track.now, CircleShape)))
        }
        W(tr(hint), 15.0, color = Palette.text2, align = TextAlign.Center, modifier = Modifier.padding(top = 28.dp))
        Spacer(Modifier.weight(1f))
        if (sink.isNotEmpty()) WideButton(Icon.SCAN, "Or wash your face and scan", Modifier.padding(bottom = 16.dp)) { scanning = true }
    }
    if (scanning) FullSheet { SinkScan(sink, { scanning = false }) { scanning = false; finish() } }
}

/** The outlined pill across the page, with a small picture. */
@Composable
fun WideButton(icon: Icon, title: String, modifier: Modifier = Modifier, enabled: Boolean = true, tap: () -> Unit) =
    Row(modifier.fillMaxWidth().heightIn(min = 48.dp).graphicsAlpha(if (enabled) 1f else 0.4f).tap(enabled = enabled, onClick = tap).border(1.5.dp, Palette.text.now.copy(alpha = 0.7f), CircleShape).padding(horizontal = 20.dp, vertical = 10.dp), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        Glyph(icon, 16.dp, Palette.text, 1.4.dp); Caps(tr(title), 13.0, align = TextAlign.Center)
    }

@Composable
private fun Morning(plan: SleepPlan, start: () -> Unit) = Column(Modifier.fillMaxSize().belowStatusBar().aboveNavigation().padding(22.dp), Arrangement.spacedBy(22.dp)) {
    Spacer(Modifier.weight(1f))
    Glyph(Icon.SUN, 52.dp, Palette.heartRate, 4.dp)
    W(tr("Good morning"), 34.0, FontWeight.Bold)
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        W(tr("Tonight, aim to be in bed by %@.", plan.bedtime.clock), 17.0, FontWeight.SemiBold, Palette.text2)
        W(tr("Once the band is on, this is where your recovery score shows up."), 17.0, FontWeight.SemiBold, Palette.text3)
    }
    Spacer(Modifier.weight(1f))
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).tap(onClick = start).background(Palette.ink.now, CircleShape), Alignment.Center) { Caps(tr("Start the day"), 14.0, Palette.onInk) }
}

/** The alarm without the check: the time, and one big Stop. */
@Composable
fun RingingPage(since: Moment, done: () -> Unit) {
    BackHandler {}
    Box(Modifier.fillMaxSize().background(Palette.background.now)) {
        Glow(listOf(hex(0xA98BFF), hex(0x4A9BFF)), if (LocalDark.current) 0.385f else 0.2f)
        Column(Modifier.fillMaxSize().belowStatusBar().aboveNavigation().padding(22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.weight(1f))
            W(tr("Good morning"), 22.0, FontWeight.SemiBold, Palette.text2)
            W(since.clock, 64.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
            Spacer(Modifier.weight(1f))
            Box(Modifier.fillMaxWidth().heightIn(min = 64.dp).tap(onClick = done).background(Palette.ink.now, CircleShape), Alignment.Center) { Caps(tr("Stop"), 16.0, Palette.onInk) }
        }
    }
}
