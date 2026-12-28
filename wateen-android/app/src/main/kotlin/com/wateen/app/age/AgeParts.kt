package com.wateen.app.age

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitHorizontalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.LocalLayoutDirection
import com.wateen.app.design.*
import com.wateen.app.pages.*
import com.wateen.app.settings.StepLine
import com.wateen.shared.age.*
import com.wateen.shared.time.Moment
import kotlin.math.roundToInt

// The rest of the Wateen Age page (WateenAgeViews.swift): what-if sliders, VO2 max, the explanation.

/** The iPhone's slider: a thin line and a white pill. */
@Composable
fun Slide(value: Double, range: ClosedFloatingPointRange<Double>, step: Double, label: String, change: (Double) -> Unit) {
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val put by rememberUpdatedState(change)
    val span = range.endInclusive - range.start
    fun snap(share: Float) = (range.start + ((share.coerceIn(0f, 1f) * span) / step).roundToInt() * step).coerceIn(range.start, range.endInclusive)
    BoxWithConstraints(Modifier.fillMaxWidth().height(34.dp).semantics { contentDescription = label; progressBarRangeInfo = ProgressBarRangeInfo(value.toFloat(), range.start.toFloat()..range.endInclusive.toFloat()); setProgress { put(snap(((it - range.start) / span).toFloat())); true } }
        .pointerInput(range, rtl) {
            awaitEachGesture {
                val down = awaitFirstDown()
                val knob = 38.dp.toPx()
                fun at(x: Float) = ((x - knob / 2) / (size.width - knob)).let { if (rtl) 1 - it else it }
                val slid = awaitHorizontalTouchSlopOrCancellation(down.id) { c, _ -> c.consume(); put(snap(at(c.position.x))) }
                if (slid != null) horizontalDrag(slid.id) { it.consume(); put(snap(at(it.position.x))) }
                else if (currentEvent.changes.all { !it.pressed && !it.isConsumed }) put(snap(at(down.position.x)))
            }
        }, Alignment.CenterStart) {
        val share = ((value - range.start) / span).coerceIn(0.0, 1.0).toFloat()
        val x = (maxWidth - 38.dp) * share
        Box(Modifier.fillMaxWidth().height(6.dp).background(Tone(0x787880, 0x787880, 0.2f, 0.36f).now, CircleShape))
        Box(Modifier.width(x + 19.dp).height(6.dp).background(Palette.brand.now, CircleShape))
        Box(Modifier.offset(x = x).size(38.dp, 24.dp).drawBehind { for (i in 1..6) drawRoundRect(Color.Black.copy(alpha = 0.022f), androidx.compose.ui.geometry.Offset(-i.dp.toPx(), (1 - i).dp.toPx()), androidx.compose.ui.geometry.Size(size.width + 2 * i.dp.toPx(), size.height + 2 * i.dp.toPx()), androidx.compose.ui.geometry.CornerRadius(size.height)) }.background(Color.White, CircleShape))
    }
}

private val sliders = listOf(Triple(HealthspanInput.STEPS, 2000.0..15000.0, 500.0), Triple(HealthspanInput.SLEEP_HOURS, 4.0..9.5, 0.25), Triple(HealthspanInput.ZONE_LOW, 0.0..600.0, 10.0),
    Triple(HealthspanInput.ZONE_HIGH, 0.0..200.0, 5.0), Triple(HealthspanInput.STRENGTH, 0.0..150.0, 10.0))

@Composable
internal fun WhatIf(h: Healthspan) = Column(Modifier.fillMaxWidth().card(18.dp).padding(20.dp), Arrangement.spacedBy(8.dp)) {
    var tried by remember { mutableStateOf(emptyMap<HealthspanInput, Double>()) }
    Caps(tr("Try a change"), 13.0)
    W(tr("Move a slider to see what one habit would do."), 12.0, color = Palette.text3)
    val base = h.averages
    for ((input, range, step) in sliders) {
        val now = tried[input] ?: base.values[input] ?: continue
        Column {
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { W(tr(input.title), 15.0, FontWeight.Medium, modifier = Modifier.weight(1f)); W(input.format(now), 15.0, color = Palette.text2, lines = 1) }
            Slide(now, range, step, tr(input.title)) { tried = tried + (input to it) }
        }
    }
    WateenAge.score(base.copy(values = base.values + tried), h.profile, h.vo2?.error ?: 5.0)?.let { r ->
        Row(Modifier.fillMaxWidth().background(Palette.raised.now, RoundedCornerShape(14.dp)).padding(10.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            W(tr("Wateen Age would be %@", decimal(r.age)), 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f)); W(gapText(r.gap), 15.0, FontWeight.SemiBold, if (r.gap < 0) Palette.recoveryHigh else Palette.sleep)
        }
        if (tried.isNotEmpty()) W(tr("Reset"), 15.0, color = Palette.brand, modifier = Modifier.tap { tried = emptyMap() })
    }
}

