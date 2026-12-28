package com.wateen.app.age

import androidx.compose.animation.*
import androidx.compose.animation.core.EaseInOut
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.StepLine
import com.wateen.shared.age.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.sin
import kotlinx.coroutines.delay

// The Wateen Age page (WateenAgePage.swift): the orb, Pace of Aging, each habit on its scale, then the trends.

/** Wateen Age; null until it has been worked out once. */
val LocalAge = staticCompositionLocalOf<Healthspan?> { null }

private val adds = Tone(0xC46A00, 0xFFA640)
private val takes = Tone(0x0B9A5E, 0x19EC8A)
internal val green = always(0x19EC8A)

private fun Path.rim(c: Offset, r: Float, uneven: Double) {
    for (i in 0 until 40) {
        val g = i / 40.0 * 2 * PI
        val k = r * (1 + uneven * sin(3 * g + 0.6) + uneven * 0.5 * sin(5 * g))
        val x = (c.x + sin(g) * k).toFloat(); val y = (c.y - cos(g) * k).toFloat()
        if (i == 0) moveTo(x, y) else lineTo(x, y)
    }
    close()
}

/** A smooth ring for slow, an uneven one for fast: what the orb's edge is saying. */
@Composable
private fun RimMark(uneven: Double) {
    val c = Palette.text2.now
    Canvas(Modifier.size(16.dp)) { Path().apply { rim(center, size.width / 2, uneven) }.let { drawPath(it, c.copy(alpha = 0.35f)); drawPath(it, c, style = Stroke(1.4.dp.toPx())) } }
}

/** Slow ... value ... Fast over ticks from -1.0x to 3.0x. */
@Composable
fun PaceGauge(pace: Double?, days: Int, before: Double? = null) = Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp)) {
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        Caps(tr("Pace of Aging"), 13.0)
        // Compared as shown, to one decimal.
        if (pace != null && before != null) { val d = Math.round(pace * 10) - Math.round(before * 10); ChangeChip(tr(if (d == 0L) "same as last week" else if (d < 0) "slower vs. last week" else "faster vs. last week"), if (d == 0L) null else d > 0, d < 0) }
    }
    if (pace == null) return@Column W(tr("Shows once %lld of your last 30 days have data.", WateenAge.MIN_DAYS), 15.0, color = Palette.text2)
    val x = ((pace + 1) / 4).coerceIn(0.0, 1.0).toFloat()
    val times = tr("%@x", decimal(pace))
    LeftToRight {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { RimMark(0.0); W(tr("Slow"), 15.0, color = Palette.text2) }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { W(tr("Fast"), 15.0, color = Palette.text2); RimMark(0.13) }
        }
        val grey = Palette.text2.now; val ink = Palette.text.now
        // Near either end the number would sit on the words, so it gets its own row.
        BoxWithConstraints(Modifier.padding(top = if (x < 0.25f || x > 0.75f) 22.dp else 0.dp).fillMaxWidth().height(44.dp)) {
            Canvas(Modifier.fillMaxSize()) {
                for (i in 0..80) drawRect(grey.copy(alpha = if (i % 20 == 0) 0.75f else 0.26f), Offset(size.width * i / 80 - 0.9.dp.toPx(), 8.dp.toPx()), Size(1.8.dp.toPx(), size.height - 16.dp.toPx()))
                // From last week's pace to this one, lit.
                if (before != null) { val a = Math.round(((before + 1) / 4).coerceIn(0.0, 1.0) * 80); val b = Math.round(x * 80.0); for (i in minOf(a, b)..maxOf(a, b)) drawRect(ink.copy(alpha = 0.7f), Offset(size.width * i / 80 - 0.9.dp.toPx(), 8.dp.toPx()), Size(1.8.dp.toPx(), size.height - 16.dp.toPx())) }
                drawRoundRect(ink, Offset(size.width * x - 1.5.dp.toPx(), 0f), Size(3.dp.toPx(), size.height), CornerRadius(1.5.dp.toPx()))
            }
            At((maxWidth * x).coerceIn(24.dp, maxWidth - 24.dp), (-10).dp) { W(times, 24.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }
        }
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { for (s in listOf("-1.0x", "1.0x", "3.0x")) W(s, 13.0, FontWeight.SemiBold, Palette.text3, face = Face.NUMBER) }
    }
    if (days < WateenAge.PACE_SETTLED_DAYS) W(tr("Pace of Aging is still calibrating. It stays near 1.0x at first and gets clearer with more days."), 13.0, color = Palette.text2)
}

