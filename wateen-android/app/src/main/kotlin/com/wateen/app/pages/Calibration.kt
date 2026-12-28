package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.aiBrush
import com.wateen.shared.health.SleepNight

// What unlocks after how many nights with the band (CalibrationView.swift).

private class Milestone(val nights: Int, val title: String, val detail: String, val icon: Icon, val link: String?, val place: String)
private val milestones = listOf(
    Milestone(1, "Sleep stages and sleep score", "From your first night.", Icon.MOON, "View sleep", "sleep"),
    Milestone(3, "Recovery, stress and strain target", "Your baseline HRV and resting heart rate.", Icon.HEART, "View recovery", "recovery"),
    Milestone(3, "Sleep regularity", "Bed and wake times compared with earlier nights.", Icon.CLOCK, "View sleep", "sleep"),
    Milestone(7, "VO2 max estimate", "A rough fitness estimate from your heart rates.", Icon.LUNGS, "View health monitor", "vitals"),
    Milestone(7, "Vitals ranges and highlights", "Your normal range for each vital.", Icon.PULSE, "View health monitor", "vitals"),
    Milestone(14, "Journal patterns", "Links between your habits and your nights.", Icon.BOOK, null, ""),
    Milestone(21, "Wateen Age", "How old your habits make your body look.", Icon.INFINITY, "View Wateen Age", "age"),
    Milestone(21, "Pace of aging", "Whether your Wateen Age is speeding up or slowing down.", Icon.GAUGE, "View Wateen Age", "age"),
)

/** Nights Wateen has measured with good data. */
fun List<SleepNight>.calibrating() = count { !it.isImported && !it.lowQuality }

private val purple = always(0xC060E0)
private val unlit = Tone(0x000000, 0xFFFFFF, 0.12f, 0.18f)

/** The Health tab's way in: one countdown, to the next thing that unlocks. */
@Composable
fun CalibrationCard(nights: Int, tap: () -> Unit) = Row(Modifier.fillMaxWidth().tap(onClick = tap).card().padding(16.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
    val next = milestones.firstOrNull { it.nights > nights }
    val goal = next?.nights ?: milestones.last().nights
    val track = Palette.track.now
    Box(Modifier.size(54.dp), Alignment.Center) {
        LeftToRight { Canvas(Modifier.size(48.dp)) {
            drawCircle(track, style = Stroke(6.dp.toPx()))
            drawArc(aiBrush, -90f, 360 * maxOf(0.006f, minOf(1f, nights / goal.toFloat())), false, style = Stroke(6.dp.toPx(), cap = StrokeCap.Round))
        } }
        W("${minOf(nights, goal)}", 15.0, FontWeight.Bold, lines = 1)
    }
    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
        W(tr("Getting to know you"), 17.0, FontWeight.SemiBold)
        W(if (next == null) tr("Fully calibrated.") else tr("%lld of %lld nights to %@.", minOf(nights, goal), goal, tr(next.title)), 12.0, color = Palette.text2)
    }
    Glyph(Icon.FORWARD, 12.dp, Palette.text3, 2.dp)
}

@Composable
fun CalibrationPage(nights: Int) = if (com.wateen.app.settings.LocalChoices.current.newDesign) NewCalibration(nights) else OldCalibration(nights)

// The new design: how far you are, then one line from the first night to the last.
@Composable
private fun NewCalibration(nights: Int) = InnerPage("Calibration timeline") {
    val next = milestones.firstOrNull { it.nights > nights }
    val goal = next?.nights ?: milestones.last().nights
    val done = minOf(nights, goal)
    val about = tr("%lld of %lld nights logged", done, goal)
    Box(Modifier.fillMaxWidth().ringGlow(purple).padding(top = 14.dp).clearAndSetSemantics { contentDescription = about }, Alignment.Center) {
        Dial(done / goal.toDouble(), purple, 196.dp, 14.dp) { Column(horizontalAlignment = Alignment.CenterHorizontally) { W("$nights", 58.0, FontWeight.Bold, face = Face.NUMBER, lines = 1); Caps(tr("Nights logged"), 11.5, Palette.text2) } }
    }
    if (next == null) Says(tr("Fully calibrated."), null) else Says(tr("Next: %@", tr(next.title)), leftText(next.nights - nights))
    Column(Modifier.padding(top = 26.dp).fillMaxWidth().card(18.dp).padding(horizontal = 16.dp, vertical = 18.dp)) { milestones.forEachIndexed { i, m -> Step(m, nights, m === next, i == milestones.lastIndex) } }
    W(tr("Every night counts. Wear the band to sleep: Wateen compares you only with yourself, so it needs a few nights to learn your normal."), 15.0, color = Palette.body, modifier = Modifier.padding(top = 20.dp).padding(horizontal = 4.dp))
    W(tr("Nights imported from Whoop don't count here: they help baselines, but Wateen learns your band's signals from its own nights."), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 12.dp).padding(horizontal = 4.dp))
}
@Composable private fun leftText(left: Int) = if (left == 1) tr("1 more night to unlock") else tr("%lld more nights to unlock", left)

