package com.wateen.app.pages

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.aiBrush
import com.wateen.app.home.seenThrough
import kotlinx.coroutines.launch

// The pieces the inner pages share (Components.swift, HealthComponents.swift, SleepPage.swift).

/** Opens a page by its place, like "sleep" or "trend/HRV"; "" goes back. */
val LocalGo = staticCompositionLocalOf<(String) -> Unit> { {} }

private val fadeTop = Tone(0xEEF0F2, 0x2A3136)

/**
 * A pushed page: its content scrolls under the bar, blurred there, with the title in the middle and back at the start.
 * [bar] is a solid colour behind the title. [bottom] floats over the page's end, and [behind] is drawn under everything.
 */
@Composable
fun InnerPage(
    title: String, back: (() -> Unit)? = null, scroll: ScrollState = rememberScrollState(), trailing: @Composable RowScope.() -> Unit = {}, closes: Boolean = false, bare: Boolean = false,
    side: Dp = 16.dp, titleView: (@Composable () -> Unit)? = null, behind: @Composable BoxScope.() -> Unit = {}, blurs: Boolean = true, bar: Color? = null, bottom: @Composable BoxScope.() -> Unit = {},
    /** A long list in place of [content], drawn only where it shows. */
    items: (androidx.compose.foundation.lazy.LazyListScope.() -> Unit)? = null, content: @Composable ColumnScope.() -> Unit,
) = Page {
    val list = androidx.compose.foundation.lazy.rememberLazyListState()
    val go = LocalGo.current
    val leave = back ?: { go("") }
    val layer = rememberGraphicsLayer()
    behind()
    Box(Modifier.fillMaxSize().seenThrough(layer)) {
        if (items != null) androidx.compose.foundation.lazy.LazyColumn(Modifier.fillMaxSize().padding(horizontal = side), list) {
            item { Spacer(Modifier.belowStatusBar().height(54.dp)) }
            items()
            item { Spacer(Modifier.aboveNavigation().height(40.dp + com.wateen.app.ai.LocalBarRoom.current)) }
        } else Column(Modifier.fillMaxSize().verticalScroll(scroll)) {
            Spacer(Modifier.belowStatusBar().height(54.dp))
            Column(Modifier.fillMaxWidth().padding(horizontal = side), content = content)
            Spacer(Modifier.aboveNavigation().height(40.dp + com.wateen.app.ai.LocalBarRoom.current))
        }
    }
    if (bar != null) Box(Modifier.fillMaxWidth().background(bar)) { Spacer(Modifier.belowStatusBar().height(50.dp)) } else if (blurs) TopBlur(layer) { if (items == null) scroll.value else if (list.firstVisibleItemIndex > 0) Int.MAX_VALUE else list.firstVisibleItemScrollOffset }
    Box(Modifier.belowStatusBar().fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) {
        if (bare) Box(Modifier.align(Alignment.CenterStart).size(44.dp).tap(tr("Close"), onClick = leave), Alignment.Center) { Glyph(Icon.CLOSE, 19.dp, Palette.text, 1.8.dp) }
        else BarButton(if (closes) Icon.CLOSE else Icon.BACK, tr(if (closes) "Close" else "Back"), Modifier.align(Alignment.CenterStart), leave)
        Box(Modifier.align(Alignment.Center).padding(horizontal = 56.dp).semantics { heading() }) { titleView?.invoke() ?: Caps(tr(title), if (bare) 13.0 else 14.0, lines = 1, shrinkTo = 0.7) }
        Row(Modifier.align(Alignment.CenterEnd).padding(end = 6.dp), Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.CenterVertically, content = trailing)
    }
    bottom()
}

