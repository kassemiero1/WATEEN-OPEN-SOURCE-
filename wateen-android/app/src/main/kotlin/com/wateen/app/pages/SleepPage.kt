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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.home.readAt
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.SleepGoal
import com.wateen.shared.health.*
import com.wateen.shared.intake.CaffeineDose
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.ceil

// SleepPage.swift.

/** What the Sleep page shows for one day. [label] is null for today. */
data class SleepReading(
    val now: Moment, val label: Moment? = null, val night: SleepNight? = null, val score: SleepScore? = null, val need: Double = 8.0, val parts: NightNeed? = null,
    /** The 30 nights before the one on show. */
    val prior: List<SleepNight> = emptyList(), val detail: SleepDetail = SleepDetail(), val hrvReady: Boolean = false, val nightsLeft: Int = 0,
    val skinBase: Double? = null, val nap: Nap? = null, val doses: List<CaffeineDose> = emptyList(),
)

internal fun List<Double>.mean(): Double? = if (isEmpty()) null else average()

@Composable
fun SleepPage(r: SleepReading, share: (() -> Unit)? = null) {
    if (LocalChoices.current.newDesign) return NewSleep(r, share)
    val go = LocalGo.current
    var info by remember { mutableStateOf<SleepInfo?>(null) }
    val title = r.label?.let { dayTitle(it, isArabic) } ?: tr("Today")
    InnerPage(title, trailing = {
        if (share != null) RingButton(Icon.SHARE, tr("Share last night"), share)
        RingButton(Icon.INFO, tr("About sleep")) { go("guide/sleep") }
    }) {
        val night = r.night
        Box(Modifier.fillMaxWidth().padding(top = 8.dp), Alignment.Center) { Box(Modifier.tap(tr("Trend view")) { go("trend/SLEEP_SCORE/month") }) { SleepRing(r.score?.score?.coerceIn(0, 100)) } }
        Spacer(Modifier.height(30.dp))
        Contributors(r)
        Column(Modifier.padding(top = 34.dp).padding(horizontal = 8.dp), Arrangement.spacedBy(2.dp)) {
            BigHeading("Last Night's Sleep")
            W(if (r.label == null) tr("Today vs. prior 30 days") else tr("%@ vs. prior 30 days", title), 15.0)
        }
        if (night == null) BigCard(Modifier.padding(top = 16.dp), 16.dp, 16.dp) { PendingNote(tr("Wear the band tonight. After the first night you'll see stages and time asleep. Patterns need about two weeks.")) }
        else {
            val before = r.detail.week.dropLast(1)
            val open = { i: SleepInfo -> info = i }
            HoursCard(night, r.prior, r.detail.heart, open)
            NeededCard(night, r, before.mapNotNull { it.hoursPercent }.mean(), open)
            ConsistencyCard(r.detail.week, r.score?.regularity, before.mapNotNull { it.consistency }.mean(), open)
            EfficiencyCard(night, r.prior.map { it.efficiency * 100 }.mean(), open)
            StressCard(night, r.detail.stress, r.hrvReady, before.mapNotNull { it.stress?.highPercent }.mean(), open)
        }
        if (r.detail.week.any { it.night != null }) {
            Title("Weekly Trends", Modifier.padding(top = 34.dp, bottom = 10.dp).padding(horizontal = 4.dp))
            Weekly(r.detail.week)
        }
        if (r.label == null) More(r)
    }
    info?.let { InfoSheet(it) { info = null } }
}

@Composable
internal fun InfoSheet(i: SleepInfo, close: () -> Unit) = TallSheet(close, 0.55f) { Column(Modifier.padding(top = 14.dp), Arrangement.spacedBy(16.dp)) { W(tr(i.title), 24.0, FontWeight.SemiBold); i.text.forEach { Para(it) } } }

@Composable
internal fun SleepRing(score: Int?) {
    val about = tr("Sleep performance") + ", " + (score?.let { "$it%" } ?: tr("No night yet"))
    Box(Modifier.clearAndSetSemantics { contentDescription = about }) {
        Dial(score?.let { it / 100.0 }, Palette.sleep, 244.dp, 16.dp) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                RingMark()
                Spacer(Modifier.height(2.dp))
                DialNumber(score?.toString(), "%", 66.0)
                Caps(tr("Sleep performance"), 12.5, modifier = Modifier.padding(top = 4.dp).widthIn(max = 150.dp), align = TextAlign.Center)
                Spacer(Modifier.height(14.dp))
                LevelBars(score?.let { Level.of(it.toDouble(), 85.0, 70.0) })
            }
        }
    }
}

@Composable
private fun Contributors(r: SleepReading) = RingCard {
    val stress = r.night?.let { StressShares.of(r.detail.stress, it.inBed, it.outOfBed)?.highPercent }
    val go = LocalGo.current
    @Composable fun row(title: String, m: TrendMetric, icon: Icon, value: Double?, level: Level?) = Row(Modifier.fillMaxWidth().tap(tr("Trend view")) { go("trend/${m.name}/month") }.height(66.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.width(24.dp), Alignment.Center) { Glyph(icon, 19.dp, Palette.text2, 1.4.dp) }
        Caps(tr(title), 10.3, modifier = Modifier.padding(horizontal = 10.dp).weight(1f), lines = 1, shrinkTo = 0.75)
        LevelBars(level)
        Box(Modifier.padding(start = 10.dp).widthIn(min = 58.dp), Alignment.CenterEnd) { W(value?.let(::percent) ?: "—", 22.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }
    }
    row("Hours vs. needed", TrendMetric.HOURS_NEEDED, Icon.MOON_SLEEP, r.score?.hours, r.score?.let { Level.of(it.hours, 85.0, 70.0) }); Rule()
    row("Sleep consistency", TrendMetric.CONSISTENCY, Icon.MOON_CIRCLE, r.score?.regularity, r.score?.regularity?.let { Level.of(it, 80.0, 70.0) }); Rule()
    row("Sleep efficiency", TrendMetric.EFFICIENCY, Icon.BED, r.score?.efficiency, r.score?.let { Level.of(it.efficiency, 85.0, 70.0) }); Rule()
    row("High sleep stress", TrendMetric.SLEEP_STRESS, Icon.GAUGE, stress, stress?.let(Level::stress))
    Row(Modifier.padding(top = 8.dp).fillMaxWidth().height(32.dp).background(SleepTint.inset.now, RoundedCornerShape(10.dp)).padding(horizontal = 12.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) {
        for (l in Level.entries) Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(12.dp, 4.dp).background(l.tone.now, CircleShape)); W(tr(l.word), 13.0, color = Palette.text2, lines = 1)
        }
    }
}

