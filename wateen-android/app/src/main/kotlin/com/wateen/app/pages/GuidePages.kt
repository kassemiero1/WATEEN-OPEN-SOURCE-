package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.health.*
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt

// StrainRecoveryGuide.swift, HeartZonesView.swift.

private enum class Load(val title: String, val color: Tone, val detail: String) {
    RESTORATIVE("Restorative", Palette.recoveryHigh, "Strain below today's target. Good for easy days, tapering and when you're run down."),
    OPTIMAL("Optimal", Palette.activity, "Strain inside today's target. Enough load to improve, without digging a hole."),
    OVERREACHING("Overreaching", Palette.heartRate, "Strain above today's target. Useful in short blocks to build fitness, risky if it becomes the norm.");
    companion object { fun of(strain: Double, recovery: Int) = StrainPlanner.target(recovery).let { if (strain < it.start) RESTORATIVE else if (strain > it.endInclusive) OVERREACHING else OPTIMAL } }
}
private class Paired(val day: DaySummary, val strain: Double, val recovery: Int)

/** "Strain and recovery": how the two work together, with your own last 30 days on the chart. */
@Composable
fun TogetherGuide(recovery: Int?, strain: Double?, month: List<DaySummary>) = InnerPage("Strain and recovery") {
    val days = month.mapNotNull { d -> d.strain?.let { s -> d.recovery?.let { Paired(d, s, it) } } }
    @Composable fun card(gap: Int = 12, content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(gap.dp), content = content)
    @Composable fun heading(t: String) = Title(t, Modifier.padding(top = 8.dp))
    @Composable fun small(t: String) = W(tr(t), 13.0, color = Palette.text2)
    Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(16.dp)) {
        W(tr("Two numbers, one day. Recovery tells you how ready your body is this morning. Strain tells you how much load you put on it since. Used together, they help you push on the right days and ease off on the others."), 15.0, color = Palette.text2)
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(8.dp)) {
            @Composable fun score(title: String, value: String?, share: Double?, color: Tone, note: String) = Column(Modifier.weight(1f).fillMaxHeight().semantics(mergeDescendants = true) {}.card().padding(16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                Dial(share, color, 76.dp, 8.dp) { W(value ?: "—", 17.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }
                W(tr(title), 15.0, FontWeight.SemiBold); W(tr(note), 11.0, color = Palette.text2, align = TextAlign.Center)
            }
            score("Recovery", recovery?.let { percent(it.toDouble()) }, recovery?.let { it / 100.0 }, recovery?.let(Palette::recovery) ?: Palette.recoveryHigh, "Set once, in the morning")
            score("Strain", strain?.let { decimal(it) }, strain?.let { it / 21 }, Palette.activity, "Grows all day, 0 to 21")
        }
        heading("What is strain?")
        card {
            small("Strain adds up the time your heart spends above resting, giving more weight to higher zones. The scale gets harder to climb as it goes up: moving from 5 to 10 takes far less than moving from 15 to 20.")
            for ((name, range, detail, top) in levels) Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp)) {
                Box(Modifier.padding(top = 6.dp).size(54.dp, 6.dp).background(Palette.track.now, CircleShape)) { Box(Modifier.fillMaxHeight().fillMaxWidth(top / 21f).background(Palette.activity.now, CircleShape)) }
                Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { W(tr(name), 15.0, FontWeight.SemiBold); W(range, 13.0, FontWeight.SemiBold, Palette.text2, lines = 1) }; W(tr(detail), 12.0, color = Palette.text2) }
            }
        }
        heading("Your daily target")
        card {
            small("Each morning, Wateen turns your recovery into a strain range for the day. The more ready you are, the higher it goes.")
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(8.dp)) {
                for ((label, range, at, color) in targets) Column(Modifier.weight(1f).fillMaxHeight().semantics(mergeDescendants = true) {}.background(Palette.raised.now, RoundedCornerShape(14.dp)).padding(vertical = 12.dp, horizontal = 2.dp), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
                    Box(Modifier.size(34.dp).border(5.dp, color.now, CircleShape)); W(tr(label), 12.0, FontWeight.SemiBold, align = TextAlign.Center); W(range, 11.0, color = Palette.text2, lines = 1)
                    val t = StrainPlanner.target(at); W(tr("Strain %@", decimal(t.start) + "–" + decimal(t.endInclusive)), 11.0, FontWeight.SemiBold, align = TextAlign.Center)
                }
            }
            Claimed(Claim.ESTIMATE, tr("Targets are Wateen's own rule of thumb, not a medical limit."), 12.0, Palette.text2)
        }
        heading("Your training, decoded")
        card {
            small("Every day lands in one of three zones, depending on where strain ended up against that day's target.")
            LoadChart(days)
            for (z in Load.entries) Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp)) {
                Box(Modifier.padding(top = 5.dp).size(10.dp).background(z.color.now, CircleShape))
                Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { W(tr(z.title), 15.0, FontWeight.SemiBold); if (days.isNotEmpty()) { val n = days.count { Load.of(it.strain, it.recovery) == z }; W(if (n == 1) tr("1 day") else tr("%lld days", n), 13.0, FontWeight.SemiBold, Palette.text2, lines = 1) } }
                    W(tr(z.detail), 12.0, color = Palette.text2)
                }
            }
        }
        heading("Pick your zone for your goal")
        card {
            for ((goal, text) in goals) Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { W(tr(goal), 15.0, FontWeight.SemiBold); W(tr(text), 12.0, color = Palette.body) }
            W(tr("No zone is right or wrong by itself. What matters is the mix across weeks, and that hard blocks are followed by real rest."), 13.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 4.dp))
        }
        NoticedCard("Good to know") { Claimed(Claim.PATTERN, tr("High strain often goes with lower recovery the next morning, but sleep, stress, alcohol and illness move recovery too. One doesn't simply cause the other."), 15.0) }
        MetricLinks("strain", "strainTarget", "recovery")
    }
}