/** A tab's own page: its title in the bar, the dock at the end. */
@Composable
fun TabPage(title: String, behind: @Composable BoxScope.() -> Unit = {}, trailing: @Composable RowScope.() -> Unit = {}, scroll: ScrollState = rememberScrollState(), gap: Dp = 22.dp, side: Dp = 16.dp, top: Dp = 16.dp, content: @Composable ColumnScope.() -> Unit) = Page {
    val layer = rememberGraphicsLayer()
    Box(Modifier.fillMaxSize().seenThrough(layer)) {
        behind()
        Column(Modifier.fillMaxSize().verticalScroll(scroll)) {
            Spacer(Modifier.belowStatusBar().height(54.dp))
            Column(Modifier.fillMaxWidth().padding(horizontal = side).padding(top = top), Arrangement.spacedBy(gap), content = content)
            Spacer(Modifier.aboveNavigation().height(com.wateen.app.home.dockHeight + 40.dp))
        }
    }
    TopBlur(layer) { scroll.value }
    Box(Modifier.belowStatusBar().fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) {
        Box(Modifier.align(Alignment.Center).padding(horizontal = 56.dp).semantics { heading() }) { Caps(tr(title), 15.0, lines = 1, shrinkTo = 0.7) }
        Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically, content = trailing)
    }
    com.wateen.app.home.Dock(layer, Modifier.align(Alignment.BottomCenter))
}

/** What scrolls under the bar shows blurred and pale, clear again just below it. */
@Composable
private fun TopBlur(page: androidx.compose.ui.graphics.layer.GraphicsLayer, scrolled: () -> Int) {
    val ground = fadeTop.now
    val blurred = rememberGraphicsLayer()
    val blurs = android.os.Build.VERSION.SDK_INT >= 31
    Box(Modifier.fillMaxWidth().drawWithContent {
        val a = (scrolled() / 24.dp.toPx()).coerceIn(0f, 1f)
        if (a > 0) {
            val fade = Brush.verticalGradient(0f to Color.Black, 0.72f to Color.Black.copy(alpha = 0.94f), 1f to Color.Transparent, endY = size.height)
            val whole = Rect(Offset.Zero, size)
            val canvas = drawContext.canvas
            canvas.saveLayer(whole, Paint().apply { alpha = a })
            drawRect(ground)
            if (blurs) {
                blurred.renderEffect = BlurEffect(6.dp.toPx(), 6.dp.toPx(), TileMode.Clamp)
                blurred.record { drawLayer(page) }
                blurred.alpha = 0.32f
                clipRect { drawLayer(blurred) }
            }
            drawRect(fade, blendMode = BlendMode.DstIn)
            canvas.restore()
        }
    }) { Spacer(Modifier.belowStatusBar().height(66.dp)) }
}

private val barFill = Tone(0xFFFFFF, 0xFFFFFF, 0.72f, 0.10f)

/** The round key in a page's bar. */
@Composable
fun BarButton(icon: Icon, label: String, modifier: Modifier = Modifier, tap: () -> Unit) =
    Box(modifier.size(44.dp).tap(label, onClick = tap).background(barFill.now, CircleShape).border(0.5.dp, Palette.text.now.copy(alpha = 0.08f), CircleShape), Alignment.Center) {
        if (icon == Icon.INFO) Box(Modifier.size(21.dp).border(1.7.dp, Palette.text.now, CircleShape), Alignment.Center) { Glyph(icon, 14.dp, Palette.text, 1.9.dp) }
        else Glyph(icon, 17.dp, Palette.text, 2.2.dp, if (icon == Icon.BACK) Modifier.offset(x = (-1).dp) else Modifier)
    }

/** The outlined (i), or another small icon, in a ring. */
@Composable
fun RingButton(icon: Icon, label: String, tap: () -> Unit) = Box(Modifier.size(44.dp).tap(label, onClick = tap), Alignment.Center) {
    Box(Modifier.size(30.dp).border(1.5.dp, Palette.text2.now, CircleShape), Alignment.Center) { Glyph(icon, if (icon == Icon.INFO) 19.dp else 16.dp, Palette.text2, 2.dp) }
}

/** The small (i) of a card, which opens a sheet. */
@Composable
fun InfoMark(label: String, tap: () -> Unit) = Box(Modifier.size(44.dp, 32.dp).tap(label, onClick = tap), Alignment.Center) {
    Box(Modifier.size(18.dp).border(1.4.dp, Palette.text2.now, CircleShape), Alignment.Center) { Glyph(Icon.INFO, 11.dp, Palette.text2, 1.4.dp) }
}