/** In ten parts, orange where it adds years and green where it takes them off; six months marked above, the last 30 days below. */
@Composable
private fun HabitScale(input: HealthspanInput, value: Double?, recent: Double?, p: HealthspanProfile) = LeftToRight {
    val r = input.scale; val span = r.endInclusive - r.start
    val up = adds.now; val down = takes.now; val none = Palette.track.now; val ink = Palette.text.now; val grey = Palette.text2.now
    val shades = remember(input, value == null, p, up) {
        List(10) { i ->
            val years = WateenAge.rawYears(input, r.start + span * (i + 0.5) / 10, p.sex, p.age)
            if (value == null) none else if (years > 0.05) up.copy(alpha = minOf(1.0, 0.3 + years / 1.6).toFloat())
            else down.copy(alpha = if (input == HealthspanInput.SLEEP_HOURS) 1f else minOf(1.0, 0.35 - years / 1.6).toFloat())
        }
    }
    Column(Modifier.clearAndSetSemantics {}, Arrangement.spacedBy(3.dp)) {
        Canvas(Modifier.fillMaxWidth().height(24.dp)) {
            fun mark(v: Double, y: Dp, w: Dp, h: Dp, c: Color, down: Boolean) {
                val x = size.width * ((v - r.start) / span).coerceIn(0.0, 1.0).toFloat(); val s = if (down) 1 else -1
                drawPath(Path().apply { moveTo(x - w.toPx() / 2, y.toPx() - s * h.toPx() / 2); lineTo(x + w.toPx() / 2, y.toPx() - s * h.toPx() / 2); lineTo(x, y.toPx() + s * h.toPx() / 2); close() }, c)
            }
            val gap = 2.dp.toPx(); val w = (size.width - gap * 9) / 10
            shades.forEachIndexed { i, c -> drawRoundRect(c, Offset(i * (w + gap), 10.dp.toPx()), Size(w, 4.dp.toPx()), CornerRadius(2.dp.toPx())) }
            if (value != null) mark(value, 4.dp, 11.dp, 7.dp, ink, true)
            if (recent != null) mark(recent, 20.dp, 9.dp, 6.dp, grey, false)
        }
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { W(input.end(r.start), 12.0, FontWeight.SemiBold, Palette.text3, face = Face.NUMBER); W(input.end(r.endInclusive), 12.0, FontWeight.SemiBold, Palette.text3, face = Face.NUMBER) }
    }
}

@Composable
private fun HabitRow(input: HealthspanInput, part: AgeContribution?, recent: Double?, p: HealthspanProfile, open: Boolean, toggle: () -> Unit) = Column(Modifier.fillMaxWidth().padding(18.dp)) {
    val name = tr(input.title)
    val said = part?.let { input.format(it.value) + ", " + gapText(it.years) } ?: tr("Not set")
    Column(Modifier.tap(onClick = toggle).clearAndSetSemantics { contentDescription = name; stateDescription = said; role = Role.Button; onClick { toggle(); true } }, Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { Caps(name, 12.5, modifier = Modifier.weight(1f)); Glyph(if (open) Icon.CHEVRON_UP else Icon.CHEVRON_DOWN, 14.dp, Palette.text2, 1.8.dp) }
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                W(part?.let { input.format(it.value) } ?: "--", 16.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
                HabitScale(input, part?.value, recent, p)
            }
            Column(Modifier.padding(top = 12.dp).width(50.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                LeftToRight { W(part?.let { signed(it.years) } ?: "--", 18.0, FontWeight.Bold, if (part == null) Palette.text3 else if (part.years > 0.05) adds else takes, face = Face.NUMBER, lines = 1) }
                W(tr("years"), 12.0, color = Palette.text2, lines = 1)
            }
        }
    }
    AnimatedVisibility(open, enter = fadeIn() + expandVertically(), exit = fadeOut() + shrinkVertically()) {
        Column(Modifier.padding(top = 12.dp), Arrangement.spacedBy(8.dp)) {
            if (part != null) { W(tr(if (part.years > 0.05) "Opportunity for improvement" else "Working in your favor"), 16.0, FontWeight.SemiBold); W(sentence(input, part, recent, p), 15.0, color = Palette.body) }
            W(tr(input.why), 14.0, color = Palette.text2)
            W(input.source, 12.0, color = Palette.text3)
            if (input == HealthspanInput.LEAN_MASS) LeanMass()
            else input.trend?.let { place ->
                val go = LocalGo.current
                Row(Modifier.heightIn(min = 32.dp).tap { go(place) }, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Caps(tr("View trend"), 12.0, Palette.brand); Glyph(Icon.ARROW, 12.dp, Palette.brand, 2.dp) }
            }
        }
    }
}

