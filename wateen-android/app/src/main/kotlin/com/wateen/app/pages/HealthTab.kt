package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.wateen.app.age.*
import com.wateen.app.band.BandState
import com.wateen.app.band.Phase
import com.wateen.app.design.*
import com.wateen.app.home.StressCard
import com.wateen.app.home.StressChart
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.minuteText
import com.wateen.shared.age.Healthspan
import com.wateen.shared.age.WateenAge
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt

// The Health tab (HealthViews.swift): Wateen Age, labs, the monitors, then a row for every band page.

private val plum = always(0xC85BE0)

@Composable
fun HealthTab(t: Today?, band: BandState, now: Moment, stress: StressSource? = null) {
    val go = LocalGo.current
    val choices = LocalChoices.current
    val age = LocalAge.current
    val glow = Tone(0xD8B4F2, 0x6E2FA8, 0.5f, 0.45f).now
    var info by remember { mutableStateOf(false) }
    if (info) FullSheet { MetricSheet("limits") { info = false } }
    TabPage("Health", trailing = { BarButton(Icon.INFO, tr("About %@", tr("Limits"))) { info = true } }, behind = {
        // The purple light goes once your age is in.
        if (choices.newDesign) CornerGround(Grounds.health, true) else if (age?.age == null && !choices.ageHidden) Box(Modifier.fillMaxWidth().height(500.dp).drawBehind { drawRect(Brush.radialGradient(listOf(glow, glow.copy(alpha = 0f)), Offset(size.width / 2, 180.dp.toPx()), 300.dp.toPx())) })
    }) {
        val left = t?.nightsLeft ?: 3
        val vitals = remember(t) { Vital.Kind.entries.map { Vital.of(it, t?.nights.orEmpty(), now, Cal()) } }
        if (choices.newDesign) NewHealthTop(t, vitals, left, now, stress) else {
            if (!choices.ageHidden) AgeHero(age)
            LabsCard { go("labs") }
            MonitorCard(vitals, t, left) { go("vitals") }
            Box(Modifier.tap { go("stress") }) { StressCard(StressChart(t?.stress?.points.orEmpty(), now), left) }
        }
        Caps(tr("More from Wateen"), 13.0, Palette.text2, Modifier.padding(top = 10.dp))
        RecoveryCard(t, left) { go("recovery") }
        val nights = t?.nights.orEmpty().calibrating()
        if (nights < 21) CalibrationCard(nights) { go("calibration") }
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            HealthRow("Sleep", "Stages, need and 7-night trend", Icon.MOON, Palette.sleep, t?.night?.let { lasting(it.asleepMinutes) }) { go("sleep") }
            HealthRow("Strain", "Day strain, heart-rate zones and activities", Icon.FLAME, Palette.activity, t?.strain?.let { decimal(it.strain) }) { go("strain") }
            HealthRow("Stress", "Your body's stress today, and breathing sessions", Icon.WAVE, Palette.hrv, t?.stress?.latest?.value?.let { decimal(it) }) { go("stress") }
            HealthRow("Vitals", "Heart, breathing and temperature against your normal", Icon.PULSE, Palette.heartRate, t?.night?.restingHR?.let { bpm(it) }) { go("vitals") }
            HealthRow("Trends", "Every metric by week, month or 6 months", Icon.CHART, Palette.ai, "") { go("trends") }
            HealthRow("Alarm", "Band vibration, iPhone alarm, breathing check", Icon.ALARM, Palette.sleep, if (choices.alarmOn || choices.phoneAlarmOn) minuteText(choices.wakeBy(now)) else tr("Off"), quiet = true) { go("alarm") }
        }
        val who = com.wateen.app.settings.LocalProfile.current
        if (who.woman && who.cycle) { com.wateen.app.cycle.CycleCard(now); HealthRow("Cycle calendar", "Phases, symptoms and settings", Icon.CALENDAR, Palette.sleep, "") { go("cycle") } }
        val v = age?.vo2
        if (!choices.ageHidden && v != null) FitnessSummary(v, age.profile) { go("age") }
        BandRow(band, now) { go("device") }
    }
}