@Composable
fun Title(text: String, modifier: Modifier = Modifier, trailing: @Composable () -> Unit = {}) = Row(modifier.fillMaxWidth().heightIn(min = 36.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
    W(tr(text), 21.0, FontWeight.SemiBold, modifier = Modifier.semantics { heading() })
    trailing()
}

@Composable
fun Rule(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(0.5.dp).background(Palette.separator.now))

/** A plain card with 16-point corners. */
@Composable
fun BigCard(modifier: Modifier = Modifier, top: Dp = 18.dp, bottom: Dp = 18.dp, side: Dp = 16.dp, content: @Composable ColumnScope.() -> Unit) =
    Column(modifier.fillMaxWidth().card(16.dp).padding(start = side, end = side, top = top, bottom = bottom), content = content)

/** A caps title over content, opening a page when [place] is set. */
@Composable
fun TrendCard(title: String, place: String?, content: @Composable ColumnScope.() -> Unit) {
    val go = LocalGo.current
    val name = tr(title)
    BigCard(if (place != null) Modifier.tap(name) { go(place) } else Modifier, top = 20.dp, bottom = 16.dp) {
        Row(Modifier.fillMaxWidth().heightIn(min = 18.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Caps(name, 12.0, modifier = Modifier.weight(1f))
            if (place != null) Glyph(Icon.FORWARD, 14.dp, Palette.text2, 1.8.dp)
        }
        Spacer(Modifier.height(16.dp))
        content()
    }
}

@Composable
fun KeyMark(color: Color, title: String, ring: Boolean = false) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
    if (ring) Box(Modifier.size(11.dp).border(2.5.dp, color, CircleShape)) else Box(Modifier.size(12.dp).background(color, RoundedCornerShape(2.dp)))
    Caps(tr(title), 10.5, lines = 1)
}

@Composable
fun Keys(gap: Dp = 14.dp, content: @Composable RowScope.() -> Unit) = Row(Modifier.fillMaxWidth().padding(bottom = 10.dp), Arrangement.spacedBy(gap, Alignment.End), content = content)

// Levels

object SleepTint {
    val poor = Tone(0xD9821E, 0xF5A73B)
    val sufficient = Tone(0x8C9196, 0x8C9196)
    val optimal = Tone(0x1E9E5A, 0x6EEDA5)
    val inset = Tone(0x000000, 0x000000, 0.05f, 0.32f)
    val need = Tone(0x3D8FE0, 0x3D8FE0)
    val stressLow = Tone(0x4F86C6, 0x6FA8DC)
    val line = Tone(0x4F86C6, 0x7FAEDD)
    val neutralBar = Tone(0xB9BDC2, 0xE2E3E4)
}

object StageTint { val deep = hex(0xFF5ED9); val rem = hex(0xA23BEA); val light = hex(0xA99CFF) }

val zoneTints = listOf(hex(0xA3B9C7), hex(0x3F8EBB), hex(0x4FB08C), hex(0xFCA152), hex(0xFF581F))

enum class Level(val tone: Tone, val word: String) {
    POOR(SleepTint.poor, "Poor"), SUFFICIENT(SleepTint.sufficient, "Sufficient"), OPTIMAL(SleepTint.optimal, "Optimal");
    companion object {
        fun of(v: Double, optimal: Double, sufficient: Double) = if (v >= optimal) OPTIMAL else if (v >= sufficient) SUFFICIENT else POOR
        /** Share of sleep in high stress: lower is better. */
        fun stress(percent: Double) = if (percent < 1) OPTIMAL else if (percent <= 5) SUFFICIENT else POOR
    }
}

/** Three short bars, the level's one lit. */
@Composable
fun LevelBars(level: Level?) = LeftToRight {
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        for (l in Level.entries) Box(Modifier.size(20.dp, 3.5.dp).background(if (l == level) l.tone.now else Palette.text.now.copy(alpha = 0.14f), CircleShape))
    }
}

