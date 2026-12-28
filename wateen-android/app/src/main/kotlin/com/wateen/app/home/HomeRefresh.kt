package com.wateen.app.home

import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Home's pull to refresh (HomeRefresh.swift): the top bar stays put while the page comes down, an arrow shows,
 * then the logo draws itself; it turns while the data loads, and a "Data caught up" banner opens for a moment.
 */
@Stable
class HomePull(private val density: Float, private val scope: CoroutineScope, private val refresh: suspend () -> String?, pull: Float = 0f, refreshing: Boolean = false, caughtUp: String? = null) : NestedScrollConnection {
    /** How far the page is pulled down, in pixels. */
    var pull by mutableFloatStateOf(pull * density)
        private set
    var refreshing by mutableStateOf(refreshing)
        private set
    /** The time on the banner while it shows. */
    var caughtUp by mutableStateOf(caughtUp)
        private set
    val points: Float get() = pull / density
    private var back: Job? = null

    override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
        if (pull <= 0 || available.y >= 0 || refreshing) return Offset.Zero
        val used = maxOf(available.y, -pull)
        pull += used
        return Offset(0f, used)
    }

    override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
        if (available.y <= 0 || refreshing || source != NestedScrollSource.UserInput) return Offset.Zero
        back?.cancel()
        // Harder the further it goes, as on the iPhone.
        pull += available.y * 0.55f / (1 + points / 220)
        return Offset(0f, available.y)
    }

    override suspend fun onPreFling(available: Velocity): Velocity {
        if (pull <= 0 || refreshing) return Velocity.Zero
        back?.cancel()
        back = scope.launch { if (points >= FULL) load() else settle(0f) }
        return available
    }

    private suspend fun settle(to: Float) = animate(pull, to * density, animationSpec = spring(1f, 300f)) { v, _ -> pull = v }

    private suspend fun load() {
        refreshing = true
        val synced = try { coroutineScope {
            val work = async { refresh() }
            settle(60f); delay(400)
            work.await()
        } } finally { refreshing = false }
        settle(0f)
        if (synced == null) return
        // The page springs back first, then the banner opens, stays a moment and closes. A new pull must not leave it open.
        scope.launch { delay(200); caughtUp = synced; delay(1600); caughtUp = null }
    }

    companion object { const val FULL = 100f }
}

@Composable
fun rememberHomePull(refresh: suspend () -> String?): HomePull {
    val density = LocalDensity.current.density
    val scope = rememberCoroutineScope()
    val latest by rememberUpdatedState(refresh)
    return remember(density) { HomePull(density, scope, { latest() }) }
}

private val pullGrey = Tone(0x7E8387, 0x868B8E)