private val HealthspanInput.trend get() = when (this) {
    HealthspanInput.SLEEP_HOURS -> "trend/SLEEP_HOURS"; HealthspanInput.STEPS -> "trend/STEPS"; HealthspanInput.VO2_MAX -> "trend/VO2"; HealthspanInput.RESTING_HR -> "trend/RESTING_HR"
    HealthspanInput.ZONE_LOW -> "zones/low"; HealthspanInput.ZONE_HIGH -> "zones/high"; HealthspanInput.STRENGTH -> "zones/strength"; else -> null
}

@Composable
private fun sentence(i: HealthspanInput, c: AgeContribution, recent: Double?, p: HealthspanProfile): String {
    val years = decimal(abs(c.years))
    val now = if (c.years > 0.05) tr("This adds %@ years to your Wateen Age. Your target is %@.", years, i.format(c.target)) else tr("This takes %@ years off your Wateen Age.", years)
    if (recent == null) return now
    val change = WateenAge.rawYears(i, recent, p.sex, p.age) - WateenAge.rawYears(i, c.value, p.sex, p.age)
    return now + " " + tr(if (change < -0.1) "Your last 30 days are better than that (%@)." else if (change > 0.1) "Your last 30 days are behind that (%@)." else "Your last 30 days are about the same (%@).", i.format(recent))
}

/** Under the Lean body mass row. */
@Composable
private fun LeanMass() {
    val c = LocalChoices.current
    Column(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp)) {
        W(tr("Optional. The share of your weight that isn't fat, from a body-composition scale. Left out of Wateen Age until you set it."), 13.0, color = Palette.text3)
        // The first tap starts near most people's, not at 1%.
        StepLine("Lean body mass", if (c.leanMass > 0) tr("%@%%", grouped(c.leanMass)) else tr("Not set"), if (c.leanMass > 0) ({ c.leanMass = (c.leanMass - 1).takeIf { it >= 40 } ?: 0.0 }) else null,
            if (c.leanMass < 95) ({ c.leanMass = if (c.leanMass == 0.0) 75.0 else c.leanMass + 1 }) else null)
        if (c.leanMass > 0) W(tr("Clear"), 15.0, color = Palette.brand, modifier = Modifier.tap { c.leanMass = 0.0 })
    }
}

