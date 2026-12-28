package com.wateen.app.design

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlinx.coroutines.delay

/** True when the phone asks for less motion (and in picture tests): rings and presses don't animate. */
val LocalStill = staticCompositionLocalOf { false }

/** Set by picture tests, which have no status bar. */
val LocalStatusBar = staticCompositionLocalOf<Dp?> { null }

/** Set inside a sheet, whose pages start below its own edge. */
val LocalTopRoom = staticCompositionLocalOf<Dp?> { null }

@Composable
fun Modifier.belowStatusBar(): Modifier = (LocalTopRoom.current ?: LocalStatusBar.current)?.let { padding(top = it) } ?: statusBarsPadding()

/** Clear of the phone's navigation bar; in picture tests, of the iPhone's home line. */
@Composable
fun Modifier.aboveNavigation(): Modifier = if (LocalStatusBar.current != null) padding(bottom = 34.dp) else navigationBarsPadding()

@Composable
fun WateenTheme(words: Words, dark: Boolean, still: Boolean = false, content: @Composable () -> Unit) {
    val assets = LocalContext.current.assets
    CompositionLocalProvider(
        LocalWords provides words, LocalDark provides dark, LocalStill provides still, LocalFonts provides remember { Fonts(assets) },
        LocalLayoutDirection provides if (words.arabic) LayoutDirection.Rtl else LayoutDirection.Ltr, content = content,
    )
}

@Composable
fun LeftToRight(content: @Composable () -> Unit) = CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr, content = content)

/** A unit written in Arabic comes after its number from the right (175 سم); %, °C and Latin units stay left to right. */
fun arabicUnit(unit: String?) = unit?.trim()?.firstOrNull()?.let { it in '\u0620'..'\u064A' } == true
@Composable
fun NumberAndUnit(unit: String?, content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalLayoutDirection provides if (arabicUnit(unit)) LayoutDirection.Rtl else LayoutDirection.Ltr, content = content)

private val darkPage = arrayOf(0f to hex(0x2B3237), 0.1f to hex(0x262E33), 0.2f to hex(0x21282E), 0.32f to hex(0x1D2226), 0.47f to hex(0x161A1E),
    0.61f to hex(0x131719), 0.82f to hex(0x101416), 1f to hex(0x0E1214))
private val lightPage = arrayOf(0f to hex(0xEEF0F2), 0.6f to hex(0xF9FAFB))

/** The page's ground, top to bottom. */
@Composable
fun Page(content: @Composable BoxScope.() -> Unit) =
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(*if (LocalDark.current) darkPage else lightPage)), content = content)

@Composable
fun Modifier.card(radius: Dp = 12.dp, fill: Tone = Palette.card): Modifier = background(fill.now, RoundedCornerShape(radius)).clip(RoundedCornerShape(radius))

/** Fades what it draws. */
fun Modifier.graphicsAlpha(a: Float) = if (a == 1f) this else graphicsLayer { alpha = a }

/** A tap that squashes to 96%, as on the iPhone (no Material ripple). [hold] runs on a long press. */
fun Modifier.tap(label: String? = null, enabled: Boolean = true, hold: (() -> Unit)? = null, onClick: () -> Unit): Modifier = composed {
    val touch = remember { MutableInteractionSource() }
    val pressed by touch.collectIsPressedAsState()
    val still = LocalStill.current
    val scale by animateFloatAsState(if (pressed && !still) 0.96f else 1f, spring(0.7f, 630f), label = "press")
    graphicsLayer { scaleX = scale; scaleY = scale }.combinedClickable(touch, null, enabled, label, Role.Button, onLongClick = hold, onClick = onClick)
}

/** A thin ring. [progress] null draws only the track; [band] is a lighter arc under it and [tick] a small mark. Always clockwise. */
@Composable
fun Dial(progress: Double?, color: Tone, size: Dp, line: Dp, band: ClosedFloatingPointRange<Double>? = null, tick: Double? = null, center: @Composable () -> Unit = {}) {
    val still = LocalStill.current
    val goal = progress?.toFloat() ?: 0f
    val shown = remember { Animatable(if (still) goal else 0f) }
    LaunchedEffect(goal, still) {
        if (still) shown.snapTo(goal) else { if (shown.value == 0f) delay(100); shown.animateTo(goal, spring(0.9f, (2 * PI * 2 * PI).toFloat())) }
    }
    val track = Palette.track.now
    val tint = color.now
    val text = Palette.text.now
    LeftToRight {
        Box(Modifier.size(size), Alignment.Center) {
            Canvas(Modifier.fillMaxSize()) {
                val w = line.toPx()
                drawCircle(track, this.size.minDimension / 2, style = Stroke(w))
                band?.let { arc(maxOf(0.0, it.start).toFloat(), minOf(1.0, it.endInclusive).toFloat(), Stroke(w), text.copy(alpha = 0.22f)) }
                if (progress != null) arc(0f, shown.value.coerceIn(0.006f, 1f), Stroke(w, cap = StrokeCap.Round), tint)
                tick?.let {
                    rotate((360 * it.coerceIn(0.0, 1.0)).toFloat()) {
                        val mark = Size(2.5.dp.toPx(), w + 2.dp.toPx())
                        drawRoundRect(text, Offset((this.size.width - mark.width) / 2, w / 2 - mark.height / 2), mark, CornerRadius(mark.width / 2))
                    }
                }
            }
            center()
        }
    }
}

/** An arc on the edge of the box, from the top, in turns. */
private fun DrawScope.arc(from: Float, to: Float, stroke: Stroke, color: androidx.compose.ui.graphics.Color) =
    drawArc(color, -90 + 360 * from, 360 * (to - from), false, style = stroke)

/** A number in a dial, with a smaller unit. */
@Composable
fun DialNumber(value: String?, unit: String? = null, size: Double = 25.0) = Row(horizontalArrangement = Arrangement.spacedBy(1.dp)) {
    val color = if (value == null) Palette.text3 else Palette.text
    W(value ?: "—", size, FontWeight.Bold, color, Modifier.alignByBaseline(), Face.NUMBER, lines = 1)
    if (unit != null && value != null) W(unit, size * 0.62, FontWeight.Bold, color, Modifier.alignByBaseline(), Face.NUMBER, lines = 1)
}