/** Today over the usual: "7:00 ▼" above "7:30". [scale] shrinks all of it, as in the rows under a ring. */
@Composable
fun Versus(value: Double, usual: Double?, higherIsBetter: Boolean = true, step: Double = 0.5, scale: Double = 1.0, format: (Double) -> String) = LeftToRight {
    val higher = usual?.let { if (value > it + step) true else if (value < it - step) false else null }
    val s = scale.toFloat()
    Column(verticalArrangement = Arrangement.spacedBy(2.dp * s)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp * s), verticalAlignment = Alignment.CenterVertically) {
            W(format(value), 30.0 * scale, FontWeight.Bold, face = Face.NUMBER, lines = 1)
            if (higher != null) Glyph(if (higher) Icon.UP else Icon.DOWN, 10.dp * s, if (higher == higherIsBetter) SleepTint.optimal else SleepTint.poor)
            else if (usual != null) Box(Modifier.size(8.dp * s).background(Palette.text2.now, CircleShape))
        }
        if (usual != null) W(format(usual), 14.0 * scale, FontWeight.SemiBold, Palette.text2, face = Face.NUMBER, lines = 1)
    }
}

/** Diagonal stripes for the empty part of a bar. */
fun DrawScope.hatch(ink: Color, radius: Float, gap: Float = 6.dp.toPx(), width: Float = 2.dp.toPx(), strength: Float = 0.13f) {
    val box = Path().apply { addRoundRect(androidx.compose.ui.geometry.RoundRect(Rect(Offset.Zero, size), androidx.compose.ui.geometry.CornerRadius(radius))) }
    drawContext.canvas.save()
    drawContext.canvas.clipPath(box)
    drawRect(ink.copy(alpha = 0.04f))
    var x = -size.height
    while (x < size.width) { drawLine(ink.copy(alpha = strength), Offset(x, size.height), Offset(x + size.height, 0f), width); x += gap }
    drawContext.canvas.restore()
}

/** A bar filled to [share] of a hatched track, with the usual [range] dashed over it. */
@Composable
fun ShareBar(share: Double, color: Color, range: ClosedFloatingPointRange<Double>? = null, height: Dp = 15.dp, radius: Dp = 4.dp) {
    val ink = Palette.text.now
    LeftToRight {
        Canvas(Modifier.fillMaxWidth().height(height)) {
            val r = radius.toPx()
            hatch(ink, r)
            if (share > 0) drawRoundRect(color, size = Size(maxOf(6.dp.toPx(), size.width * share.toFloat()), size.height), cornerRadius = androidx.compose.ui.geometry.CornerRadius(r))
            range?.let {
                val h = 22.dp.toPx()
                val at = Offset(size.width * it.start.toFloat(), (size.height - h) / 2)
                val box = Size(maxOf(4.dp.toPx(), size.width * (it.endInclusive - it.start).toFloat()), h)
                drawRect(ink.copy(alpha = 0.1f), at, box)
                drawRect(ink.copy(alpha = 0.7f), at, box, style = Stroke(1.2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 2.dp.toPx()))))
            }
        }
    }
}

/** The card under a page's ring: a soft light falls on it from the ring, and a notch points up. */
@Composable
fun RingCard(content: @Composable ColumnScope.() -> Unit) {
    val dark = LocalDark.current
    val notch = Tone(0xFFFFFF, 0x2F3337).now
    Column(Modifier.fillMaxWidth().drawBehind {
        val w = 22.dp.toPx(); val h = 11.dp.toPx()
        drawPath(Path().apply { moveTo(size.width / 2, -10.dp.toPx()); lineTo(size.width / 2 + w / 2, h - 10.dp.toPx()); lineTo(size.width / 2 - w / 2, h - 10.dp.toPx()); close() }, notch)
    }.clip(RoundedCornerShape(16.dp)).drawBehind {
        if (!dark) return@drawBehind drawRect(Color.White)
        val stops = arrayOf(0f to hex(0x2D3135), 0.22f to hex(0x282C2F), 0.44f to hex(0x23272B), 0.65f to hex(0x1D2124), 0.82f to hex(0x171B1E), 1f to hex(0x14181B))
        // Falls off faster downwards than sideways.
        scale(1f, 0.78f, Offset.Zero) { drawRect(Brush.radialGradient(*stops, center = Offset(size.width / 2, 0f), radius = size.width * 0.72f), size = Size(size.width, size.height / 0.78f)) }
    }.padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 16.dp), content = content)
}

/** The wordmark in a big ring. */
@Composable
fun RingMark() = LeftToRight {
    WateenName(16.0, Palette.text2)
}