/** The orb with your age in it, then Pace of Aging and the way in. Purple until there's enough data; grey until you've opened it once. */
@Composable
private fun AgeHero(h: Healthspan?) = Column(horizontalAlignment = Alignment.CenterHorizontally) {
    val go = LocalGo.current
    val open = LocalChoices.current.ageRevealed
    val r = h?.age
    Box(Modifier.fillMaxWidth(), Alignment.Center) {
        AgeOrb(236.dp, if (r == null) OrbLook.locked else if (open) OrbLook.of(r.gap) else OrbLook.hidden, if (open) r?.pace ?: 1.0 else 1.0, touchable = true) {
            if (r == null) Glyph(Icon.LOCK, 30.dp, always(0xFFFFFF, 0.85f)) else if (open) AgeWords(r, 40.0)
        }
    }
    Column(Modifier.padding(top = 8.dp).fillMaxWidth().tap { go("age") }.card(20.dp).padding(20.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(14.dp)) {
        @Composable fun button(words: String, fill: Color, ink: Tone) = Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).background(fill, RoundedCornerShape(12.dp)), Alignment.Center) { Caps(tr(words), 13.0, ink) }
        if (r != null && open) { PaceGauge(r.pace, r.days); button("Go to Wateen Age", Palette.text.now.copy(alpha = 0.08f), Palette.text) }
        else if (r != null) { W(tr("Ready to view your Wateen Age?"), 20.0, FontWeight.SemiBold); W(tr("See how your habits are shaping your long-term health."), 15.0, color = Palette.body); button("Reveal Wateen Age", hex(0x19EC8A), always(0x000000)) }
        else {
            val days = h?.averages?.days ?: 0
            Caps(tr("Unlock Wateen Age"), 15.0)
            W(tr("%lld more days to unlock your Wateen Age.", maxOf(0, WateenAge.MIN_DAYS - days)), 15.0, color = Palette.body)
            Box(Modifier.fillMaxWidth().height(6.dp).background(Palette.raised.now, CircleShape)) { Box(Modifier.fillMaxWidth(minOf(1f, days / WateenAge.MIN_DAYS.toFloat())).fillMaxHeight().background(plum.now, CircleShape)) }
        }
    }
}

@Composable
private fun LabsCard(tap: () -> Unit) = Row(Modifier.fillMaxWidth().tap(onClick = tap).card(20.dp).drawBehind {
    val x = if (layoutDirection == LayoutDirection.Rtl) 0f else size.width
    drawRect(Brush.radialGradient(listOf(hex(0x3A7A5C).copy(alpha = 0.55f), Color.Transparent), Offset(x, 0f), 260.dp.toPx()))
}.padding(22.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp)) {
    Column(Modifier.weight(1f), Arrangement.spacedBy(14.dp)) {
        Caps(tr("Lab results"), 14.0)
        W(tr("Add blood tests from a photo or PDF and see them with your lab's ranges, next to your band data."), 15.0, color = Palette.body)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { Caps(tr("Get started"), 13.0, always(0x6FA8FF)); Glyph(Icon.ARROW, 15.dp, always(0x6FA8FF), 2.dp) }
    }
    Column(horizontalAlignment = Alignment.CenterHorizontally) { Glyph(Icon.FORWARD, 14.dp, Palette.text2, 1.9.dp); Glyph(Icon.TUBES, 50.dp, always(0x5DE0A0), modifier = Modifier.padding(top = 14.dp)) }
}

private val statusWords = mapOf(Vital.Status.IN_RANGE to "Within range", Vital.Status.NEAR to "Near your range", Vital.Status.ABOVE to "Above your range", Vital.Status.BELOW to "Below your range", Vital.Status.CALIBRATING to "Calibrating", Vital.Status.NONE to "No reading yet")

/** Each reading with a status square: green unless last night sat on the worse side of your range. */
@Composable
private fun MonitorCard(vitals: List<Vital>, t: Today?, left: Int, tap: () -> Unit) = Column(Modifier.fillMaxWidth().tap(onClick = tap).card(20.dp).padding(22.dp), Arrangement.spacedBy(22.dp)) {
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { Caps(tr("Health monitor"), 14.0); Glyph(Icon.FORWARD, 14.dp, Palette.text2, 1.9.dp) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        for ((i, k) in listOf(Vital.Kind.BREATHING, Vital.Kind.RESTING_HR, Vital.Kind.HRV, Vital.Kind.SKIN_TEMP).withIndex()) {
            val v = vitals.first { it.kind == k }
            if (i > 0) Box(Modifier.size(1.dp, 96.dp).background(Palette.separator.now))
            val (icon, name) = when (k) { Vital.Kind.BREATHING -> Icon.LUNGS to "Resp"; Vital.Kind.RESTING_HR -> Icon.HEART_LINE to "RHR"; Vital.Kind.HRV -> Icon.PULSE to "HRV"; Vital.Kind.SKIN_TEMP -> Icon.THERMOMETER to "Temp" }
            val label = tr(name); val state = tr(statusWords.getValue(v.status))
            Column(Modifier.weight(1f).clearAndSetSemantics { contentDescription = label; stateDescription = state }, Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
                Glyph(icon, 27.dp, Palette.text2, 1.3.dp)
                Caps(label, 12.5, lines = 1, shrinkTo = 0.7)
                Box(Modifier.size(26.dp).background(Tone(0xE2E5E8, 0x45494D).now, RoundedCornerShape(6.dp)), Alignment.Center) {
                    val tone = when (v.status) { Vital.Status.IN_RANGE, Vital.Status.NEAR -> Palette.recoveryHigh; Vital.Status.ABOVE, Vital.Status.BELOW -> if (v.concern) Palette.caution else Palette.recoveryHigh; else -> Palette.text2 }
                    Box(Modifier.size(9.dp).background(tone.now, CircleShape))
                }
            }
        }
    }
    if (left > 0) Column(Modifier.fillMaxWidth().background(Color.Black.copy(alpha = 0.25f), RoundedCornerShape(16.dp)).padding(18.dp), Arrangement.spacedBy(14.dp)) {
        W(if (left == 1) tr("Wear the band to sleep for 1 more night to unlock.") else tr("Wear the band to sleep for %lld more nights to unlock.", left), 16.0)
        val had = t?.baseline?.nights ?: 0
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) { for (i in 0 until minOf(14, left + had)) Box(Modifier.weight(1f).height(5.dp).background(if (i < had) plum.now else Palette.raised.now, CircleShape)) }
    }
}