private data class Level4(val name: String, val range: String, val detail: String, val top: Int)
private val levels = listOf(Level4("Light day", "0 – 7", "Everyday moving and easy activity. Lets the body rebuild.", 7), Level4("Moderate day", "7 – 12", "A steady workout or a busy day on your feet. Keeps fitness ticking over.", 12),
    Level4("Hard day", "12 – 17", "A tough session. Builds fitness when recovery allows it.", 17), Level4("All out", "17 – 21", "Races, very long or very intense days. Needs real recovery after.", 21))
private data class Aim(val label: String, val range: String, val recovery: Int, val color: Tone)
private val targets = listOf(Aim("Low recovery", "1 – 33%", 17, Palette.alert), Aim("Medium", "34 – 66%", 50, Palette.caution), Aim("High", "67 – 99%", 83, Palette.recoveryHigh))
private val goals = listOf("Getting fitter" to "Mostly optimal days, with a few overreaching days in a row, then easier days to absorb them.", "Keeping fitness" to "Mostly optimal, with restorative days when recovery drops.",
    "Before a race or big day" to "Taper: a week or so of mostly restorative days, keeping a little intensity.", "Unwell or very tired" to "Restorative until recovery comes back to your usual.")

/** "Read more": explainers that open over the page. */
@Composable
fun MetricLinks(vararg ids: String) = Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
    var open by remember { mutableStateOf<String?>(null) }
    val all = Learn.of(LocalContext.current).metrics
    Title("Read more", Modifier.padding(top = 8.dp))
    Column(Modifier.fillMaxWidth().card()) {
        ids.forEachIndexed { i, id ->
            val m = all.getValue(id)
            if (i > 0) Rule(Modifier.padding(start = 16.dp))
            Row(Modifier.fillMaxWidth().tap { open = id }.heightIn(min = 44.dp).padding(horizontal = 16.dp, vertical = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(tr(m.title), 15.0, FontWeight.SemiBold); W(tr(m.line), 12.0, color = Palette.text2, lines = 2) }; Glyph(Icon.FORWARD, 13.dp, Palette.text3, 2.dp)
            }
        }
    }
    open?.let { id -> FullSheet { MetricSheet(id) { open = null } } }
}