/** "▲▼ Today vs. last 30 days" at the foot of a ring's card. */
@Composable
fun VersusLegend(day: String) = Row(Modifier.padding(top = 8.dp).fillMaxWidth().height(36.dp).background(SleepTint.inset.now, RoundedCornerShape(10.dp)).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) {
    Glyph(Icon.UP, 9.dp, SleepTint.optimal); Spacer(Modifier.width(2.dp)); Glyph(Icon.DOWN, 9.dp, SleepTint.poor)
    W(day, 13.0, modifier = Modifier.padding(start = 12.dp, end = 4.dp), lines = 1)
    W(tr("vs. last 30 days"), 13.0, color = Palette.body, lines = 1)
}

// Wateen's own cards

enum class Claim(val word: String) { MEASURED("Measured"), ESTIMATE("Estimate"), PATTERN("Pattern") }

@Composable
fun ClaimChip(kind: Claim, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(6.dp)
    Box(modifier.then(when (kind) {
        Claim.MEASURED -> Modifier.background(Palette.raised.now, shape)
        Claim.ESTIMATE -> Modifier.border(1.dp, Palette.text3.now, shape)
        Claim.PATTERN -> Modifier.background(hex(0xC04BE0).copy(alpha = 0.16f), shape)
    }).padding(horizontal = 6.dp, vertical = 2.dp)) {
        W(tr(kind.word), 11.0, FontWeight.Bold, when (kind) { Claim.MEASURED -> Palette.text; Claim.ESTIMATE -> Palette.text2; Claim.PATTERN -> Palette.ai }, lines = 1)
    }
}

@Composable
fun StatTile(value: String?, label: String, modifier: Modifier) = Column(modifier.card().padding(horizontal = 14.dp, vertical = 12.dp), Arrangement.spacedBy(2.dp)) {
    W(value ?: "—", 19.0, FontWeight.Bold, if (value == null) Palette.text3 else Palette.text, face = Face.NUMBER, lines = 1, shrinkTo = 0.6)
    Caps(tr(label), 10.5, Palette.text2)
}

@Composable
fun Tiles(vararg tiles: Pair<String?, String>) = Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(8.dp)) { for ((v, l) in tiles) StatTile(v, l, Modifier.weight(1f).fillMaxHeight()) }

/** The round mark, a caps title, then plain text. */
@Composable
fun NoticedCard(title: String = "Wateen noticed", content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxWidth().card().padding(horizontal = 20.dp, vertical = 18.dp), Arrangement.spacedBy(8.dp)) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { WateenMark(22.dp); Caps(tr(title), 12.0) }
    content()
}

@Composable
fun Claimed(kind: Claim, text: String, size: Double = 16.0, color: Tone = Palette.text) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    ClaimChip(kind, Modifier.alignByBaseline())
    W(text, size, color = color, modifier = Modifier.weight(1f).alignByBaseline())
}

/** Nights still needed, with their bars. Nothing once they're done. */
@Composable
fun CalibrationStrip(goal: Int, done: Int, text: String) {
    if (done >= goal) return
    Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { Glyph(Icon.MOON_STARS, 17.dp, Palette.ai); W(tr(text, goal - done), 13.0, FontWeight.SemiBold) }
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for (i in 0 until goal) Box(Modifier.weight(1f).height(6.dp).background(if (i < done) aiBrush else SolidColor(Palette.track.now), CircleShape))
        }
    }
}

/** A row that opens a page: tile icon, title, detail. */
@Composable
fun LinkRow(title: String, detail: String, icon: Icon, color: Tone, value: String? = null, tap: () -> Unit) =
    Row(Modifier.fillMaxWidth().tap(tr(title), onClick = tap).card().padding(16.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        IconTile(icon, color)
        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(tr(title), 17.0, FontWeight.SemiBold); W(tr(detail), 12.0, color = Palette.text2) }
        if (!value.isNullOrEmpty()) W(value, 15.0, FontWeight.SemiBold, lines = 1)
        Glyph(Icon.FORWARD, 12.dp, Palette.text3, 2.dp)
    }

@Composable
fun IconTile(icon: Icon, color: Tone, size: Dp = 40.dp) = Box(Modifier.size(size).background(Palette.raised.now, RoundedCornerShape(12.dp)), Alignment.Center) { Glyph(icon, size * 0.48f, color, 1.8.dp) }