@Composable
private fun RecoveryCard(t: Today?, left: Int, tap: () -> Unit) = Column(Modifier.fillMaxWidth().tap(onClick = tap).card().padding(16.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp)) {
    val r = t?.recovery
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { CardTitle("Recovery", Icon.HEART, Palette.recoveryHigh); Glyph(Icon.FORWARD, 12.dp, Palette.text3, 2.dp) }
    Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
        val track = Palette.track.now; val from = Palette.recoveryHigh.now; val to = Palette.mint.now
        Box(Modifier.size(80.dp), Alignment.Center) {
            LeftToRight { Canvas(Modifier.size(72.dp)) {
                drawCircle(track, style = Stroke(8.dp.toPx()))
                if (r != null) drawArc(Brush.sweepGradient(listOf(from, to, from)), -90f, 3.6f * r.score, false, Offset.Zero, Size(size.width, size.height), style = Stroke(8.dp.toPx(), cap = StrokeCap.Round))
            } }
            W(r?.let { "${it.score}" } ?: "—", 22.0, FontWeight.Bold, if (r == null) Palette.text3 else Palette.text, lines = 1)
        }
        Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
            if (r != null) ClaimChip(Claim.ESTIMATE)
            val note = if (r != null) tr(if (r.hrvZ >= 0) "HRV is above your baseline." else "HRV is below your baseline.") + " " + tr(if (r.rhrZ <= 0) "Resting heart rate is at or below it." else "Resting heart rate is above it.") + " " + tr("From %lld nights.", t.baseline.nights)
            else if (t?.night != null) if (left == 0) tr("Last night didn't have enough heart-rate data for a score.") else if (left == 1) tr("Learning your baseline: 1 more night before your first score.") else tr("Learning your baseline: %lld more nights before your first score.", left)
            else tr("Your recovery score needs a few nights with the band to learn your baseline HRV and resting heart rate.")
            W(note, 13.0, color = Palette.text2)
        }
    }
}

/** A row for one of the band's pages. No [value]: "No data yet". */
@Composable
private fun HealthRow(title: String, detail: String, icon: Icon, color: Tone, value: String?, quiet: Boolean = false, tap: () -> Unit) =
    Row(Modifier.fillMaxWidth().tap(onClick = tap).card().padding(16.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        IconTile(icon, color)
        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(tr(title), 17.0, FontWeight.SemiBold); W(tr(detail), 12.0, color = Palette.text2) }
        if (value == null) W(tr("No data yet"), 12.0, color = Palette.text3, lines = 1) else if (value != "") W(value, 15.0, FontWeight.SemiBold, if (quiet) Palette.text3 else Palette.text, lines = 1)
        Glyph(Icon.FORWARD, 12.dp, Palette.text3, 2.dp)
    }

/** The band's state in two lines; opens its page. */
@Composable
private fun BandRow(s: BandState, now: Moment, tap: () -> Unit) {
    val on = s.phase == Phase.Connected
    val sync = s.band.lastSync?.let { ago(it, now, isArabic) }
    Row(Modifier.fillMaxWidth().tap(onClick = tap).background(Palette.raised.now, RoundedCornerShape(12.dp)).padding(16.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).background((if (on) Palette.recoveryHigh else if (s.phase == Phase.Connecting || s.phase == Phase.Scanning) Palette.caution else Palette.text3).now, CircleShape))
        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
            W(if (!s.paired) tr("Whoop 5.0 · not paired") else if (on) tr("Whoop 5.0 · connected") + (s.band.battery?.let { " · ${it.roundedInt()}%" } ?: "") else tr(if (s.phase == Phase.Connecting) "Whoop 5.0 · waiting for the band" else "Whoop 5.0 · not connected"), 15.0, FontWeight.SemiBold)
            W(if (!s.paired) tr("Tap to pair your band.") else s.band.bpm?.let { b -> tr("Live %lld bpm", b) + (sync?.let { " · " + tr("synced %@", it) } ?: "") } ?: sync?.let { tr("Last sync %@", it) } ?: tr("Not synced yet"), 13.0, color = Palette.text2)
        }
        Glyph(Icon.FORWARD, 12.dp, Palette.text3, 2.dp)
    }
}