@Composable
private fun Method(done: Boolean, title: String, detail: String) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    Box(Modifier.size(18.dp).then(if (done) Modifier.background(Palette.activity.now, CircleShape) else Modifier.border(1.4.dp, Palette.text3.now, CircleShape)), Alignment.Center) { if (done) Glyph(Icon.CHECK, 9.dp, always(0xFFFFFF), 2.2.dp) }
    Column(Modifier.weight(1f), Arrangement.spacedBy(1.dp)) { W(title, 15.0); W(detail, 12.0, color = Palette.text3) }
}

@Composable
internal fun FitnessCard(h: Healthspan, changed: () -> Unit) {
    val tests = LocalActivities.current.vo2Tests
    var adding by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().card(18.dp).padding(20.dp), Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { CardTitle("VO2 max", Icon.LUNGS, Palette.activity); ClaimChip(Claim.ESTIMATE) }
        val v = h.vo2
        if (v == null) W(tr("Appears after 7 nights with the band."), 15.0, color = Palette.text2)
        else {
            FitnessNumber(decimal(v.value), v.error)
            Method(true, tr("Formula (Nes 2011): %@", decimal(v.nes)), tr("Age, BMI, sleeping heart rate %@ bpm and your activity (%@ of 14.5).", grouped(v.restingHR), decimal(v.activityIndex)))
            val uth = v.uth
            if (uth != null) Method(true, tr("Max heart rate method (Uth 2004): %@", decimal(uth)), tr("Uses the highest heart rate the band has seen: %@ bpm.", grouped(v.maxHR ?: 0.0)))
            else Method(false, tr("Max heart rate method (Uth 2004)"), tr("Starts after a hard workout where your heart rate gets close to its max."))
            Method(v.calibrated, if (v.calibrated) tr("Corrected by your test results: %@", signed(v.calibration)) else tr("Your own test results"), tr("A lab test or WHOOP's VO2 max makes this more accurate."))
        }
        for (r in tests.all) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            W(tr(if (r.kind == VO2Reference.Kind.LAB) "Lab test" else "WHOOP") + " " + decimal(r.value), 15.0, modifier = Modifier.weight(1f)); W(dayMonthYear(r.date, isArabic), 15.0, color = Palette.text3)
            Box(Modifier.size(36.dp, 30.dp).tap(tr("Delete")) { tests.change { it - r }; changed() }, Alignment.Center) { Glyph(Icon.MINUS_CIRCLE, 18.dp, Palette.alert, 1.8.dp) }
        }
        Row(Modifier.padding(top = 4.dp).heightIn(min = 32.dp).tap { adding = true }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(Icon.PLUS, 14.dp, Palette.brand, 2.2.dp); W(tr("Add a test result"), 15.0, FontWeight.SemiBold, Palette.brand) }
    }
    if (adding) AddTest({ adding = false }) { r -> tests.change { it + r }; changed(); adding = false }
}

@Composable
private fun FitnessNumber(value: String, error: Double) = Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    W(value, 40.0, FontWeight.Bold, Palette.activity, Modifier.alignByBaseline(), Face.NUMBER, lines = 1)
    W(tr("± %@ mL/kg/min", grouped(error)), 15.0, color = Palette.text2, modifier = Modifier.alignByBaseline())
}

/** The Health tab's short card. */
@Composable
fun FitnessSummary(v: VO2Estimate, p: HealthspanProfile, tap: () -> Unit) = Column(Modifier.fillMaxWidth().tap(onClick = tap).card().padding(16.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(4.dp)) {
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { CardTitle("VO2 max", Icon.LUNGS, Palette.activity); ClaimChip(Claim.ESTIMATE) }
    FitnessNumber(grouped(v.value), v.error)
    val n = VO2Max.norm(p.age, p.sex); val d = v.value - n
    W(tr(if (kotlin.math.abs(d) < 2) "About average for %@ aged %lld (median %@)." else if (d > 0) "Above average for %@ aged %lld (median %@)." else "Below average for %@ aged %lld (median %@).", tr(if (p.sex == Sex.MALE) "men" else "women"), p.age, grouped(n)), 15.0, color = Palette.text2)
}

@Composable
private fun AddTest(close: () -> Unit, save: (VO2Reference) -> Unit) = FullSheet { Sheet(close) {
    var value by remember { mutableDoubleStateOf(45.0) }
    var at by remember { mutableStateOf(Moment.now()) }
    var kind by remember { mutableStateOf(VO2Reference.Kind.LAB) }
    Column(Modifier.fillMaxWidth().padding(bottom = 16.dp), Arrangement.spacedBy(18.dp)) {
        W(tr("Add a test result"), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.CenterHorizontally).semantics { heading() })
        Segments(listOf(VO2Reference.Kind.LAB to "Lab test", VO2Reference.Kind.WHOOP to "WHOOP"), kind) { kind = it }
        StepLine("VO2 max", decimal(value), if (value > 15) ({ value -= 0.5 }) else null, if (value < 90) ({ value += 0.5 }) else null)
        DateTimeField("Date", at, 365) { at = minOf(it, Moment.now()) }
        W(tr("Wateen moves its estimate toward your results. A lab test counts more than WHOOP's number."), 13.0, color = Palette.text2)
        PrimaryButton(tr("Save")) { save(VO2Reference(at, value, kind)) }
    }
} }