@Composable
internal fun CardHead(title: String, open: (() -> Unit)?) = Row(Modifier.fillMaxWidth().heightIn(min = 32.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
    Caps(tr(title), 12.0, modifier = Modifier.weight(1f))
    if (open != null) InfoMark(tr("About %@", tr(title)), open)
}

/** "SLEEP NEEDED ........ 7:56" */
@Composable
internal fun Amount(title: String, minutes: Double, spread: Boolean = true) = Row(if (spread) Modifier.fillMaxWidth() else Modifier, if (spread) Arrangement.SpaceBetween else Arrangement.spacedBy(18.dp), Alignment.CenterVertically) {
    Caps(tr(title), 11.3, Palette.text2, lines = 1); W(clock(minutes), 17.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
}

private val stages = listOf(SleepStage.AWAKE, SleepStage.LIGHT, SleepStage.DEEP, SleepStage.REM)
internal fun SleepNight.of(s: SleepStage) = minutes[s] ?: 0.0
internal fun stageName(s: SleepStage) = when (s) { SleepStage.AWAKE -> "Awake"; SleepStage.LIGHT -> "Light"; SleepStage.DEEP -> "SWS (deep)"; SleepStage.REM -> "REM" }
@Composable internal fun stageColor(s: SleepStage) = when (s) { SleepStage.AWAKE -> Palette.text2.now; SleepStage.LIGHT -> StageTint.light; SleepStage.DEEP -> StageTint.deep; SleepStage.REM -> StageTint.rem }

@Composable
private fun HoursCard(night: SleepNight, prior: List<SleepNight>, heart: List<HeartPoint>, open: (SleepInfo) -> Unit) = BigCard(Modifier.padding(top = 16.dp)) {
    CardHead("Hours of sleep") { open(SleepInfo.HOURS) }
    Spacer(Modifier.height(4.dp))
    Versus(night.asleepMinutes, prior.map { it.asleepMinutes }.mean()) { clock(it) }
    Spacer(Modifier.height(16.dp))
    NightHeart(heart, night.inBed, night.outOfBed)
    Rule(Modifier.padding(top = 14.dp))
    StageRows(night, prior)
}

/** Each stage beside your usual share of it, then deep and REM together. */
@Composable
internal fun ColumnScope.StageRows(night: SleepNight, prior: List<SleepNight>, /** The stage's colour, as the key to the chart above. */ dots: Boolean = false) {
    val total = stages.sumOf { night.of(it) }
    val dash = Palette.text2.now
    Row(Modifier.padding(top = 22.dp).fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Canvas(Modifier.size(11.dp, 13.dp)) { drawRoundRect(dash, cornerRadius = CornerRadius(2.dp.toPx()), style = Stroke(1.5.dp.toPx(), pathEffect = dashes(3.dp.toPx(), 2.dp.toPx()))) }
        Caps(tr("Typical range"), 11.3, Palette.text2, Modifier.weight(1f), lines = 1)
        Caps(tr("Duration"), 11.3, Palette.text2, lines = 1)
        W(clock(total), 17.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
    }
    for (s in stages) {
        val share = if (total > 0) night.of(s) / total else 0.0
        Column(Modifier.padding(top = 18.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp)) {
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                if (dots) Box(Modifier.size(12.dp).background(stageColor(s), CircleShape)) else Box(Modifier.size(24.dp).border(2.dp, Palette.text.now, CircleShape))
                Caps(tr(stageName(s)), 11.3, lines = 1)
                W(percent(share * 100), 13.0, FontWeight.SemiBold, tint = stageColor(s), modifier = Modifier.weight(1f), lines = 1)
                W(clock(night.of(s)), 17.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
            }
            ShareBar(share, stageColor(s), usualRange(prior, s))
        }
    }
    Rule(Modifier.padding(top = 22.dp))
    val rest = night.of(SleepStage.DEEP) + night.of(SleepStage.REM)
    val usual = prior.map { it.of(SleepStage.DEEP) + it.of(SleepStage.REM) }.mean()
    Row(Modifier.padding(top = 22.dp).fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Box(Modifier.size(12.dp).background(Brush.linearGradient(listOf(StageTint.deep, StageTint.rem)), RoundedCornerShape(2.dp)))
        Caps(tr("Restorative sleep"), 11.3, modifier = Modifier.weight(1f))
        LeftToRight {
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    W(clock(rest), 20.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
                    if (usual != null && kotlin.math.abs(rest - usual) >= 1) Glyph(if (rest > usual) Icon.UP else Icon.DOWN, 9.dp, if (rest > usual) SleepTint.optimal else SleepTint.poor)
                }
                if (usual != null) W(clock(usual), 13.0, FontWeight.SemiBold, Palette.text2, lines = 1)
            }
        }
    }
}

/** Your usual share of the night in this stage: mean ± 1 SD over the prior nights (3 or more). */
private fun usualRange(prior: List<SleepNight>, s: SleepStage): ClosedFloatingPointRange<Double>? {
    val shares = prior.mapNotNull { n -> stages.sumOf { n.of(it) }.takeIf { it > 0 }?.let { n.of(s) / it } }
    if (shares.size < 3) return null
    val m = Stats.mean(shares) ?: return null
    val sd = Stats.sd(shares) ?: return null
    return maxOf(0.0, m - sd)..minOf(1.0, m + maxOf(sd, 0.01))
}

/** Heart rate through the night: a line with a soft fill, dashed lines at bedtime and wake-up. */
@Composable
internal fun NightHeart(points: List<HeartPoint>, inBed: Moment, outOfBed: Moment) {
    val start = minOf((points.firstOrNull()?.time ?: inBed).t, inBed.t - 600)
    val end = maxOf((points.lastOrNull()?.time ?: outOfBed).t, outOfBed.t + 600)
    val top = maxOf(90.0, ceil((points.maxOfOrNull { it.bpm } ?: 90.0) / 20) * 20)
    val color = Palette.sleep.now; val ink = Palette.text.now
    val about = tr("Heart rate through the night") + if (points.isEmpty()) "" else ", " + tr("Lowest %@, highest %@", bpm(points.minOf { it.bpm }), bpm(points.maxOf { it.bpm }))
    LeftToRight {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            BoxWithConstraints(Modifier.fillMaxWidth().height(160.dp)) {
                val w = maxWidth - 30.dp; val h = 160.dp
                fun x(t: Double) = 30.dp + w * ((t - start) / maxOf(1.0, end - start)).toFloat()
                fun y(v: Double) = h * (1 - (v - 30) / (top - 30)).toFloat()
                Box(Modifier.matchParentSize().clearAndSetSemantics { contentDescription = about }) {
                    Canvas(Modifier.matchParentSize()) {
                        if (points.size > 1) {
                            val line = Path().apply { points.forEachIndexed { i, p -> if (i == 0) moveTo(x(p.time.t).toPx(), y(p.bpm).toPx()) else lineTo(x(p.time.t).toPx(), y(p.bpm).toPx()) } }
                            val fill = Path().apply { addPath(line); lineTo(x(points.last().time.t).toPx(), size.height); lineTo(x(points.first().time.t).toPx(), size.height); close() }
                            drawPath(fill, Brush.verticalGradient(listOf(color.copy(alpha = 0.28f), color.copy(alpha = 0f)), y(points.maxOf { it.bpm }).toPx(), size.height))
                            drawPath(line, color, style = Stroke(1.3.dp.toPx(), join = StrokeJoin.Round))
                        }
                        for (t in listOf(inBed, outOfBed)) {
                            val at = x(t.t).toPx()
                            drawLine(ink.copy(alpha = 0.8f), Offset(at, 0f), Offset(at, size.height), 1.dp.toPx(), pathEffect = dashes(3.dp.toPx(), 3.dp.toPx()))
                            drawCircle(ink, 3.dp.toPx(), Offset(at, size.height))
                        }
                    }
                    var t = 30
                    while (t <= top) { At(10.dp, y(t.toDouble())) { W("$t", 11.0, FontWeight.SemiBold, Palette.text2, lines = 1) }; t += 20 }
                }
                Scrub(points.map { x(it.time.t) to y(it.bpm) }, h, color = { color }, ticks = false) { Reading(bpm(points[it].bpm), timeText(points[it].time, isArabic)) }
            }
            BoxWithConstraints(Modifier.fillMaxWidth().height(16.dp)) {
                val wide = maxWidth
                for (t in listOf(inBed, outOfBed)) At((30.dp + (wide - 30.dp) * ((t.t - start) / maxOf(1.0, end - start)).toFloat()).coerceIn(40.dp, wide - 40.dp), 8.dp) { W(timeText(t, isArabic), 12.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1) }
            }
        }
    }
    if (points.size < 2) W(tr("The night's heart rate shows here when the band's history for the night is stored."), 12.0, color = Palette.text3, modifier = Modifier.padding(top = 6.dp))
}

@Composable
private fun NeededCard(night: SleepNight, r: SleepReading, usual: Double?, open: (SleepInfo) -> Unit) = BigCard(Modifier.padding(top = 16.dp)) {
    CardHead("Hours vs. needed") { open(SleepInfo.NEEDED) }
    r.score?.let { Spacer(Modifier.height(4.dp)); Versus(it.hours, usual, format = ::percent) }
    NeedParts(night, r)
}

/** What you slept over what you needed, and where the need came from. */
@Composable
internal fun ColumnScope.NeedParts(night: SleepNight, r: SleepReading) {
    val hours = night.asleepMinutes / 60
    val base = r.parts?.base ?: LocalChoices.current.sleepNeed
    // The breakdown adds up to the need shown: a nap is whatever it took off (naps come off in full).
    val strain = r.parts?.strain ?: 0.0; val debt = r.parts?.debt ?: 0.0
    val nap = maxOf(0.0, base + strain + debt - r.need)
    val scale = maxOf(hours, r.need, 0.1)
    val sleep = Palette.sleep.now; val ink = Palette.text.now; val blue = SleepTint.need.now
    LeftToRight {
        Column(Modifier.padding(top = 14.dp).padding(horizontal = 8.dp), Arrangement.spacedBy(10.dp)) {
            Amount("Hours of sleep", hours * 60, spread = false)
            Canvas(Modifier.fillMaxWidth().height(15.dp)) {
                val w = size.width * (hours / scale).toFloat()
                drawRoundRect(Brush.horizontalGradient(listOf(sleep.copy(alpha = 0.05f), sleep), 0f, w), size = Size(w, size.height), cornerRadius = CornerRadius(5.dp.toPx()))
            }
            Canvas(Modifier.padding(top = 14.dp).fillMaxWidth().height(15.dp)) {
                val w = size.width * (r.need / scale).toFloat()
                val added = size.width * (maxOf(0.0, r.need - base) / scale).toFloat()
                val box = Path().apply { addRoundRect(androidx.compose.ui.geometry.RoundRect(0f, 0f, w, size.height, CornerRadius(5.dp.toPx()))) }
                drawContext.canvas.save(); drawContext.canvas.clipPath(box)
                drawRect(Brush.horizontalGradient(listOf(ink.copy(alpha = 0.03f), ink.copy(alpha = 0.25f)), 0f, w - added), size = Size(w - added, size.height))
                drawRect(blue, Offset(w - added, 0f), Size(added, size.height))
                drawContext.canvas.restore()
            }
            Amount("Sleep needed", r.need * 60)
        }
    }
    @Composable fun part(color: Color, title: String, value: String) = Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Box(Modifier.size(14.dp).background(color, RoundedCornerShape(3.dp)))
        W(tr(title), 15.0, modifier = Modifier.weight(1f)); LeftToRight { W(value, 15.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1) }
    }
    val least = 1.0 / 60
    Column(Modifier.padding(top = 18.dp).fillMaxWidth().background(SleepTint.inset.now, RoundedCornerShape(12.dp)).padding(16.dp), Arrangement.spacedBy(12.dp)) {
        part(ink.copy(alpha = 0.25f), "Your baseline", clock(base * 60))
        if (strain >= least) part(blue, "Recent strain", "+" + clock(strain * 60))
        if (debt >= least) part(blue, "Sleep debt", "+" + clock(debt * 60))
        if (nap >= least) part(sleep, "Recent nap", "−" + clock(nap * 60))
    }
}