@Composable
private fun Step(m: Milestone, nights: Int, next: Boolean, last: Boolean) {
    val go = LocalGo.current
    val done = nights >= m.nights
    Row((if (done && m.link != null) Modifier.tap(tr(m.link)) { go(m.place) } else Modifier).fillMaxWidth().height(IntrinsicSize.Min).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(14.dp)) {
        Column(Modifier.width(40.dp).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.size(40.dp).background(if (done) purple.now else Color.Transparent, CircleShape).then(if (done) Modifier else Modifier.border(1.5.dp, if (next) purple.now else unlit.now, CircleShape)), Alignment.Center) { Glyph(m.icon, 20.dp, if (done) always(0xFFFFFF) else if (next) purple else Palette.text2, 1.8.dp) }
            if (!last) Box(Modifier.width(2.dp).weight(1f).background(if (done && !next) purple.now.copy(alpha = 0.55f) else unlit.now))
        }
        Column(Modifier.weight(1f).padding(bottom = if (last) 0.dp else 26.dp), Arrangement.spacedBy(3.dp)) {
            Caps(tr("Night %lld", m.nights), 11.0, if (done || next) purple else Palette.text2, lines = 1)
            W(tr(m.title), 17.0, FontWeight.SemiBold, if (done || next) Palette.text else Palette.text2)
            W(if (done) tr(m.detail) else leftText(m.nights - nights), 14.0, color = Palette.text2)
            if (next) Box(Modifier.padding(top = 7.dp).fillMaxWidth().height(6.dp).background(Palette.track.now, CircleShape)) { Box(Modifier.fillMaxWidth(maxOf(0.03f, nights / m.nights.toFloat())).fillMaxHeight().background(purple.now, CircleShape)) }
        }
        if (done && m.link != null) Glyph(Icon.FORWARD, 12.dp, Palette.text3, 2.dp, Modifier.padding(top = 14.dp))
    }
}

@Composable
private fun OldCalibration(nights: Int) = InnerPage("Calibration timeline", side = 20.dp, behind = {
    Box(Modifier.fillMaxWidth().height(420.dp).background(Brush.verticalGradient(Tone(0xEADCF2, 0x4A2A5E).now.let { listOf(it, it.copy(alpha = 0f)) })))
}, titleView = { Caps(tr("Calibration timeline"), 15.0, lines = 1) }) {
    Row(Modifier.padding(top = 10.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(12.dp)) {
            W(tr("Unlock key milestones"), 28.0, FontWeight.SemiBold)
            Para("Every night counts. Wear the band to sleep: Wateen compares you only with yourself, so it needs a few nights to learn your normal.")
        }
        NightsRing(minOf(nights, 7), 7)
    }
    BigHeading24("Your key milestones")
    Column(Modifier.padding(top = 18.dp), Arrangement.spacedBy(14.dp)) { for (m in milestones) if (m.nights <= 7) MilestoneRow(m, nights) }
    BigHeading24("Beyond the first 7 days")
    Column(Modifier.padding(top = 18.dp), Arrangement.spacedBy(14.dp)) { for (m in milestones) if (m.nights > 7) MilestoneRow(m, nights) }
    W(tr("Nights imported from Whoop don't count here: they help baselines, but Wateen learns your band's signals from its own nights."), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 24.dp))
}
@Composable private fun BigHeading24(text: String) = W(tr(text), 24.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 44.dp))

@Composable
private fun NightsRing(done: Int, total: Int) {
    val about = tr("%lld of %lld nights logged", done, total)
    val on = purple.now; val off = unlit.now
    Box(Modifier.size(118.dp).clearAndSetSemantics { contentDescription = about }, Alignment.Center) {
        LeftToRight { Canvas(Modifier.fillMaxSize()) { for (i in 0 until total) drawArc(if (i < done) on else off, -90 + 360f * i / total + 6.5f, 360f / total - 13f, false, Offset.Zero, Size(size.width, size.height), style = Stroke(8.dp.toPx(), cap = StrokeCap.Round)) } }
        Column(Modifier.widthIn(max = 80.dp), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) { LeftToRight { W("$done/$total", 26.0, FontWeight.Bold, lines = 1) }; Caps(tr("Nights logged"), 9.5, Palette.text2, align = TextAlign.Center) }
    }
}

@Composable
private fun MilestoneRow(m: Milestone, nights: Int) {
    val done = nights >= m.nights
    val go = LocalGo.current
    val left = m.nights - nights
    Row((if (done) Modifier.card(18.dp) else Modifier.border(1.dp, unlit.now, RoundedCornerShape(18.dp))).fillMaxWidth().padding(18.dp), Arrangement.spacedBy(16.dp)) {
        Box(Modifier.size(52.dp).background(Tone(0xF1E6F7, 0x2E2438).now, RoundedCornerShape(14.dp)), Alignment.Center) { Glyph(m.icon, 27.dp, if (done) purple else Palette.text2, 2.dp) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp)) {
            W(tr(m.title), 17.0, FontWeight.SemiBold)
            if (done) {
                Para(m.detail)
                if (m.link != null) Row(Modifier.heightIn(min = 36.dp).padding(top = 4.dp).tap { go(m.place) }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Caps(tr(m.link), 12.5, purple); Glyph(Icon.ARROW, 14.dp, purple, 2.dp) }
            } else {
                W(if (left == 1) tr("1 more night to unlock") else tr("%lld more nights to unlock", left), 15.0, color = Palette.text2)
                if (m.nights <= 7) Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(5.dp)) { for (i in 0 until m.nights) Box(Modifier.weight(1f).height(5.dp).background(if (i < nights) purple.now else Palette.raised.now, CircleShape)) }
                else Box(Modifier.padding(top = 4.dp).fillMaxWidth().height(5.dp).background(Palette.raised.now, CircleShape)) { Box(Modifier.fillMaxWidth(minOf(1f, nights / m.nights.toFloat())).fillMaxHeight().background(purple.now, CircleShape)) }
            }
        }
    }
}