/** [changed]: something it is worked out from was edited here. */
@Composable
fun AgePage(h: Healthspan?, changed: () -> Unit) {
    val choices = LocalChoices.current
    var info by remember { mutableStateOf(false) }
    val scroll = rememberScrollState()
    var back by remember { mutableIntStateOf(0) }
    var orbEnd by remember { mutableIntStateOf(Int.MAX_VALUE) }
    val week = h?.weeks?.getOrNull(back)
    val shown = if (back == 0) h?.age else week?.age
    val hide = h?.age != null && !choices.ageRevealed
    AnimatedContent(hide, transitionSpec = { fadeIn(tween(500)) togetherWith fadeOut(tween(500)) }, label = "age") { hidden ->
        val title: @Composable () -> Unit = { Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(1.dp)) { Caps(tr("Wateen Age"), 14.0, lines = 1); if (h?.age != null && !hidden) Caps(tr("Updates every day"), 9.5, Palette.text3, lines = 1) } }
        val about = tr("About %@", tr("Wateen Age"))
        if (hidden) AgeReveal(h?.age, title, { InfoMarkBrand(about) { info = true } }) { choices.ageRevealed = true }
        else InnerPage("", scroll = scroll, side = 20.dp, titleView = title, trailing = { InfoMarkBrand(about) { info = true } }, bottom = {
            val gone by remember { derivedStateOf { scroll.value > orbEnd } }
            AnimatedVisibility(gone && shown != null, enter = slideInVertically { -it / 2 } + fadeIn(tween(220)), exit = slideOutVertically { -it / 2 } + fadeOut(tween(220))) { shown?.let { SmallHeader(it) } }
        }) { if (h != null) Body(h, shown, week, back, changed, { back += it }) { orbEnd = it } }
    }
    if (info) FullSheet { AgeInfo { info = false } }
}

@Composable
private fun InfoMarkBrand(label: String, tap: () -> Unit) = Box(Modifier.size(44.dp).tap(label, onClick = tap), Alignment.Center) {
    Box(Modifier.size(22.dp).border(1.6.dp, Palette.brand.now, CircleShape), Alignment.Center) { Glyph(Icon.INFO, 13.dp, Palette.brand, 1.6.dp) }
}