/** A pill to choose one of a few. */
@Composable
fun <T> Segments(options: List<Pair<T, String>>, picked: T, modifier: Modifier = Modifier, pick: (T) -> Unit) =
    Row(modifier.fillMaxWidth().height(32.dp).background(Tone(0x787880, 0x787880, 0.12f, 0.24f).now, CircleShape).padding(2.dp)) {
        for ((value, name) in options) {
            val on = value == picked
            Box(Modifier.weight(1f).fillMaxHeight().tap(tr(name)) { pick(value) }.background(if (on) Tone(0xFFFFFF, 0x636366).now else Color.Transparent, CircleShape).padding(horizontal = 4.dp), Alignment.Center) {
                W(tr(name), 13.0, if (on) FontWeight.SemiBold else FontWeight.Medium, lines = 1, shrinkTo = 0.65)
            }
        }
    }

private val sheetGround = Tone(0xFFFFFF, 0x1E2225)

/** A sheet that covers most of the page and scrolls; it can be pulled down to close. */
@Composable
fun TallSheet(close: () -> Unit, share: Float = 0.94f, page: Boolean = false, content: @Composable ColumnScope.() -> Unit) = FixedSheet(close, share, page) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(top = 22.dp).padding(horizontal = 20.dp)) { content(); Spacer(Modifier.aboveNavigation().height(24.dp)) }
}

/** The same sheet, for content that places itself. [grow]: pulled up. */
@Composable
fun FixedSheet(close: () -> Unit, share: Float = 0.94f, page: Boolean = true, grow: (() -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    BackHandler(onBack = close)
    val still = LocalStill.current
    val scope = rememberCoroutineScope()
    val down = remember { Animatable(if (still) 0f else 1f) }
    LaunchedEffect(Unit) { down.animateTo(0f, spring(0.95f, 380f)) }
    fun leave() { scope.launch { down.animateTo(1f, spring(1f, 700f)); close() } }
    Box(Modifier.fillMaxSize().drawBehind { drawRect(Color.Black.copy(alpha = 0.35f * (1 - down.value))) }.clickable(null, null, onClick = ::leave), Alignment.BottomCenter) {
        val shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)
        Box(Modifier.graphicsLayer { translationY = size.height * down.value }.fillMaxWidth().fillMaxHeight(share).clip(shape).background(sheetGround.now).clickable(null, null) {}) {
            if (page) Page {}
            Column(Modifier.fillMaxSize(), content = content)
            Box(Modifier.fillMaxWidth().height(28.dp).pointerInput(Unit) {
                var up = 0f
                detectVerticalDragGestures(onDragStart = { up = 0f }, onDragEnd = { if (up > 40.dp.toPx()) grow?.invoke(); if (down.value > 0.2f) leave() else scope.launch { down.animateTo(0f) } }) { change, y ->
                    change.consume(); up -= y; scope.launch { down.snapTo((down.value + y / (this@pointerInput.size.height * 28f)).coerceIn(0f, 1f)) }
                }
            }, Alignment.TopCenter) { Box(Modifier.padding(top = 6.dp).size(36.dp, 5.dp).background(Palette.text3.now.copy(alpha = 0.6f), CircleShape)) }
        }
    }
}

// Text of the explaining pages

@Composable fun BigHeading(text: String, top: Dp = 0.dp) = W(tr(text), 26.0, FontWeight.SemiBold, modifier = Modifier.padding(top = top).semantics { heading() })
@Composable fun Para(text: String) = W(tr(text), 15.0, color = Palette.body)
@Composable fun SubPara(title: String, text: String, color: Tone = Palette.text) = Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { W(tr(title), 17.0, FontWeight.Medium, color); Para(text) }

/** The outlined key at the end of a guide. */
@Composable
fun OutlineButton(title: String, modifier: Modifier = Modifier, tap: () -> Unit) =
    Box(modifier.fillMaxWidth().heightIn(min = 44.dp).tap(onClick = tap).border(1.5.dp, Palette.text.now.copy(alpha = 0.35f), RoundedCornerShape(12.dp)), Alignment.Center) { Caps(tr(title), 12.0, align = TextAlign.Center) }
