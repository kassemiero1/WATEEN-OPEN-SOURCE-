package com.wateen.app.home

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.wateen.app.design.*
import com.wateen.app.pages.FixedSheet
import com.wateen.app.pages.Rule
import com.wateen.app.settings.LocalChoices
import kotlin.math.roundToInt

private val rowHigh = 52.dp

/** Customize dashboard: reorder, remove, add, save (Dashboard.swift). */
@Composable
fun CustomizeDashboard(close: () -> Unit) = FixedSheet(close) {
    val c = LocalChoices.current
    var chosen by remember { mutableStateOf(c.board) }
    var held by remember { mutableStateOf<DashMetric?>(null) }; var moved by remember { mutableFloatStateOf(0f) }
    val high = with(LocalDensity.current) { rowHigh.toPx() }
    fun shift(m: DashMetric, by: Int): Boolean {
        val i = chosen.indexOf(m); val j = i + by
        if (i < 0 || j !in chosen.indices) return false
        chosen = chosen.toMutableList().apply { add(j, removeAt(i)) }
        return true
    }
    Box(Modifier.fillMaxWidth().padding(top = 18.dp).height(44.dp).padding(horizontal = 16.dp)) {
        Box(Modifier.align(Alignment.CenterStart).tap(onClick = close).heightIn(min = 44.dp), Alignment.Center) { W(tr("Cancel"), 17.0) }
        W(tr("Customize dashboard"), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center).semantics { heading() }, lines = 1)
    }
    Box(Modifier.weight(1f)) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(top = 12.dp)) {
            if (chosen.isNotEmpty()) Column(Modifier.fillMaxWidth().background(Palette.card.now, androidx.compose.foundation.shape.RoundedCornerShape(26.dp))) {
                chosen.forEachIndexed { i, m -> key(m) {
                    val up = tr("Move up"); val down = tr("Move down"); val reorder = tr("Reorder %@", tr(m.title))
                    Box(Modifier.zIndex(if (held == m) 1f else 0f).graphicsLayer { if (held == m) translationY = moved }.then(if (held == m) Modifier.background(Palette.raised.now) else Modifier)) {
                        Row(Modifier.fillMaxWidth().height(rowHigh).padding(horizontal = 16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                            Box(Modifier.size(22.dp).tap(tr("Remove %@", tr(m.title))) { chosen = chosen - m }.background(Palette.recoveryLow.now, CircleShape), Alignment.Center) { Box(Modifier.size(11.dp, 2.5.dp).background(Color.White, CircleShape)) }
                            Name(m, Modifier.weight(1f))
                            if (m.chart) Glyph(Icon.CHART, 15.dp, Palette.text3)
                            Box(Modifier.size(44.dp, rowHigh).offset(x = 8.dp).semantics { contentDescription = reorder; customActions = listOf(CustomAccessibilityAction(up) { shift(m, -1) }, CustomAccessibilityAction(down) { shift(m, 1) }) }.pointerInput(m) {
                                detectVerticalDragGestures(onDragStart = { held = m; moved = 0f }, onDragEnd = { held = null; moved = 0f }, onDragCancel = { held = null; moved = 0f }) { change, y ->
                                    change.consume(); moved += y
                                    val by = (moved / high).roundToInt()
                                    if (by != 0 && shift(m, if (by > 0) 1 else -1)) moved -= high * if (by > 0) 1 else -1
                                }
                            }, Alignment.Center) { Glyph(Icon.HANDLE, 20.dp, Palette.text3, 1.6.dp) }
                        }
                        if (i > 0) Rule(Modifier.padding(start = 50.dp))
                    }
                } }
            }
            val rest = DashMetric.entries - chosen.toSet()
            if (rest.isNotEmpty()) {
                Caps(tr("Add to my dashboard"), 11.0, Palette.text2, Modifier.padding(start = 16.dp, top = 28.dp, bottom = 10.dp).semantics { heading() }, spread = 0.12)
                Column(Modifier.fillMaxWidth().background(Palette.card.now, androidx.compose.foundation.shape.RoundedCornerShape(26.dp))) {
                    rest.forEachIndexed { i, m -> Box {
                        Row(Modifier.fillMaxWidth().tap(tr("Add %@", tr(m.title))) { chosen = chosen + m }.height(rowHigh).padding(horizontal = 16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                            Name(m, Modifier.weight(1f)); Glyph(Icon.PLUS_CIRCLE, 25.dp, Palette.text2, 1.6.dp)
                        }
                        if (i > 0) Rule(Modifier.padding(start = 52.dp))
                    } }
                }
            }
            Spacer(Modifier.aboveNavigation().height(80.dp))
        }
        Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().background(Brush.verticalGradient(0f to Color.Transparent, 0.5f to Palette.pageBottom.now)).aboveNavigation().padding(horizontal = 18.dp).padding(bottom = 8.dp)) {
            Box(Modifier.fillMaxWidth().height(44.dp).tap { c.dashboard = chosen.joinToString(",") { it.key }; close() }.border(2.dp, Palette.activity.now, CircleShape), Alignment.Center) { Caps(tr("Save"), 13.0, spread = 0.12) }
        }
    }
}

@Composable
private fun Name(m: DashMetric, modifier: Modifier) = Row(modifier, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
    Box(Modifier.width(24.dp), Alignment.Center) { Glyph(m.icon, 20.dp, Palette.text2, 1.4.dp) }
    Caps(tr(m.title), 12.0, spread = 0.12, lines = 1, shrinkTo = 0.7)
}