private val told = listOf(
    "What is Wateen Age?" to listOf("Wateen Age shows how your body is aging, from your sleep, activity and fitness over the last six months. Because it looks at six months, it moves slowly: you'll usually see a change after a few weeks of new habits.",
        "A Wateen Age equal to your real age means you're meeting the guidelines for good long-term health."),
    "Wateen Age explained" to listOf("Younger (lower than your real age): you're doing better than the guidelines for good long-term health.", "On track (the same as your real age): you're meeting the guidelines for good long-term health.",
        "Older (higher than your real age): you're not meeting the guidelines yet. Start with the habits marked in orange: they add the most years."),
    "Track progress" to listOf("The biggest changes come from keeping healthy habits for several weeks, not a few days.", "Your Wateen Age rises with your real age. Watch the gap between the two to see your habits working."),
    "What is Pace of Aging?" to listOf("Pace of Aging is how fast your Wateen Age is changing, on a scale from -1.0x to 3.0x, like a speedometer for your Wateen Age.", "It uses your last 30 days, so it reacts to new habits sooner than Wateen Age does."),
    "Pace of Aging explained" to listOf("Faster (more than 1.1x): your Wateen Age is rising faster than your real age.", "Steady (0.9x to 1.1x): your Wateen Age is rising at the same speed as your real age.",
        "Slowing (0x to 0.9x): your Wateen Age is rising slower than your real age.", "Reversing (less than 0x): your Wateen Age is going down even as your real age goes up."),
)

/** What the page means and how it's worked out, behind its (i). */
@Composable
fun AgeInfo(close: () -> Unit) = TallSheet(close, page = true) {
    Box(Modifier.fillMaxWidth().height(44.dp)) { Caps(tr("Wateen Age"), 15.0, modifier = Modifier.align(Alignment.Center)); W(tr("Done"), 17.0, FontWeight.SemiBold, Palette.brand, Modifier.align(Alignment.CenterEnd).tap(onClick = close)) }
    var intro by remember { mutableStateOf(false) }
    Row(Modifier.padding(top = 20.dp).tap(tr("Replay the introduction")) { intro = true }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(Icon.PLAY_CIRCLE, 19.dp, Palette.brand, 1.6.dp); W(tr("Replay the introduction"), 16.0, FontWeight.SemiBold, Palette.brand) }
    if (intro) com.wateen.app.pages.FullSheet { com.wateen.app.intro.IntroView(com.wateen.app.intro.IntroSet.WA) { intro = false } }
    for ((title, lines) in told) Column(Modifier.padding(top = 40.dp), Arrangement.spacedBy(14.dp)) { W(tr(title), 26.0, FontWeight.Medium, modifier = Modifier.semantics { heading() }); for (l in lines) W(tr(l), 15.0, color = Palette.body) }
    Column(Modifier.padding(top = 34.dp, bottom = 40.dp).fillMaxWidth().card(18.dp).padding(20.dp), Arrangement.spacedBy(8.dp)) {
        W(tr("How Wateen Age works"), 17.0, FontWeight.SemiBold)
        W(tr("Each habit changes long-term health risk by an amount measured in large published studies. Wateen turns that risk into years (about 10% more risk is one year older) and compares you with someone who meets the health guidelines. Habits that go together, like fitness and resting heart rate, are counted with an overlap correction so nothing is counted twice. It uses your last 6 months; Pace of Aging compares your last 30 days with that."), 15.0, color = Palette.text2)
        W(tr("This is an estimate, not a medical test. The studies show links between habits and health, not proof that one causes the other."), 15.0, color = Palette.text2)
        W(tr("Sources"), 15.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 4.dp))
        for (s in HealthspanInput.entries.map { it.source }.distinct() + listOf("Nes et al., Med Sci Sports Exerc 2011 (VO2 max formula)", "Uth et al., Eur J Appl Physiol 2004 (VO2 max from heart rate)", "Kaminsky et al., Mayo Clin Proc 2015 (VO2 max norms)", "WHOOP Healthspan white paper, 2025 (method idea)")) W(s, 12.0, color = Palette.text3)
    }
}