/** Your days by recovery and strain; the shaded band is the target. */
@Composable
private fun LoadChart(days: List<Paired>) = LeftToRight {
    val ar = isArabic; val blue = Palette.activity.now; val grid = Palette.text3.now.copy(alpha = 0.25f); val colors = Load.entries.associateWith { it.color.now }
    val about = tr("Strain against recovery for the last 30 days. The shaded band is the target.")
    Column {
        W(tr("Strain"), 11.0, color = Palette.text2, lines = 1)
        BoxWithConstraints(Modifier.padding(top = 4.dp).fillMaxWidth().height(170.dp).semantics { contentDescription = about }) {
            val wide = maxWidth - 26.dp; val h = maxHeight - 18.dp
            fun x(r: Int) = wide * (r / 100f)
            fun y(s: Double) = h * (1 - s / 21).toFloat()
            Canvas(Modifier.matchParentSize()) {
                for (v in listOf(0, 5, 10, 15, 20)) drawLine(grid, Offset(0f, y(v.toDouble()).toPx()), Offset(wide.toPx(), y(v.toDouble()).toPx()), 0.6.dp.toPx())
                for (v in 0..100 step 25) drawLine(grid, Offset(x(v).toPx(), 0f), Offset(x(v).toPx(), h.toPx()), 0.6.dp.toPx())
                val steps = 0..100 step 5
                drawPath(Path().apply {
                    steps.forEach { r -> val p = Offset(x(r).toPx(), y(StrainPlanner.target(r).endInclusive).toPx()); if (r == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }
                    steps.reversed().forEach { lineTo(x(it).toPx(), y(StrainPlanner.target(it).start).toPx()) }; close()
                }, blue.copy(alpha = 0.18f))
                for (d in days) drawCircle(colors.getValue(Load.of(d.strain, d.recovery)), 4.dp.toPx(), Offset(x(d.recovery).toPx(), y(d.strain).toPx()))
            }
            for (v in listOf(0, 5, 10, 15, 20)) At(maxWidth - 11.dp, y(v.toDouble())) { W("$v", 10.5, color = Palette.text2, lines = 1) }
            for (v in 0..100 step 25) At(x(v), maxHeight - 6.dp, if (v == 0) 0f else 0.5f) { W("$v", 10.5, color = Palette.text2, lines = 1) }
            if (days.isEmpty()) Box(Modifier.matchParentSize(), Alignment.Center) { W(tr("Your days will show here once the band has a few."), 12.0, color = Palette.text3) }
            // The latest of any at the same recovery.
            val at = days.sortedByDescending { it.day.day.t }.distinctBy { it.recovery }.sortedBy { it.recovery }
            val word = tr("Strain")
            Scrub(at.map { x(it.recovery) to y(it.strain) }, h, color = { colors.getValue(Load.of(at[it].strain, at[it].recovery)) }) { i -> Reading(word + " " + decimal(at[i].strain) + " · " + percent(at[i].recovery.toDouble()), dayTitle(at[i].day.day, ar)) }
        }
        W(tr("Recovery %"), 11.0, color = Palette.text2, modifier = Modifier.padding(top = 4.dp).align(Alignment.CenterHorizontally), lines = 1)
    }
}

/** Max heart rate (automatic or yours) and zones set by hand. Changes save as you make them. */
@Composable
fun HeartZonesPage(resting: Double, age: Int, highestSeen: Double?) = InnerPage("Heart rate settings", side = 20.dp) {
    val c = LocalChoices.current
    val own = c.maxHR; val hand = c.zoneBounds
    val formula = HeartZones.ageMax(age)
    val z = HeartZones(resting.rounded(), HeartZones.maxHR(age, own.takeIf { it > 0 }, highestSeen), hand)
    @Composable fun note(t: String, size: Double, top: Int) = W(t, size, color = Palette.body, modifier = Modifier.padding(top = top.dp))
    W(tr("Heart rate zones"), 26.0, FontWeight.Medium, modifier = Modifier.padding(top = 20.dp).semantics { heading() })
    note(tr(if (hand == null) "Karvonen method: each zone is a share of your heart-rate reserve (max minus resting), from 50 % for zone 1 to 90 % for zone 5. Zones follow your resting heart rate as it changes." else "Manual zones stay as you set them. Each zone starts at the bpm shown."), 15.0, 12)
    Row(Modifier.padding(top = 26.dp), Arrangement.spacedBy(14.dp)) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp)) { Caps(tr("Resting HR"), 12.0, Palette.text2); Filled(bpm(resting), false, Modifier.fillMaxWidth()) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp)) {
            Caps(tr("Max HR"), 12.0, Palette.text2)
            if (own > 0) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                StepKey(Icon.MINUS, tr("Lower max heart rate")) { c.maxHR = maxOf(120.0, own - 1) }; Filled(bpm(own), true, Modifier.weight(1f)); StepKey(Icon.PLUS, tr("Raise max heart rate")) { c.maxHR = minOf(230.0, own + 1) }
            } else Filled(bpm(z.maxHR), false, Modifier.fillMaxWidth())
        }
    }
    Flip("Set my own max heart rate", own > 0, 22) { c.maxHR = if (it) HeartZones.maxHR(age, null, highestSeen) else 0.0 }
    note(if (own > 0) tr("Your own number is used for zones, strain and calories.") else if (highestSeen != null && highestSeen > formula) tr("Automatic: the highest heart rate your band has seen (%@), because it's above the age formula (%@).", bpm(highestSeen), bpm(formula))
        else tr("Automatic: the age formula 208 − 0.7 × age (%@), until the band sees a higher heart rate. A max from a hard test is more accurate.", bpm(formula)), 14.0, 8)
    Flip("Set zones by hand", hand != null, 26) { c.zoneBounds = if (it) z.lowerBounds else null }
    Row(Modifier.fillMaxWidth().padding(top = 28.dp, bottom = 6.dp)) { Caps(tr("Zone"), 11.5, Palette.text2, Modifier.weight(1f)); for (t in listOf("Zone min", "Zone max")) Box(Modifier.weight(1f), Alignment.Center) { Caps(tr(t), 11.5, Palette.text2, lines = 1) } }
    for (i in 4 downTo 0) Row(Modifier.fillMaxWidth().padding(vertical = 5.dp).height(46.dp), Arrangement.spacedBy(10.dp)) {
        val color = zoneTints[i]
        val fade = listOf(color.copy(alpha = 0.28f), Color.Transparent).let { if (isArabic) it.reversed() else it }
        Row(Modifier.weight(1f).fillMaxHeight().background(Brush.horizontalGradient(fade)), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Box(Modifier.width(4.dp).fillMaxHeight().background(color)); W(tr("Zone %lld", i + 1), 15.0, FontWeight.SemiBold, lines = 1) }
        if (hand != null) Row(Modifier.weight(1f).background(Palette.text.now.copy(alpha = 0.10f), RoundedCornerShape(10.dp)), verticalAlignment = Alignment.CenterVertically) {
            val low = if (i == 0) z.restingHR + 1 else hand[i - 1] + 1
            val high = maxOf(low, if (i == 4) z.maxHR - 1 else hand[i + 1] - 1)
            fun put(v: Double) { c.zoneBounds = hand.toMutableList().also { it[i] = v } }
            StepKey(Icon.MINUS, tr("Lower zone %lld start", i + 1)) { put(maxOf(low, hand[i] - 1)) }
            Box(Modifier.weight(1f), Alignment.Center) { W("${hand[i].roundedInt()}", 16.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1) }
            StepKey(Icon.PLUS, tr("Raise zone %lld start", i + 1)) { put(minOf(high, hand[i] + 1)) }
        } else Filled("${z.lowerBounds[i].roundedInt()}", false, Modifier.weight(1f))
        Filled("${z.upperBounds[i].roundedInt()}", false, Modifier.weight(1f))
    }
}

@Composable
private fun Flip(title: String, on: Boolean, top: Int, change: (Boolean) -> Unit) = Row(Modifier.padding(top = top.dp).fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Caps(tr(title), 13.0, modifier = Modifier.weight(1f)); Switch(on, Palette.recoveryHigh, change) }
@Composable
private fun Filled(text: String, yours: Boolean, modifier: Modifier) = Box(modifier.height(46.dp).background(if (yours) Palette.text.now.copy(alpha = 0.10f) else Color.Transparent, RoundedCornerShape(10.dp)).border(1.dp, Palette.text.now.copy(alpha = 0.25f), RoundedCornerShape(10.dp)), Alignment.Center) { W(text, 17.0, FontWeight.SemiBold, if (yours) Palette.text else Palette.text2, face = Face.NUMBER, lines = 1) }
@Composable
private fun StepKey(icon: Icon, label: String, tap: () -> Unit) = Box(Modifier.size(34.dp, 46.dp).tap(label, onClick = tap), Alignment.Center) { Glyph(icon, 14.dp, Palette.text, 2.6.dp) }
