package com.wateen.app.home

import com.wateen.app.design.LocalStill
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.SweepGradientShader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.LinearEasing
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*

/** The room a page keeps clear for the dock. */
val dockHeight = 66.dp

/** Keeps a copy of the page for the dock to blur. */
fun Modifier.seenThrough(layer: GraphicsLayer): Modifier = drawWithContent {
    layer.record { this@drawWithContent.drawContent() }
    drawLayer(layer)
}

private val glass = Tone(0xF7F8F9, 0x202427, 0.72f, 0.72f)

private val pageEnd = Tone(0xF9FAFB, 0x0E1214)

/** The page behind, blurred, under a tint. Android 10 and 11 can't blur, so the tint is nearly solid there. */
@Composable
internal fun Modifier.glass(page: GraphicsLayer, shape: Shape): Modifier {
    val blurred = rememberGraphicsLayer()
    var at by remember { mutableStateOf(Offset.Zero) }
    val blurs = android.os.Build.VERSION.SDK_INT >= 31
    val tint = if (blurs) glass.now else glass.now.copy(alpha = 0.96f)
    val ground = pageEnd.now
    return onPlaced { at = it.positionInRoot() }.clip(shape).drawBehind {
        if (blurs) {
            blurred.renderEffect = BlurEffect(20.dp.toPx(), 20.dp.toPx(), TileMode.Clamp)
            blurred.record { translate(-at.x, -at.y) { drawLayer(page) } }
            // Its own ground first, or the sharp page would show between the blurred shapes.
            drawRect(ground)
            drawLayer(blurred)
        }
        drawRect(tint)
    }
}

/** The tab showing (0 Today, 1 Nutrition, 2 Health, 3 Lab) how to change it, and what opens Coach. */
class Tab(val now: Int = 0, val coach: () -> Unit = {}, val pick: (Int) -> Unit = {})
val LocalTab = staticCompositionLocalOf { Tab() }

/** The floating tab pill and the square Coach key. */
@Composable
fun Dock(page: GraphicsLayer, modifier: Modifier) {
    val tab = LocalTab.current
    Row(modifier.fillMaxWidth().aboveNavigation().padding(start = 12.dp, end = 12.dp, bottom = 2.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Row(Modifier.weight(1f).glass(page, CircleShape).border(1.dp, Palette.separator.now, CircleShape).padding(5.dp)) {
            for ((i, item) in listOf(Icon.HOUSE to "Today", Icon.FORK to "Nutrition", Icon.HEART_BOOK to "Health", Icon.BARS to "Lab").withIndex()) {
                val on = i == tab.now
                val tone = if (on) Palette.text else Palette.text2
                Column(Modifier.weight(1f).height(50.dp).tap { tab.pick(i) }.semantics(mergeDescendants = true) { selected = on }, Arrangement.spacedBy(3.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                    Glyph(item.first, 22.dp, tone, if (on) 2.dp else 1.5.dp)
                    W(tr(item.second), 10.0, FontWeight.Medium, tone, lines = 1, shrinkTo = 0.7)
                }
            }
        }
        CoachKey(page) { tab.coach() }
    }
}

/** The square Coach key: on the tabs, and in the corner of the pages without a bar of their own. */
@Composable
fun CoachKey(page: GraphicsLayer, open: () -> Unit) {
    val name = tr("Coach")
    LeftToRight {
        Box(Modifier.size(64.dp).tap(onClick = open).semantics { contentDescription = name }, Alignment.Center) {
            Box(Modifier.size(64.dp).glass(page, RoundedCornerShape(22.dp)), Alignment.Center) { WateenMark(38.dp, gradient = aiBrush) }
            AiRing(22.dp, Modifier.matchParentSize())
        }
    }
}

/** The light round the Coach's keys, with its glow. It runs only while Coach is thinking. */
@Composable
fun AiRing(radius: Dp?, modifier: Modifier, spinning: Boolean = false) {
    val dark = LocalDark.current
    val turn = if (!spinning || LocalStill.current) null else rememberInfiniteTransition(label = "light").animateFloat(0f, 360f, infiniteRepeatable(tween(4500, easing = LinearEasing)), "turn")
    val colors = listOf(hex(0x8A5CFF), hex(0xC04BE0), hex(0xFF5ED9), Color.White.copy(alpha = if (dark) 0.85f else 0.6f), hex(0x8A5CFF).copy(alpha = 0.15f), hex(0x8A5CFF).copy(alpha = 0.05f), hex(0x8A5CFF))
    fun DrawScope.ring(width: Dp, alpha: Float) {
        val shader = SweepGradientShader(center, colors).apply { setLocalMatrix(android.graphics.Matrix().apply { setRotate(turn?.value ?: 0f, center.x, center.y) }) }
        drawRoundRect(ShaderBrush(shader), cornerRadius = CornerRadius(radius?.toPx() ?: (size.height / 2)), alpha = alpha, style = Stroke(width.toPx()))
    }
    LeftToRight { Box(modifier) {
        Canvas(Modifier.matchParentSize().blur(5.dp, BlurredEdgeTreatment.Unbounded)) { ring(5.6.dp, if (dark) 0.55f else 0.35f) }
        Canvas(Modifier.matchParentSize()) { ring(1.4.dp, 1f) }
    } }
}