@Composable
internal fun ConsistencyCard(week: List<SleepWeekDay>, value: Double?, usual: Double?, open: (SleepInfo) -> Unit, modifier: Modifier = Modifier.padding(top = 16.dp), number: Boolean = true) = BigCard(modifier) {
    val cal = remember { Cal() }
    /** Minutes after 9 PM, so a night reads from evening down to morning. */
    fun pos(m: Moment) = ((cal.minuteOfDay(m) - 21 * 60 + 1440) % 1440).toDouble()
    val days = week.takeLast(5)
    val earlier = days.dropLast(1).mapNotNull { it.night }
    val usualTimes = listOfNotNull(earlier.map { pos(it.inBed) }.mean(), earlier.map { pos(it.outOfBed) }.mean())
    val ink = Palette.text.now; val sleep = Palette.sleep.now
    CardHead("Sleep consistency") { open(SleepInfo.CONSISTENCY) }
    Row(Modifier.padding(top = 4.dp).fillMaxWidth(), Arrangement.SpaceBetween, Alignment.Bottom) {
        if (value != null && !number) Spacer(Modifier) else if (value != null) Versus(value, usual, format = ::percent) else W(tr("Needs two earlier nights"), 15.0, color = Palette.text2)
        Row(Modifier.padding(bottom = 4.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Canvas(Modifier.size(22.dp, 2.dp)) { drawLine(ink, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), 1.5.dp.toPx(), pathEffect = dashes(4.dp.toPx(), 3.dp.toPx())) }
            Caps(tr("Usual bed/wake time"), 10.5)
        }
    }
    val about = tr("Bed and wake times, last 5 nights")
    LeftToRight {
        BoxWithConstraints(Modifier.padding(top = 18.dp).fillMaxWidth().height(230.dp).clearAndSetSemantics { contentDescription = about }) {
            val left = 40.dp; val h = 204.dp; val wide = maxWidth
            val col = (wide - left) / maxOf(1, days.size)
            fun y(m: Double) = h * (m.coerceIn(0.0, 960.0) / 960).toFloat()
            fun x(i: Int) = left + col * (i + 0.5f)
            Canvas(Modifier.matchParentSize()) {
                for (i in 0..4) drawLine(ink.copy(alpha = 0.1f), Offset(left.toPx(), h.toPx() * i / 4), Offset(size.width, h.toPx() * i / 4), 1.dp.toPx())
                for (m in usualTimes) drawLine(ink.copy(alpha = 0.7f), Offset(left.toPx(), y(m).toPx()), Offset(size.width, y(m).toPx()), 1.5.dp.toPx(), pathEffect = dashes(4.dp.toPx(), 3.dp.toPx()))
                days.forEachIndexed { i, d -> d.night?.let { n ->
                    val a = y(pos(n.inBed)).toPx(); val b = y(pos(n.outOfBed)).toPx()
                    drawRoundRect(if (i == days.lastIndex) sleep else ink.copy(alpha = 0.3f), Offset(x(i).toPx() - 7.5.dp.toPx(), a), Size(15.dp.toPx(), maxOf(4.dp.toPx(), b - a)), CornerRadius(3.dp.toPx()))
                } }
            }
            for (i in 0..4) At(18.dp, h * (i / 4f)) { W(hour(cal.startOfDay(week.last().day) + ((21 + i * 4) % 24) * 3600.0, isArabic), 11.0, FontWeight.SemiBold, Palette.text2, lines = 1) }
            days.forEachIndexed { i, d ->
                val last = i == days.lastIndex
                val n = d.night
                if (last && n != null) for ((t, dy) in listOf(n.inBed to (-14).dp, n.outOfBed to 14.dp)) At(maxOf(left + 40.dp, x(i) - 6.dp), y(pos(t)) + dy) {
                    Box(Modifier.background(cardTop.now, RoundedCornerShape(4.dp)).padding(horizontal = 4.dp)) { W(timeText(t, isArabic), 13.0, FontWeight.Bold, Palette.sleep, face = Face.NUMBER, lines = 1) }
                }
                At(x(i), h + 16.dp) { W(weekday(d.day, isArabic, true), if (isArabic) 12.0 else 13.0, color = if (last) Palette.text else Palette.text2, lines = 1) }
            }
        }
    }
}