@Composable
private fun ColumnScope.Body(h: Healthspan, shown: WateenAgeResult?, week: AgeWeek?, back: Int, changed: () -> Unit, turn: (Int) -> Unit, placed: (Int) -> Unit) {
    val choices = LocalChoices.current
    var open by remember { mutableStateOf<HealthspanInput?>(HealthspanInput.SLEEP_REGULARITY) }
    if (h.weeks.size > 1) Row(Modifier.padding(top = 4.dp).fillMaxWidth(), Arrangement.spacedBy(14.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        val end = week?.end ?: h.weeks[0].end
        Turn(Icon.BACK, "Previous week", back < h.weeks.size - 1) { turn(1) }
        Caps(dayMonth(Cal().addingDays(end, -6), isArabic) + " - " + dayMonth(end, isArabic), 12.0, modifier = Modifier.widthIn(min = 130.dp), align = TextAlign.Center, lines = 1)
        Turn(Icon.FORWARD, "Next week", back > 0) { turn(-1) }
    }
    Box(Modifier.onPlaced { placed((it.positionInParent().y + it.size.height * 0.9f).toInt()) }.padding(top = 14.dp).fillMaxWidth(), Alignment.Center) {
        AgeOrb(330.dp, shown?.let { OrbLook.of(it.gap) } ?: OrbLook.locked, shown?.pace ?: 1.0, touchable = true) { shown?.let { AgeWords(it) } ?: Glyph(Icon.LOCK, 34.dp, always(0xFFFFFF, 0.85f)) }
    }
    if (shown == null) { Box(Modifier.padding(top = 20.dp).fillMaxWidth().card(18.dp).padding(20.dp)) { LockedAge(h.averages.days) } }
    else {
        if (shown.days < 90 && !choices.ageSettlingHidden && back == 0) Settling(shown.days) { choices.ageSettlingHidden = true }
        Box(Modifier.padding(top = 30.dp)) { PaceGauge(shown.pace, shown.days) }
        W(tr("Estimate") + " · " + tr("± %@ years", decimal(shown.range)) + " · " + tr("From %lld days of data", shown.days), 12.5, color = Palette.text3, modifier = Modifier.padding(top = 14.dp))
        for ((title, inputs) in listOf("Sleep" to listOf(HealthspanInput.SLEEP_REGULARITY, HealthspanInput.SLEEP_HOURS), "Strain" to listOf(HealthspanInput.ZONE_LOW, HealthspanInput.ZONE_HIGH, HealthspanInput.STRENGTH, HealthspanInput.STEPS), "Fitness" to listOf(HealthspanInput.VO2_MAX, HealthspanInput.RESTING_HR, HealthspanInput.LEAN_MASS))) {
            Row(Modifier.padding(top = 34.dp).fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                W(tr(title), 20.0, FontWeight.Medium, modifier = Modifier.weight(1f).semantics { heading() })
                Key(true, "6-month avg.", Palette.text); Key(false, "30-day avg.", Palette.text2)
            }
            Column(Modifier.padding(top = 12.dp).fillMaxWidth().card(16.dp)) {
                for (i in inputs) { if (i != inputs[0]) Rule(Modifier.padding(horizontal = 18.dp)); HabitRow(i, shown.contributions.firstOrNull { it.input == i }, week?.recent?.values?.get(i), h.profile, open == i) { open = if (open == i) null else i } }
            }
        }
        val go = com.wateen.app.pages.LocalGo.current
        val earned = com.wateen.app.profile.LocalMedals.current.badges.count { it.category == com.wateen.shared.health.Badge.Category.HEALTHSPAN && it.earned }
        Row(Modifier.padding(top = 24.dp).fillMaxWidth().tap { go("achievements") }.border(1.dp, Palette.separator.now, RoundedCornerShape(14.dp)).padding(16.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
            AgeOrb(56.dp, OrbLook.younger, 1.6)
            Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { W(tr("Explore achievements"), 17.0, FontWeight.SemiBold); W(tr("Healthspan achievements earned: %lld", earned), 14.0, color = Palette.text2) }
            Glyph(Icon.FORWARD, 15.dp, Palette.text2, 1.8.dp)
        }
        if (h.weeks.size > 1) AgeTrends(h.weeks.reversed())
        Box(Modifier.padding(top = 34.dp)) { WhatIf(h) }
    }
    Box(Modifier.padding(top = 12.dp)) { FitnessCard(h, changed) }
}

@Composable
private fun Turn(icon: Icon, label: String, on: Boolean, go: () -> Unit) = Box(Modifier.size(40.dp, 32.dp).tap(tr(label), on, onClick = go), Alignment.Center) { Glyph(icon, 13.dp, if (on) Palette.text else Palette.text3.alpha(0.6f), 2.2.dp) }

@Composable
private fun Key(down: Boolean, words: String, color: Tone) = Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
    val c = color.now
    Canvas(Modifier.size(7.dp, 6.dp)) { drawPath(Path().apply { val a = if (down) 0f else size.height; moveTo(0f, a); lineTo(size.width, a); lineTo(size.width / 2, size.height - a); close() }, c) }
    W(tr(words), 13.0, color = color, lines = 1)
}

/** Once the big orb scrolls away: a small one between the gap and the pace. */
@Composable
private fun SmallHeader(a: WateenAgeResult) {
    val top = Palette.pageTop.now
    @Composable fun RowScope.figure(value: String, name: String, tone: Tone) = Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) { W(value, 17.0, FontWeight.Bold, tone, face = Face.NUMBER, lines = 1); Caps(tr(name), 9.5, Palette.text2, lines = 1, shrinkTo = 0.7) }
    Row(Modifier.clearAndSetSemantics {}.fillMaxWidth().background(Brush.verticalGradient(0f to Color.Transparent, 0.3f to top, 0.88f to top, 1f to top.copy(alpha = 0f))).belowStatusBar().padding(top = 50.dp, start = 14.dp, end = 14.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        figure(decimal(abs(a.gap)), if (a.gap < 0) "Years younger" else "Years older", Tone(0x137A74, 0xA9E8E4))
        AgeOrb(92.dp, OrbLook.of(a.gap), a.pace ?: 1.0) { AgeWords(a, 24.0, false) }
        figure(a.pace?.let { tr("%@x", decimal(it)) } ?: "--", "Pace of Aging", Palette.text)
    }
}

@Composable
private fun Settling(days: Int, close: () -> Unit) {
    val blue = Tone(0x2C6E9E, 0x6FAEDB)
    Column(Modifier.padding(top = 16.dp).fillMaxWidth().background(Tone(0xE3EEF6, 0x1D2A35).now, RoundedCornerShape(12.dp)).padding(16.dp), Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(Icon.BULB, 18.dp, blue, 1.7.dp); W(tr("Wateen Age is still settling"), 16.0, FontWeight.Medium, blue, Modifier.weight(1f))
            Box(Modifier.size(36.dp, 30.dp).tap(tr("Close"), onClick = close), Alignment.Center) { Glyph(Icon.CLOSE, 12.dp, Palette.text2, 2.dp) }
        }
        W(tr("It has %lld days to go on so far, so it can move up and down. It gets steadier as Wateen collects more.", days), 15.0)
    }
}