/** The thin arrow under the top bar over the first stretch of the pull. */
@Composable
fun PullArrow(p: HomePull, modifier: Modifier) {
    val c = pullGrey.now
    Canvas(modifier.offset(y = 47.dp).size(15.7.dp, 17.dp).graphicsLayer { alpha = if (p.refreshing) 0f else ((p.points - 15) / 25).coerceIn(0f, 1f) * (1 - ((p.points - 55) / 20).coerceIn(0f, 1f)) }) {
        val path = Path().apply { moveTo(size.width / 2, 0f); lineTo(size.width / 2, size.height); moveTo(0f, size.height - size.width / 2); lineTo(size.width / 2, size.height); lineTo(size.width, size.height - size.width / 2) }
        drawPath(path, c, style = Stroke(1.4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** The ring and the و over the wordmark: drawn by the pull, turning and writing itself while the data loads. */
@Composable
fun PullLogo(p: HomePull, place: Modifier) {
    val modifier = place.offset(y = (-37.7).dp)
    val still = LocalStill.current
    if (p.refreshing && !still) {
        val run = rememberInfiniteTransition(label = "logo")
        val turn by run.animateFloat(0f, 1f, infiniteRepeatable(tween(1100, easing = LinearEasing), RepeatMode.Restart), "turn")
        val mark by run.animateFloat(0f, 1f, infiniteRepeatable(tween(1400, easing = LinearEasing), RepeatMode.Restart), "mark")
        Logo(modifier, { 1f }) { Triple(0.8f, turn, mark) }
    } else Logo(modifier, { if (p.refreshing) 1f else ((p.points - 50) / 15).coerceIn(0f, 1f) }) {
        if (p.refreshing) Triple(0.8f, 0.15f, 0.65f)
        else ((p.points - 55) / 45).coerceIn(0f, 1f).let { Triple(it, 0f, ((it - 0.5f) / 0.5f).coerceIn(0f, 1f)) }
    }
}

/** The logo turning and writing itself while Home works today out. */
@Composable
fun TurningMark(side: androidx.compose.ui.unit.Dp, modifier: Modifier) {
    val name = tr("Updating"); val said = modifier.semantics { contentDescription = name }
    if (LocalStill.current) return Logo(said, { 1f }, side) { Triple(0.8f, 0.15f, 1f) }
    val run = rememberInfiniteTransition(label = "logo")
    val turn by run.animateFloat(0f, 1f, infiniteRepeatable(tween(1100, easing = LinearEasing), RepeatMode.Restart), "turn")
    val mark by run.animateFloat(0f, 1f, infiniteRepeatable(tween(1400, easing = LinearEasing), RepeatMode.Restart), "mark")
    Logo(said, { 1f }, side) { Triple(0.8f, turn, mark) }
}

@Composable
private fun Logo(modifier: Modifier, shown: () -> Float, side: androidx.compose.ui.unit.Dp = 31.7.dp, look: () -> Triple<Float, Float, Float>) {
    val c = pullGrey.now; val arabic = isArabic
    Canvas(modifier.size(side).graphicsLayer { alpha = shown() }) {
        val (ring, turn, mark) = look()
        if (ring > 0) drawArc(c, -90 + 360 * turn, 360 * ring, false, style = Stroke(1.1.dp.toPx(), cap = StrokeCap.Round))
        if (mark <= 0) return@Canvas
        val box = size.width * 0.6f
        val at = Offset((size.width - box) / 2 + size.width * 0.01f, (size.height - box) / 2 + size.height * 0.03f)
        val part = Path()
        PathMeasure().run { setPath(wateenPath(box / 100, arabic), false); getSegment(0f, length * mark, part) }
        part.translate(at)
        drawPath(part, c, style = Stroke(1.4.dp.toPx(), cap = StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
    }
}

/** "Data caught up · Synced to 3:00 PM", under the top bar, pushing the page down while it shows. */
@Composable
fun ColumnScope.CaughtUp(p: HomePull) {
    var last by remember { mutableStateOf("") }
    p.caughtUp?.let { last = it }
    AnimatedVisibility(p.caughtUp != null, enter = fadeIn(tween(300)) + expandVertically(tween(300)), exit = fadeOut(tween(300)) + shrinkVertically(tween(300))) {
        Row(Modifier.padding(top = 31.3.dp).fillMaxWidth().height(55.7.dp).background(Tone(0x14171A, 0x000000).now, RoundedCornerShape(10.dp)).padding(start = 12.dp, end = 13.3.dp), verticalAlignment = Alignment.CenterVertically) {
            val white = Tone(0xFFFFFF, 0xFFFFFF)
            val green = Tone(0x00E893, 0x00E893)
            Glyph(Icon.CLOUD, 19.7.dp, Tone(0x737275, 0x737275), 1.1.dp)
            Caps(tr("Data caught up"), 10.5, white, Modifier.padding(start = 9.dp).weight(1f), lines = 1, shrinkTo = 0.8)
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Caps(tr("Synced to"), 10.5, white, lines = 1)
                W(last, 11.5, FontWeight.SemiBold, green, face = Face.NUMBER, lines = 1)
            }
            Glyph(Icon.CHECK, 14.dp, green, 2.2.dp, Modifier.padding(start = 11.3.dp))
        }
    }
}

/** Keeps something turning while it loads. */
@Composable
fun Turning(content: @Composable () -> Unit) {
    val turn = if (LocalStill.current) 0f else rememberInfiniteTransition(label = "wait").animateFloat(0f, 360f, infiniteRepeatable(tween(900, easing = LinearEasing)), "turn").value
    androidx.compose.foundation.layout.Box(Modifier.graphicsLayer { rotationZ = turn }) { content() }
}