/** Where each wake bout of 2 minutes or more starts, as a share of the night. */
private fun wakeMarks(s: List<SleepStage>): List<Double> {
    var i = s.indexOfFirst { it != SleepStage.AWAKE }
    if (i < 0) return emptyList()
    val out = mutableListOf<Double>()
    while (i < s.size) {
        if (s[i] != SleepStage.AWAKE) { i++; continue }
        var j = i
        while (j < s.size && s[j] == SleepStage.AWAKE) j++
        if (j - i >= 4 && j < s.size) out += i / s.size.toDouble()
        i = j
    }
    return out
}

@Composable
private fun EfficiencyCard(night: SleepNight, usual: Double?, open: (SleepInfo) -> Unit) = BigCard(Modifier.padding(top = 16.dp)) {
    CardHead("Sleep efficiency") { open(SleepInfo.EFFICIENCY) }
    Spacer(Modifier.height(4.dp))
    Versus(night.efficiency * 100, usual, format = ::percent)
    WakeBars(night)
}

/** The night with each time you woke marked on it. */
@Composable
internal fun ColumnScope.WakeBars(night: SleepNight) {
    val marks = remember(night) { wakeMarks(night.stages) }
    val sleep = Palette.sleep.now; val ink = Palette.text.now; val ground = cardTop.now
    LeftToRight {
        Column(Modifier.padding(top = 14.dp).padding(horizontal = 8.dp), Arrangement.spacedBy(10.dp)) {
            Amount("Asleep", night.asleepMinutes)
            for (asleep in listOf(true, false)) Canvas(Modifier.padding(top = if (asleep) 0.dp else 14.dp).fillMaxWidth().height(15.dp)) {
                if (asleep) drawRoundRect(sleep, cornerRadius = CornerRadius(5.dp.toPx())) else hatch(ink, 5.dp.toPx())
                for (m in marks) drawRect(if (asleep) ground else ink, Offset(size.width * m.toFloat(), 0f), Size(2.dp.toPx(), size.height))
            }
            Amount("Awake", night.of(SleepStage.AWAKE))
        }
    }
    Rule(Modifier.padding(top = 20.dp))
    Row(Modifier.padding(top = 20.dp).fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Box(Modifier.size(14.dp).background(Palette.text2.now, RoundedCornerShape(3.dp)))
        Caps(tr("Wake events"), 11.3, modifier = Modifier.weight(1f)); W("${night.wakeups}", 20.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
    }
}

@Composable
private fun StressCard(night: SleepNight, points: List<StressPoint>, ready: Boolean, usual: Double?, open: (SleepInfo) -> Unit) = BigCard(Modifier.padding(top = 16.dp)) {
    val s = StressShares.of(points, night.inBed, night.outOfBed)
    CardHead("Sleep stress") { open(SleepInfo.STRESS) }
    if (s != null) { Spacer(Modifier.height(4.dp)); Versus(s.high / s.total * 100, usual, higherIsBetter = false, format = ::percent) }
    NightStressLevels(night, points, ready)
}

/** The night's stress, and how long each level lasted. */
@Composable
internal fun ColumnScope.NightStressLevels(night: SleepNight, points: List<StressPoint>, ready: Boolean) {
    val s = StressShares.of(points, night.inBed, night.outOfBed)
    if (s == null) { Spacer(Modifier.height(8.dp)); PendingNote(tr(if (ready) "No still readings were stored for last night yet." else "Sleep stress needs your HRV baseline, which takes a few nights with the band.")); return }
    Spacer(Modifier.height(14.dp))
    NightStress(points, night.inBed, night.outOfBed)
    @Composable fun level(title: String, minutes: Double, tone: Tone, top: Dp) = Column(Modifier.padding(top = top).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Caps(tr(title), 11.3, lines = 1); W(percent(minutes / s.total * 100), 13.0, FontWeight.SemiBold, tone, modifier = Modifier.weight(1f), lines = 1)
            W(clock(minutes), 17.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
        }
        ShareBar(minutes / s.total, tone.now, radius = 5.dp)
    }
    level("High", s.high, SleepTint.poor, 24.dp); level("Medium", s.medium, SleepTint.optimal, 18.dp); level("Low", s.low, SleepTint.stressLow, 18.dp)
}

/** Stress 0 to 3 through the night, the time in bed shaded with a moon over it. */
@Composable
internal fun NightStress(points: List<StressPoint>, inBed: Moment, outOfBed: Moment) {
    val start = (points.firstOrNull()?.time ?: inBed).t
    val end = maxOf((points.lastOrNull()?.time ?: outOfBed).t, start + 60)
    val ink = Palette.text.now; val sleep = Palette.sleep.now
    val high = SleepTint.poor.now; val medium = SleepTint.optimal.now; val low = SleepTint.stressLow.now
    var picked by remember { mutableStateOf<Int?>(null) }
    val about = tr("Stress through the night")
    LeftToRight {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            BoxWithConstraints(Modifier.fillMaxWidth().height(210.dp)) {
                val left = 34.dp; val w = maxWidth - left; val h = 180.dp
                fun x(t: Double) = left + w * ((t - start) / (end - start)).toFloat()
                fun y(v: Double) = 30.dp + h * (1 - v / 3).toFloat()
                Box(Modifier.matchParentSize().clearAndSetSemantics { contentDescription = about }) {
                    Canvas(Modifier.matchParentSize()) {
                        val a = x(inBed.t).toPx(); val b = x(outOfBed.t).toPx()
                        drawRect(ink.copy(alpha = 0.05f), Offset(a, 30.dp.toPx()), Size(maxOf(0f, b - a), h.toPx()))
                        for (i in 0..3) drawLine(ink.copy(alpha = 0.1f), Offset(left.toPx(), y(i.toDouble()).toPx()), Offset(size.width, y(i.toDouble()).toPx()), 1.dp.toPx())
                        drawLine(sleep, Offset(a, 30.dp.toPx()), Offset(b, 30.dp.toPx()), 2.5.dp.toPx())
                        val line = Path(); var on = false; var least = 3.0; var most = 0.0
                        for (p in points) { val v = p.value; if (v == null) { on = false; continue }; least = minOf(least, v); most = maxOf(most, v)
                            if (on) line.lineTo(x(p.time.t).toPx(), y(v).toPx()) else { line.moveTo(x(p.time.t).toPx(), y(v).toPx()); on = true } }
                        drawPath(line, Brush.verticalGradient(listOf(high, medium, low), y(most).toPx(), y(least).toPx() + 1), if (picked == null) 1f else 0.35f, Stroke(2.dp.toPx(), join = StrokeJoin.Round))
                    }
                    At((x(inBed.t) + x(outOfBed.t)) / 2, 10.dp) { Glyph(Icon.MOON, 16.dp, Palette.text) }
                    for (i in 0..3) At(12.dp, y(i.toDouble())) { W("$i", 11.0, FontWeight.SemiBold, Palette.text2, lines = 1) }
                }
                Scrub(points.map { p -> p.value?.let { x(p.time.t) to y(it) } }, 30.dp + h, 30.dp, { i -> val v = points[i].value ?: 0.0; if (v >= 2) high else if (v >= 1) medium else low }, { picked = it }, false) { i ->
                    Reading(points[i].value?.let { decimal(it) }, timeText(points[i].readAt(Moment(end)), isArabic))
                }
            }
            Row(Modifier.fillMaxWidth().padding(start = 34.dp), Arrangement.SpaceBetween) {
                W(timeText(Moment(start), isArabic), 12.0, FontWeight.SemiBold, Palette.text2, face = Face.NUMBER, lines = 1)
                W(timeText(Moment(end), isArabic), 12.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
            }
        }
    }
}

@Composable
private fun Weekly(week: List<SleepWeekDay>) = Column(verticalArrangement = Arrangement.spacedBy(16.dp)) { for (c in sleepCharts(week)) TrendCard(c.title, c.place, c.content) }

@Composable
internal fun sleepCharts(week: List<SleepWeekDay>): List<WeekChart> {
    val days = week.map { it.day }
    val sleep = Palette.sleep.now; val need = SleepTint.optimal.now
    fun nights(f: (SleepNight) -> Double) = week.map { d -> d.night?.let(f) }
    return listOf(
        WeekChart("Sleep performance", "Sleep", TrendMetric.SLEEP_SCORE) { WeekBars(days, 100.0, week.map { it.score?.toDouble() }, ::percent) },
        WeekChart("Hours vs. needed (hours)", "Hours of sleep", TrendMetric.SLEEP_HOURS) {
            Keys(18.dp) { KeyMark(sleep, "Hours of sleep", true); KeyMark(need, "Sleep needed", true) }
            WeekLines(days, listOf(nights { it.asleepMinutes } to sleep, week.map { d -> d.need?.let { it * 60 } } to need)) { clock(it) }
        },
        WeekChart("Hours vs. needed (%)", "Hours vs. needed", TrendMetric.HOURS_NEEDED) { WeekBars(days, 100.0, week.map { it.hoursPercent }, ::percent) },
        WeekChart("Restorative sleep (hours)", "Restorative sleep", TrendMetric.RESTORATIVE) {
            Keys(18.dp) { KeyMark(StageTint.deep, "Deep sleep"); KeyMark(StageTint.rem, "REM sleep") }
            WeekStacks(days, week.map { d -> d.night?.let { listOf(it.of(SleepStage.REM) to StageTint.rem, it.of(SleepStage.DEEP) to StageTint.deep) } }) { s -> clock(s.sumOf { it.first }) }
        },
        WeekChart("Sleep consistency", "Consistency", TrendMetric.CONSISTENCY) { WeekBars(days, 100.0, week.map { it.consistency }, ::percent) },
        WeekChart("Time in bed", "Time in bed", TrendMetric.TIME_IN_BED) { WeekFloat(days, week.map { d -> d.night?.let { it.inBed to it.outOfBed } }) },
        WeekChart("Sleep efficiency", "Efficiency", TrendMetric.EFFICIENCY) { WeekLines(days, listOf(nights { it.efficiency * 100 } to sleep), format = ::percent) },
        WeekChart("Sleep debt", "Sleep debt", TrendMetric.SLEEP_DEBT) { WeekBars(days, null, week.map { d -> d.debt?.let { it * 60 } }, { clock(it) }) },
        WeekChart("Sleep stress", "Stress", TrendMetric.SLEEP_STRESS) {
            val high = SleepTint.poor.now; val medium = SleepTint.optimal.now; val low = SleepTint.stressLow.now
            Keys { KeyMark(high, "High"); KeyMark(medium, "Medium"); KeyMark(low, "Low") }
            Spacer(Modifier.height(14.dp))
            WeekStacks(days, week.map { d -> d.stress?.let { listOf(it.low to low, it.medium to medium, it.high to high) } }, true, SleepTint.poor) { clock(it.last().first) }
        },
    )
}

@Composable
private fun More(r: SleepReading) = Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(14.dp)) {
    Title("More from Wateen", Modifier.padding(horizontal = 4.dp))
    SleepCalibration(r)
    val night = r.night
    if (night != null) {
        QualityCard(night)
        BigCard(top = 16.dp, bottom = 16.dp) {
            Caps(tr("Stages through the night"), 11.3)
            Spacer(Modifier.height(10.dp))
            StagesChart(night)
        }
        BodyTiles(r, night)
    }
    Tonight(r)
}