@Composable
private fun LockedAge(days: Int) = Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
    W(tr("Unlocks after %lld days of sleep, heart rate and steps.", WateenAge.MIN_DAYS), 15.0, color = Palette.text2)
    Box(Modifier.fillMaxWidth().height(8.dp).background(Palette.track.now, CircleShape)) { Box(Modifier.fillMaxWidth(minOf(1f, days / WateenAge.MIN_DAYS.toFloat())).fillMaxHeight().background(com.wateen.app.home.aiBrush, CircleShape)) }
    W(tr("%lld of %lld days", days, WateenAge.MIN_DAYS), 12.0, color = Palette.text3)
    W(tr("Importing a Whoop export fills this in right away."), 12.0, color = Palette.text3)
}

// Trends

@Composable
private fun AgeTrends(weeks: List<AgeWeek>) = Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(12.dp)) {
    W(tr("Trend View"), 20.0, FontWeight.Medium, modifier = Modifier.semantics { heading() })
    @Composable fun card(title: String, content: @Composable () -> Unit) = Column(Modifier.fillMaxWidth().card(16.dp).padding(18.dp), Arrangement.spacedBy(14.dp)) { Caps(tr(title), 12.5); content() }
    @Composable fun legend(words: String, c: Tone) = Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(10.dp).background(c.now, RoundedCornerShape(2.dp))); Caps(tr(words), 10.5, Palette.text2, lines = 1) }
    val ages = weeks.map { it.age.age }; val real = weeks.map { it.age.chronological.toDouble() }
    val tones = weeks.map { w -> (if (w.age.gap <= -0.25) takes else if (w.age.gap < 0.25) Palette.brand else adds).now }
    val ink = Palette.text.now
    card("Wateen Age trend") {
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { legend("Your Wateen Age", adds); legend("Your age", Palette.text) }
        WeekTrend(weeks.map { it.end }, floor((ages + real).min() - 1.5)..ceil((ages + real).max() + 1.5), 0, "", ages, tones, real, ink.copy(alpha = 0.8f), { decimal(ages[it]) })
    }
    if (weeks.any { it.age.pace != null }) card("Pace of Aging trend") {
        val blue = Palette.brand.now
        WeekTrend(weeks.map { it.end }, -1.0..3.0, 1, "x", weeks.map { it.age.pace }, weeks.map { blue }, weeks.map { 1.0 }, ink.copy(alpha = 0.8f)) { i -> weeks[i].age.pace?.let { decimal(it) + "x" } }
    }
}

