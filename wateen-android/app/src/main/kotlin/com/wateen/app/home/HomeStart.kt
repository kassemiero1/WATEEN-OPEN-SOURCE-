package com.wateen.app.home

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.shared.health.InsightCard
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.abs
import kotlinx.coroutines.launch

val aiColors = listOf(hex(0xFF5ED9), hex(0xC04BE0), hex(0x8A5CFF))
val aiBrush = Brush.linearGradient(aiColors)

/** The first days' cards. */
@Composable
fun GetStarted(paired: Boolean, actions: HomeActions, modifier: Modifier) = Column(modifier, Arrangement.spacedBy(12.dp)) {
    SectionTitle(tr("Get Started"), Modifier) { Box(Modifier.size(36.dp).tap(tr("Hide Get Started"), onClick = actions.hideGetStarted), Alignment.Center) { Glyph(Icon.CLOSE, 15.dp, weight = 1.8.dp) } }
    if (!paired) StartCard("Pair your band", "Wear it day and night. Sleep, Recovery and Strain come from its heart rate.", "Pair band", true, actions.openBand)
    StartCard("Ready to get moving?", "Start an activity and see its Strain build from your heart rate.", "Start activity", paired) {}
    StartCard("Unlock new potential", "Bring in your Apple Health or WHOOP history so Wateen knows you sooner.", "Explore integrations", false) {}
}

@Composable
private fun StartCard(title: String, text: String, link: String, outlined: Boolean, open: () -> Unit) =
    Column(Modifier.fillMaxWidth().tap(onClick = open).card().then(if (outlined) Modifier.border(1.5.dp, aiBrush, RoundedCornerShape(12.dp)) else Modifier).padding(20.dp), Arrangement.spacedBy(8.dp)) {
        W(tr(title), 17.0, FontWeight.SemiBold)
        W(tr(text), 15.0, color = Palette.text2, lineSpacing = 2.0)
        Row(Modifier.padding(top = 6.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Caps(tr(link), 12.0, Palette.ai); Glyph(Icon.ARROW, 14.dp, Palette.ai, 2.dp) }
    }

/** "Go to a day": a month at a time, back to the first day with anything saved. */
@Composable
fun DayCalendar(shown: Moment, first: Moment, today: Moment, pick: (Moment) -> Unit, close: () -> Unit) {
    val cal = remember { Cal() }
    Sheet(close) {
        Column {
            Box(Modifier.fillMaxWidth().height(60.dp)) {
                Box(Modifier.align(Alignment.CenterStart).tap(onClick = close).padding(8.dp)) { W(tr("Close"), 16.0, FontWeight.Medium, Palette.brand) }
                W(tr("Go to a day"), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center))
                if (!cal.sameDay(shown, today)) Box(Modifier.align(Alignment.CenterEnd).tap { pick(today) }.padding(8.dp)) { W(tr("Today"), 16.0, FontWeight.SemiBold, Palette.brand) }
            }
            MonthGrid(shown, first, today, pick = pick)
        }
    }
}

/** A month to pick a day in, as the iPhone's own calendar. */
@Composable
fun MonthGrid(shown: Moment, first: Moment, today: Moment, tint: Tone = Palette.brand, pick: (Moment) -> Unit) = Column {
    val cal = remember { Cal() }
    val arabic = isArabic
    var month by remember { mutableStateOf(cal.addingDays(shown, 1 - dayNumber(shown).toInt())) }
    val lead = cal.weekday(month) - 1
    val next = cal.addingDays(month, 32).let { cal.addingDays(it, 1 - dayNumber(it).toInt()) }
    val count = cal.daysBetween(month, next)
    Row(Modifier.fillMaxWidth().height(44.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        W(monthYear(month, arabic), 17.0, FontWeight.SemiBold, modifier = Modifier.weight(1f))
        for ((icon, label, to) in listOf(Triple(Icon.BACK, "Previous month", cal.addingDays(month, -1).let { cal.addingDays(it, 1 - dayNumber(it).toInt()) }), Triple(Icon.FORWARD, "Next month", next))) {
            val on = if (icon == Icon.BACK) month > first else next <= today
            Box(Modifier.size(44.dp).tap(tr(label), on) { month = to }, Alignment.Center) { Glyph(icon, 17.dp, if (on) tint else Palette.text3, 2.dp) }
        }
    }
    Row { for (d in 0..6) Box(Modifier.weight(1f).height(26.dp), Alignment.Center) { val day = cal.addingDays(month, d - lead); W(weekday(day, arabic, true).let { if (arabic) it else it.uppercase() }, if (arabic) 11.0 else 12.0, FontWeight.SemiBold, Palette.text3, lines = 1, shrinkTo = 0.7) } }
    for (week in 0..5) Row(Modifier.height(44.dp)) {
        for (d in 0..6) {
            val n = week * 7 + d - lead
            val day = cal.addingDays(month, n)
            val on = n in 0 until count && day >= cal.startOfDay(first) && day <= today
            val chosen = n in 0 until count && cal.sameDay(day, shown)
            val name = dayTitle(day, arabic)
            Box(Modifier.weight(1f).height(44.dp), Alignment.Center) {
                if (n in 0 until count) Box(Modifier.size(42.dp).tap(name, on) { pick(day) }.background(if (chosen) tint.now.copy(alpha = 0.16f) else Color.Transparent, CircleShape), Alignment.Center) {
                    W("${n + 1}", 19.0, if (chosen) FontWeight.SemiBold else FontWeight.Normal, if (chosen || cal.sameDay(day, today)) tint else if (on) Palette.text else Palette.text3)
                }
            }
        }
    }
}