@Composable
internal fun SleepCalibration(r: SleepReading) = CalibrationStrip(3, 3 - r.nightsLeft, "Wear the band to sleep for %lld more nights to learn your sleep need and regularity.")

/** Where the night's numbers come from, and what to trust. */
@Composable
internal fun QualityCard(night: SleepNight) {
    NoticedCard { Claimed(Claim.ESTIMATE, qualityNote(night, LocalWords.current) ?: tr(when {
            night.liveOnly == true -> "Measured from live heart rate only (the band's history isn't available), so sleep times and stages are rougher than usual."
            night.source == "whoop" -> "Imported from Whoop: these are Whoop's numbers."
            night.source == "apple" -> "Imported from Apple Health: these are its sleep stages."
            else -> "Stages are estimated from heart rate, HRV and stillness, not brain waves. Treat them as a guide, and watch the trend."
        })) }
}

@Composable
internal fun StagesChart(night: SleepNight, height: Dp = 84.dp) = Column {
    Hypnogram(night.stages, night.inBed, height)
    Row(Modifier.padding(top = 10.dp).fillMaxWidth(), Arrangement.SpaceBetween) { for (t in listOf(night.inBed, night.outOfBed)) W(timeText(t, isArabic), 11.0, FontWeight.Medium, Palette.text3, lines = 1) }
}