/** A dot a week over a plain line, on five gridlines. */
@Composable
private fun WeekTrend(ends: List<Moment>, range: ClosedFloatingPointRange<Double>, digits: Int, suffix: String, values: List<Double?>, colors: List<Color>, line: List<Double>, lineColor: Color, read: (Int) -> String?) = LeftToRight {
    val span = range.endInclusive - range.start
    val step = if (digits > 0) 1.0 else ceil(span / 5).coerceAtLeast(1.0)
    val marks = generateSequence(range.start) { it + step }.takeWhile { it <= range.endInclusive + 0.01 }.toList()
    val grid = Palette.separator.now
    BoxWithConstraints(Modifier.fillMaxWidth().height(210.dp)) {
        val left = if (digits > 0) 30.dp else 22.dp; val w = maxWidth - left - 6.dp; val h = 184.dp
        fun x(i: Int) = left + w * (i / maxOf(1, ends.size - 1).toFloat())
        fun y(v: Double) = 6.dp + h * (1 - (v - range.start) / span).toFloat()
        Canvas(Modifier.matchParentSize()) {
            for (m in marks) drawLine(grid, Offset(left.toPx(), y(m).toPx()), Offset(size.width, y(m).toPx()), 1.dp.toPx())
            for (i in 1 until line.size) drawLine(lineColor, Offset(x(i - 1).toPx(), y(line[i - 1]).toPx()), Offset(x(i).toPx(), y(line[i]).toPx()), 2.dp.toPx())
            val at = values.mapIndexedNotNull { i, v -> v?.let { Triple(Offset(x(i).toPx(), y(it).toPx()), colors[i], i == values.lastIndex) } }
            for (i in 1 until at.size) drawLine(at[i].second, at[i - 1].first, at[i].first, 2.dp.toPx(), StrokeCap.Round)
            for ((o, c, last) in at) drawCircle(c, (if (last) 4.4 else 2.6).dp.toPx(), o)
        }
        for (m in marks) At(left - 4.dp, y(m), 1f) { W(decimal(m, digits) + suffix, 11.0, color = Palette.text3, face = Face.NUMBER, lines = 1) }
        ends.forEachIndexed { i, d -> if ((ends.size - 1 - i) % 2 == 0 && i < ends.size - 1) At(x(i), h + 20.dp, if (i == 0) 0f else 0.5f) { W(dayMonth(d, isArabic), 11.0, color = Palette.text3, lines = 1) } }
        Scrub(values.mapIndexed { i, v -> v?.let { x(i) to y(it) } }, 6.dp + h, 6.dp, color = { colors[it] }) { i -> Reading(read(i), dayMonth(ends[i], isArabic)) }
    }
}

// The first look

/** Grey until you press the button; then the colour comes in and your age with it. */
@Composable
fun AgeReveal(result: WateenAgeResult?, title: @Composable () -> Unit = {}, trailing: @Composable RowScope.() -> Unit = {}, start: Boolean = false, done: () -> Unit) = Box(Modifier.fillMaxSize()) {
    var shown by remember { mutableStateOf(start) }
    var words by remember { mutableStateOf(start) }
    val feel = LocalHapticFeedback.current; val still = LocalStill.current
    LaunchedEffect(shown) { if (shown && !words) { if (!still) delay(900); words = true; feel.performHapticFeedback(HapticFeedbackType.Confirm) } }
    val gap = result?.gap ?: 0.0
    InnerPage("", titleView = title, trailing = trailing, blurs = false, bottom = {
        Column(Modifier.belowStatusBar().aboveNavigation().padding(top = 54.dp, start = 22.dp, end = 22.dp, bottom = 18.dp).fillMaxSize()) {
            Box(Modifier.weight(1f).fillMaxWidth(), Alignment.Center) {
                val a by animateFloatAsState(if (words) 1f else 0f, tween(900), label = "words")
                AgeOrb(340.dp, if (shown) OrbLook.of(gap) else OrbLook.hidden, 1.5, touchable = true) { result?.let { Box(Modifier.alpha(a).scale(0.92f + 0.08f * a)) { if (words) AgeWords(it) } } }
            }
            AnimatedContent(shown, transitionSpec = { fadeIn(tween(600, easing = EaseInOut)) togetherWith fadeOut(tween(600)) }, label = "told") { on ->
                Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) {
                    W(tr(if (!on) "Ready to view your Wateen Age?" else if (gap <= -0.25) "You're trending younger" else if (gap < 0.25) "You're right on track" else "You're trending older"), 26.0, FontWeight.SemiBold, modifier = Modifier.semantics { heading() })
                    W(tr(if (!on) "See how your habits are shaping your long-term health." else if (gap <= -0.25) "Your Wateen Age is younger than your real age. Keep doing what works."
                        else if (gap < 0.25) "Your Wateen Age is close to your real age, a sign of balanced habits." else "Your Wateen Age is older than your real age. One small change at a time can bring it down."), 16.0, color = Palette.body)
                }
            }
            Box(Modifier.padding(top = 26.dp).fillMaxWidth().tap { if (shown) done() else shown = true }.heightIn(min = 54.dp).background((if (shown) Palette.ink else green).now, RoundedCornerShape(14.dp)), Alignment.Center) { Caps(tr(if (shown) "Done" else "Reveal Wateen Age"), 14.0, if (shown) Palette.onInk else always(0x000000)) }
        }
    }) {}
}
