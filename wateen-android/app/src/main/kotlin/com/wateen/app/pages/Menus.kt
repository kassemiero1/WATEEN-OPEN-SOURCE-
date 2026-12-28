package com.wateen.app.pages

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import com.wateen.app.design.*
import kotlinx.coroutines.launch

/** One line of a menu; a null [Line] is a divider. */
class Line(val title: String, val icon: Icon? = null, val danger: Boolean = false, val on: Boolean = false, /** Opens another menu in this one's place. */ val stays: Boolean = false, val tap: () -> Unit)

private val menuGround = Tone(0xFBFBFD, 0x2A2D30)

/** The iPhone's small menu, by whatever it is placed in. Titles are already in words. */
@Composable
fun DropMenu(close: () -> Unit, lines: List<Line?>) {
    val edge = with(LocalDensity.current) { 12.dp.roundToPx() }
    val place = remember {
        object : PopupPositionProvider {
            override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
                val centre = anchorBounds.center.x > windowSize.width / 2
                val x = (if (centre) anchorBounds.right - popupContentSize.width else anchorBounds.left).coerceIn(edge, maxOf(edge, windowSize.width - popupContentSize.width - edge))
                val under = anchorBounds.bottom + edge / 2
                val y = if (under + popupContentSize.height < windowSize.height - edge * 3) under else maxOf(edge * 4, anchorBounds.bottom - popupContentSize.height)
                return IntOffset(x, y)
            }
        }
    }
    Popup(place, close, PopupProperties(focusable = true)) {
        val shape = RoundedCornerShape(28.dp)
        Column(Modifier.widthIn(min = 200.dp, max = 300.dp).width(IntrinsicSize.Max).shadow(24.dp, shape).background(menuGround.now, shape).border(0.5.dp, Palette.separator.now, shape).verticalScroll(rememberScrollState()).padding(vertical = 10.dp)) {
            val icons = lines.any { it?.icon != null || it?.on == true }
            for (l in lines) if (l == null) Rule(Modifier.padding(horizontal = 24.dp, vertical = 8.dp)) else
                Row(Modifier.fillMaxWidth().tap { if (!l.stays) close(); l.tap() }.heightIn(min = 42.dp).padding(horizontal = 26.dp, vertical = 8.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                    val color = if (l.danger) Palette.alert else Palette.text
                    if (icons) Box(Modifier.size(20.dp), Alignment.Center) { if (l.on) Glyph(Icon.CHECK, 16.dp, color, 2.4.dp) else l.icon?.let { Glyph(it, 19.dp, color, 1.8.dp) } }
                    W(l.title, 17.0, color = color, modifier = if (l.stays) Modifier.weight(1f) else Modifier); if (l.stays) Glyph(Icon.FORWARD, 13.dp, Palette.text2, 2.dp)
                }
        }
    }
}

/** A list row that slides aside to show Delete, as in the iPhone's lists. */
@Composable
fun SwipeAway(delete: () -> Unit, content: @Composable () -> Unit) {
    val scope = rememberCoroutineScope()
    val wide = with(LocalDensity.current) { 84.dp.toPx() }
    val side = if (isArabic) 1f else -1f
    val slid = remember { Animatable(0f) }
    val word = tr("Delete")
    Box(Modifier.height(IntrinsicSize.Min).semantics { customActions = listOf(CustomAccessibilityAction(word) { delete(); true }) }) {
        if (slid.value > 0.5f) Box(Modifier.align(Alignment.CenterEnd).fillMaxHeight().width(with(LocalDensity.current) { slid.value.toDp() }).background(Palette.alert.now).tap(word) { scope.launch { slid.snapTo(0f) }; delete() }, Alignment.Center) { if (slid.value > wide * 0.7f) W(word, 15.0, FontWeight.Medium, always(0xFFFFFF), lines = 1) }
        Box(Modifier.graphicsLayer { translationX = side * slid.value }.draggable(rememberDraggableState { d -> scope.launch { slid.snapTo((slid.value + side * d).coerceIn(0f, wide * 1.2f)) } }, Orientation.Horizontal,
            onDragStopped = { slid.animateTo(if (slid.value > wide / 2) wide else 0f, spring(1f, 500f)) })) { content() }
    }
}