@Composable
internal fun BodyTiles(r: SleepReading, night: SleepNight) {
    val skin = if (night.liveOnly == true) null else night.skinTemp?.let { t -> (r.skinBase?.let { signed(t - it) } ?: decimal(t)) + "°" }
    Tiles(night.respiratoryRate?.let { decimal(it) } to "Breaths / min", night.restingHR?.let { bpm(it) } to "Resting HR", skin to "Skin temp")
}

/** Tonight's bedtime, tomorrow's goal, and today's nap. */
@Composable
internal fun Tonight(r: SleepReading) {
    val go = LocalGo.current
    PlanCard(r.now, r.detail.week.mapNotNull { d -> d.night?.let { it.asleepMinutes / 60 } }, r.doses)
    val goal = tr("Goal: %@", tr(LocalChoices.current.sleepGoal.title))
    Row(Modifier.fillMaxWidth().tap(goal) { go("sleepGoal") }.card(16.dp).heightIn(min = 54.dp).padding(16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Glyph(Icon.TARGET, 18.dp, Palette.text); W(goal, 15.0, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 13.dp, Palette.text2, 1.8.dp)
    }
    r.nap?.let { nap ->
        Row(Modifier.fillMaxWidth().card(16.dp).padding(16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Glyph(Icon.MOON_SLEEP, 18.dp, Palette.text); W(tr("Nap today"), 15.0, modifier = Modifier.weight(1f))
            W(timeText(nap.start, isArabic) + " · " + minutesText(nap.minutes), 15.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1)
        }
    }
}

/** Why a night isn't scored. */
internal fun qualityNote(n: SleepNight, words: Words): String? {
    n.coverage?.let { if (it < 0.7) return words.tr("The band had a signal for only %lld %% of the night, so this night is not scored.", (it * 100).let { p -> kotlin.math.round(p).toInt() }) }
    n.hrvCoverage?.let { if (it < 0.25) return words.tr("Too little beat-to-beat data for HRV (a loose fit, or movement), so this night is not scored.") }
    return null
}

/** Stage by 30 seconds: awake on top, deep at the bottom. Time runs from the leading edge. */
@Composable
fun Hypnogram(s: List<SleepStage>, start: Moment, height: Dp = 84.dp) {
    val colors = mapOf(SleepStage.AWAKE to Palette.text3.now, SleepStage.LIGHT to StageTint.light, SleepStage.DEEP to StageTint.deep, SleepStage.REM to StageTint.rem)
    fun level(x: SleepStage) = when (x) { SleepStage.AWAKE -> 0; SleepStage.REM -> 1; SleepStage.LIGHT -> 2; SleepStage.DEEP -> 3 }
    val rtl = isArabic
    val names = SleepStage.entries.associateWith { tr(when (it) { SleepStage.AWAKE -> "Awake"; SleepStage.LIGHT -> "Light"; SleepStage.DEEP -> "Deep"; SleepStage.REM -> "REM" }) }
    val about = tr("Hypnogram of last night") + ", " + SleepStage.entries.map { x -> names[x] + " " + lasting(s.count { it == x } / 2.0) }.joinToString(", ")
    LeftToRight {
        BoxWithConstraints(Modifier.fillMaxWidth().height(height)) {
            val w = maxWidth / maxOf(1, s.size); val row = height / 4; val wide = maxWidth
            Canvas(Modifier.matchParentSize().clearAndSetSemantics { contentDescription = about }) {
                var i = 0
                while (i < s.size) {
                    var j = i
                    while (j < s.size && s[j] == s[i]) j++
                    val long = maxOf(1f, (w * (j - i)).toPx())
                    val x = (w * i).toPx()
                    drawRoundRect(colors[s[i]]!!, Offset(if (rtl) size.width - x - long else x, (row * level(s[i])).toPx() + 2.dp.toPx()), Size(long, (row - 4.dp).toPx()), CornerRadius(3.dp.toPx()))
                    i = j
                }
            }
            Scrub(s.indices.map { i -> (w * (i + 0.5f)).let { if (rtl) wide - it else it } to row * (level(s[i]) + 0.5f) }, height, color = { colors[s[it]] }, ticks = false) { Reading(names[s[it]], timeText(start + it * 30.0, isArabic)) }
        }
    }
}

enum class SleepInfo(val title: String, val text: List<String>) {
    HOURS("What is Hours of Sleep?", listOf(
        "The time you were actually asleep between going to bed and getting up. Wateen splits the night into four stages from your heart rate, HRV and stillness: awake, light, deep (slow-wave) and REM.",
        "The dashed box on each stage is your usual share from the last 30 nights, so you can see at a glance which stage was short or long.")),
    NEEDED("What is Hours vs. Needed?", listOf(
        "How much of tonight's sleep need you actually slept, as a percentage.",
        "85% or more is optimal, 70 to 85% is enough to get by, and under 70% leaves your body less time to recover.",
        "Your need starts from your own baseline and goes up after a hard day or a short night before. A nap that day brings it down.")),
    CONSISTENCY("What is Sleep Consistency?", listOf(
        "How alike your days are: minute by minute, whether you were asleep or awake at the same times as on the four days before, from 0 to 100%. Naps count, and recent days count more.",
        "80% or more is optimal, 70 to 80% is enough to get by, and under 70% means your body clock keeps shifting, which tends to leave you more tired.",
        "Going to bed and waking at about the same times, weekends included, is one of the simplest ways to sleep better.")),
    EFFICIENCY("What is Sleep Efficiency?", listOf(
        "The share of your time in bed that you spent asleep.",
        "85% or more is optimal. If yours is lower, a darker, quieter and cooler room, and less screen time in bed, usually help.")),
    STRESS("What is Sleep Stress?", listOf(
        "How much of the night your body spent in high stress (2 to 3 on Wateen's 0-3 scale).",
        "Wateen reads it every 5 minutes while you're still, from how far your heart rate sits above your resting rate and your HRV below your sleeping baseline. Under 1% of the night is optimal; over 5% often goes with lighter, broken sleep.")),
}

/** The (i) at the top of Sleep. */
@Composable
fun SleepGuide() {
    var method by remember { mutableStateOf(false) }
    InnerPage("Sleep", side = 20.dp) {
        Column(Modifier.padding(top = 12.dp), Arrangement.spacedBy(14.dp)) {
            BigHeading("What is your sleep score?")
            Para("One number for how well last night set you up, built from how long you slept against your need, how regular your timing was, and how much of your time in bed you were asleep. High sleep stress is shown beside it.")
            SubPara("Hours vs. needed", "The share of tonight's sleep need you actually slept.")
            SubPara("Sleep consistency", "How alike your sleep times are over the last few days, naps included.")
            SubPara("Sleep efficiency", "The share of your time in bed spent asleep.")
            SubPara("High sleep stress", "How much of the night your body sat in high stress.")
            BigHeading("How do I sleep better?", 14.dp)
            Para("Look at which part of the score is lowest and start there. Each one has its own ranges:")
            Ranges("Hours vs. needed", "85%+", "70–85%", "under 70%")
            Ranges("Sleep consistency", "80%+", "70–80%", "under 70%")
            Ranges("Sleep efficiency", "85%+", "70–85%", "under 70%")
            Ranges("High sleep stress", "under 1%", "1–5%", "over 5%")
            BigHeading("What are the sleep stages?", 14.dp)
            Para("Wateen estimates four stages from your heart rate, HRV and stillness. They are a guide, not a sleep lab.")
            SubPara("Awake", "Short wake-ups during the night. A few are normal.", Palette.text2)
            SubPara("Light", "The bridge between waking and the deeper stages, and most of the night.", Tone(0xA99CFF, 0xA99CFF))
            SubPara("Deep (slow-wave)", "When the body does most of its physical repair.", Tone(0xFF5ED9, 0xFF5ED9))
            SubPara("REM", "When the brain sorts memories and learning; most of it comes late in the night.", Tone(0xA23BEA, 0xA23BEA))
            BigHeading("What is sleep need?", 14.dp)
            Para("Your own baseline, plus a little more after a hard day and part of any sleep you're short from the last three nights, minus a nap you took today.")
            BigHeading("How does tonight's plan work?", 14.dp)
            Para("Wateen counts back from your usual wake-up time and your need to suggest a bedtime, and can wake you with the band's alarm. You'll find it further down the Sleep page.")
            OutlineButton("How Wateen works it out", Modifier.padding(top = 20.dp)) { method = true }
        }
    }
    if (method) MetricSheet("sleepScore") { method = false }
}

@Composable
private fun Ranges(title: String, optimal: String, sufficient: String, poor: String) = Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
    W(tr(title), 17.0, FontWeight.Medium)
    W(tr("Optimal: %@", tr(optimal)), 16.0, color = SleepTint.optimal)
    W(tr("Sufficient: %@", tr(sufficient)), 16.0, color = Palette.text2)
    W(tr("Poor: %@", tr(poor)), 16.0, color = SleepTint.poor)
}
