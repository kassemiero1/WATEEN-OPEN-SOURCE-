package com.wateen.app.pages

import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.saveable.rememberSaveable
import com.wateen.app.settings.LocalChoices
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.home.Turning
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow

// TrendsView.swift, ZoneTrendView.swift.

/** What the trend pages read. Reading happens off the main thread. */
interface TrendSource {
    val now: Moment
    val baseline: Baseline?
    val zones: HeartZones?
    suspend fun series(m: TrendMetric, days: Int, end: Moment): List<TrendPoint>
    /** The [count] days before the day of [after], oldest first; today as the Strain page shows it. */
    suspend fun strainDays(count: Int, after: Moment): List<StrainDay>
}
val LocalTrends = staticCompositionLocalOf<TrendSource> { error("no trends") }

private val TrendMetric.icon get() = when (this) {
    TrendMetric.RECOVERY -> Icon.MEDITATE; TrendMetric.HRV -> Icon.PULSE; TrendMetric.RESTING_HR -> Icon.HEART_LINE; TrendMetric.SLEEP_HOURS -> Icon.BED; TrendMetric.SLEEP_SCORE -> Icon.MOON_LINE; TrendMetric.EFFICIENCY -> Icon.PERCENT
    TrendMetric.STRAIN -> Icon.FLAME_LINE; TrendMetric.STEPS -> Icon.WALK; TrendMetric.CALORIES -> Icon.HEART_CARD; TrendMetric.BREATHING, TrendMetric.VO2 -> Icon.LUNGS; TrendMetric.SKIN_TEMP -> Icon.THERMOMETER; TrendMetric.SLEEP_DEBT, TrendMetric.HOURS_NEEDED -> Icon.MOON_SLEEP
    TrendMetric.CONSISTENCY -> Icon.MOON_CIRCLE; TrendMetric.TIME_IN_BED -> Icon.BED; TrendMetric.RESTORATIVE -> Icon.MOON_STARS; TrendMetric.SLEEP_STRESS -> Icon.GAUGE
}
private val groups = listOf("Strain" to listOf(TrendMetric.STRAIN, TrendMetric.STEPS, TrendMetric.CALORIES, TrendMetric.VO2),
    "Recovery" to listOf(TrendMetric.RECOVERY, TrendMetric.HRV, TrendMetric.RESTING_HR, TrendMetric.BREATHING, TrendMetric.SKIN_TEMP),
    "Sleep" to listOf(TrendMetric.SLEEP_HOURS, TrendMetric.SLEEP_SCORE, TrendMetric.EFFICIENCY, TrendMetric.SLEEP_DEBT, TrendMetric.HOURS_NEEDED, TrendMetric.CONSISTENCY, TrendMetric.TIME_IN_BED, TrendMetric.RESTORATIVE, TrendMetric.SLEEP_STRESS))
private val scores = setOf(TrendMetric.RECOVERY, TrendMetric.SLEEP_SCORE, TrendMetric.EFFICIENCY, TrendMetric.HOURS_NEEDED, TrendMetric.CONSISTENCY, TrendMetric.SLEEP_STRESS)
private val sleeps = setOf(TrendMetric.SLEEP_SCORE, TrendMetric.SLEEP_HOURS, TrendMetric.SLEEP_DEBT, TrendMetric.HOURS_NEEDED, TrendMetric.CONSISTENCY, TrendMetric.TIME_IN_BED, TrendMetric.RESTORATIVE, TrendMetric.SLEEP_STRESS)
private val hours = setOf(TrendMetric.SLEEP_HOURS, TrendMetric.SLEEP_DEBT, TrendMetric.TIME_IN_BED, TrendMetric.RESTORATIVE)
private val barred = sleeps + setOf(TrendMetric.RECOVERY, TrendMetric.STRAIN, TrendMetric.STEPS, TrendMetric.CALORIES)
private val unfinished = setOf(TrendMetric.STRAIN, TrendMetric.STEPS, TrendMetric.CALORIES)
/** The explainer behind a metric. */
val TrendMetric.explainer get() = when (this) {
    TrendMetric.RECOVERY -> "recovery"; TrendMetric.HRV -> "hrv"; TrendMetric.RESTING_HR -> "restingHR"; TrendMetric.SLEEP_HOURS, TrendMetric.EFFICIENCY, TrendMetric.CONSISTENCY, TrendMetric.TIME_IN_BED -> "sleep"; TrendMetric.SLEEP_SCORE -> "sleepScore"; TrendMetric.STRAIN -> "strain"
    TrendMetric.STEPS -> "steps"; TrendMetric.CALORIES -> "calories"; TrendMetric.BREATHING -> "respiratoryRate"; TrendMetric.SKIN_TEMP -> "skinTemp"; TrendMetric.SLEEP_DEBT, TrendMetric.HOURS_NEEDED -> "sleepNeed"; TrendMetric.VO2 -> "vo2max"
    TrendMetric.RESTORATIVE -> "sleepStages"; TrendMetric.SLEEP_STRESS -> "stress"
}
/** The Sleep page's own words for this, where it has them. */
private val TrendMetric.about get() = when (this) { TrendMetric.HOURS_NEEDED -> SleepInfo.NEEDED; TrendMetric.CONSISTENCY -> SleepInfo.CONSISTENCY; TrendMetric.EFFICIENCY -> SleepInfo.EFFICIENCY; TrendMetric.SLEEP_STRESS -> SleepInfo.STRESS; else -> null }
/** With its unit. */
@Composable
fun TrendMetric.text(v: Double): String = when (this) {
    in scores -> percent(v); TrendMetric.HRV -> tr("%lld ms", v.roundedInt()); TrendMetric.RESTING_HR -> bpm(v); in hours -> lasting(v * 60); TrendMetric.STRAIN -> decimal(v)
    TrendMetric.STEPS -> grouped(v); TrendMetric.CALORIES -> grouped(v) + " " + tr("kcal"); TrendMetric.BREATHING -> tr("%@ /min", decimal(v)); TrendMetric.SKIN_TEMP -> signed(v) + "°"; else -> tr("%@ ml/kg/min", decimal(v, 0))
}
/** Without its unit. */
private fun TrendMetric.number(v: Double) = when (this) {
    TrendMetric.BREATHING, TrendMetric.STRAIN -> decimal(v); in hours -> clock(v * 60); TrendMetric.STEPS, TrendMetric.CALORIES -> grouped(v); TrendMetric.SKIN_TEMP -> signed(v); else -> decimal(v, 0)
}
private val TrendMetric.unit get() = when (this) {
    in scores -> "%"; TrendMetric.HRV -> "ms"; TrendMetric.RESTING_HR -> "bpm"; TrendMetric.BREATHING -> "/min"; TrendMetric.CALORIES -> "kcal"; TrendMetric.SKIN_TEMP -> "°"; TrendMetric.VO2 -> "ml/kg/min"; else -> null
}
private fun strainWord(s: Double) = if (s >= 18) "All out" else if (s >= 14) "Strenuous" else if (s >= 10) "Moderate" else "Light"

private class Span(val days: Int, back: Int, now: Moment, val cal: Cal) {
    val end = cal.startOfDay(now, -back * days)
    val start = cal.startOfDay(end, -(days - 1))
}

@Composable
private fun PeriodPicker(options: List<Triple<Int, String, String>>, picked: Int, pick: (Int) -> Unit) = Row(Modifier.background(SleepTint.inset.now, RoundedCornerShape(13.dp)).padding(4.dp)) {
    for ((n, short, name) in options) Box(Modifier.semantics { selected = n == picked }.tap(tr(name)) { pick(n) }.background(if (n == picked) Palette.text.now.copy(alpha = 0.12f) else Color.Transparent, RoundedCornerShape(10.dp)).size(66.dp, 38.dp), Alignment.Center) {
        Caps(tr(short), 12.5, if (n == picked) Palette.text else Palette.text2, lines = 1)
    }
}
private val week = Triple(7, "W", "Week"); private val month = Triple(30, "M", "Month"); private val half = Triple(182, "6M", "6 months")

@Composable
private fun RangeKeys(s: Span, back: Int, move: (Int) -> Unit) = Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
    val ar = isArabic
    val from = if (yearOf(s.start) == yearOf(s.end)) dayMonth(s.start, ar) else dayMonthShortYear(s.start, ar)
    Box(Modifier.size(32.dp, 40.dp).tap(tr("Earlier")) { move(back + 1) }, Alignment.Center) { Glyph(Icon.BACK, 18.dp, Palette.text, 2.6.dp) }
    Caps(from + " - " + dayMonthShortYear(s.end, ar), 11.5, lines = 1)
    Box(Modifier.size(32.dp, 40.dp).alpha(if (back == 0) 0.4f else 1f).tap(tr("Later"), back > 0) { move(back - 1) }, Alignment.Center) { Glyph(Icon.FORWARD, 18.dp, Palette.text, 2.6.dp) }
}
private fun yearOf(m: Moment) = java.time.Instant.ofEpochSecond(m.t.toLong()).atZone(java.time.ZoneId.systemDefault()).year

@Composable
private fun InfoLine(text: String) = Row(Modifier.padding(top = 8.dp).padding(horizontal = 4.dp), Arrangement.spacedBy(10.dp)) { Glyph(Icon.INFO, 18.dp, Palette.text2, 2.2.dp); W(text, 15.0, color = Palette.text2) }

private class Pick(val day: Moment, val value: Double)

@Composable
private fun pointsOf(metric: TrendMetric, days: Int, back: Int, span: Span): State<List<TrendPoint>?> {
    val data = LocalTrends.current
    return produceState<List<TrendPoint>?>(null, metric, days, back, data) { if (metric.slow) value = null; value = data.series(metric, days, span.end).filter { it.day <= span.end } }
}
@Composable
private fun usualOf(metric: TrendMetric): State<ClosedFloatingPointRange<Double>?> {
    val data = LocalTrends.current
    return produceState<ClosedFloatingPointRange<Double>?>(null, metric, data) {
        value = when (metric) {
            TrendMetric.HRV -> data.baseline?.lnRMSSD?.let { exp(it.mean - it.sd)..exp(it.mean + it.sd) }
            TrendMetric.RESTING_HR -> data.baseline?.restingHR?.let { it.mean - it.sd..it.mean + it.sd }
            TrendMetric.BREATHING -> data.series(metric, 60, data.now).map { it.value }.let { v -> if (v.size < 5) null else { val m = Stats.mean(v)!!; val sd = Stats.sd(v)!!; m - sd..m + sd } }
            else -> null
        }
    }
}

@Composable
fun TrendPage(first: TrendMetric, listOpen: Boolean = false, /** A page's ring and the rows under it open on the month, as in WHOOP. */ byMonth: Boolean = false) {
    if (LocalChoices.current.newDesign) return NewTrends(first.name, byMonth)
    val data = LocalTrends.current
    val cal = remember { Cal() }
    var metric by remember { mutableStateOf(first) }
    var days by remember { mutableIntStateOf(if (byMonth) 30 else 7) }
    var back by remember { mutableIntStateOf(0) }
    var open by remember { mutableStateOf(listOpen) }
    var picked by remember(metric, days, back) { mutableStateOf<Pick?>(null) }
    val span = Span(days, back, data.now, cal)
    val read by pointsOf(metric, days, back, span)
    val points = read.orEmpty()
    val usual by usualOf(metric)
    // Strain, steps and calories: the average leaves out today, which isn't finished yet.
    val counted = if (metric in unfinished) points.filter { !cal.sameDay(it.day, data.now) } else points
    val average = Stats.mean(counted.map { it.value })
    InnerPage("Trend view") {
        MetricList(metric, open, { open = !open }) { metric = it; back = 0; open = false }
        Row(Modifier.fillMaxWidth().padding(top = 28.dp).padding(horizontal = 4.dp)) {
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(6.dp)) {
                val shown = picked?.value ?: average
                Caps(caption(picked, days), 12.5, Palette.text2, lines = 1, shrinkTo = 0.7)
                Shown(metric, shown)
            }
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(16.dp)) { PeriodPicker(listOf(week, month, half), days) { days = it; back = 0 }; RangeKeys(span, back) { back = it } }
        }
        W(if (read == null) " " else words(metric, average, usual, points), 17.0, modifier = Modifier.padding(top = 30.dp).padding(horizontal = 8.dp))
        if (usual != null) UsualKey(24.dp)
        Spacer(Modifier.height(if (usual == null) 30.dp else 16.dp))
        Box(contentAlignment = Alignment.Center) { TrendChart(metric, span, back == 0, points, usual, picked) { picked = it }; if (read == null) Turning { WateenMark(24.dp, Palette.text3) } }
        if (counted.size < points.size) InfoLine(tr("Average doesn't include today (%@)", dayMonth(data.now, isArabic)))
        if (metric == TrendMetric.RECOVERY || metric == TrendMetric.SLEEP_SCORE || metric == TrendMetric.STRAIN) Breakdown(metric, counted.map { it.value })
        Box(Modifier.padding(top = 34.dp)) { LearnMore(metric.explainer) }
        WhatIs(metric, Modifier.padding(top = 24.dp))
        Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(12.dp)) {
            Title("More from Wateen")
            if (points.any { it.imported }) W(tr("Faded points are from your Whoop export."), 12.0, color = Palette.text3)
            Bests()
        }
    }
}

@Composable
private fun caption(picked: Pick?, days: Int) = picked?.let { if (days == 182) tr("Week of %@", dayMonth(it.day, isArabic)) else dayTitle(it.day, isArabic) } ?: tr("Average")
@Composable
private fun Shown(metric: TrendMetric, v: Double?, size: Double = 46.0) = NumberAndUnit(metric.unit?.let { tr(it) }) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        W(v?.let(metric::number) ?: "—", size, FontWeight.Bold, if (v == null) Palette.text3 else Palette.text, Modifier.alignByBaseline(), Face.NUMBER, lines = 1)
        metric.unit?.takeIf { v != null }?.let { W(tr(it), if (size > 40) 22.0 else 14.0, FontWeight.Medium, modifier = Modifier.alignByBaseline(), lines = 1) }
    }
}
@Composable
private fun UsualKey(top: Dp) = Row(Modifier.fillMaxWidth().padding(top = top), Arrangement.spacedBy(10.dp, Alignment.End), Alignment.CenterVertically) { Box(Modifier.size(16.dp).background(Palette.text.now.copy(alpha = 0.16f), RoundedCornerShape(2.dp))); Caps(tr("Usual range"), 11.5, lines = 1) }
@Composable
private fun WhatIs(metric: TrendMetric, modifier: Modifier) {
    val info = Learn.of(LocalContext.current).metrics.getValue(metric.explainer)
    val own = metric.about
    WordsCard(own?.let { tr(it.title) } ?: tr("What is %@?", tr(info.title)), modifier) { for (p in own?.text ?: listOf(info.line, info.science)) Para(p) }
}

// The new design: one page for every trend, the heart rate zones and strength time included.

private val families = groups.map { (name, m) -> name to m.map { it.name }.toMutableList().apply { if (name == "Strain") addAll(1, ZoneKind.entries.map { it.name }) }.toList() }
private fun nameOf(place: String) = ZoneKind.entries.firstOrNull { it.name == place }?.title ?: TrendMetric.valueOf(place).title

@Composable
private fun NewTrends(first: String, byMonth: Boolean) {
    var place by rememberSaveable { mutableStateOf(first) }
    var days by rememberSaveable { mutableIntStateOf(if (byMonth) 30 else 7) }
    var back by rememberSaveable { mutableIntStateOf(0) }
    val cal = remember { Cal() }
    val zone = ZoneKind.entries.firstOrNull { it.name == place }
    fun open(p: String) { place = p; back = 0; if (days == 182 && ZoneKind.entries.any { it.name == p }) days = 30 }
    InnerPage("Trend view") {
        val family = families.first { place in it.second }
        Box(Modifier.padding(top = 12.dp)) { Segments(families.map { it.first to it.first }, family.first) { name -> if (name != family.first) open(families.first { it.first == name }.second.first()) } }
        key(family.first) {
            // Opens with the shown one in sight, however far along the row it is.
            LazyRow(Modifier.padding(top = 10.dp).bleed(), rememberLazyListState(maxOf(0, family.second.indexOf(place) - 1)), PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                items(family.second) { p -> PickChip(nameOf(p), p == place) { open(p) } }
            }
        }
        val span = Span(days, back, LocalTrends.current.now, cal)
        val choose = @Composable {
            Segments(listOfNotNull(week, month, half.takeIf { zone == null }).map { it.first to it.third }, days) { days = it; back = 0 }
            Box(Modifier.fillMaxWidth().padding(top = 6.dp), Alignment.Center) { RangeKeys(span, back) { back = it } }
        }
        Column(Modifier.padding(top = 10.dp), Arrangement.spacedBy(12.dp)) {
            if (zone != null) key(zone) { NewZone(zone, days, back, span, choose) } else TrendMetric.valueOf(place).let { m -> key(m) { NewTrend(m, days, back, span, choose) } }
        }
    }
}

private class Numbers(val points: List<TrendPoint>, val counted: List<TrendPoint>, val high: TrendPoint?, val low: TrendPoint?)
@Composable
private fun numbers(m: TrendMetric, points: List<TrendPoint>, cal: Cal, now: Moment): Numbers {
    // An unfinished today is neither in the average nor the lowest day.
    val counted = if (m in unfinished) points.filter { !cal.sameDay(it.day, now) } else points
    val hi = counted.maxByOrNull { it.value }; val lo = counted.minByOrNull { it.value }
    val differ = hi != null && lo != null && m.text(hi.value) != m.text(lo.value)
    return Numbers(points, counted, hi.takeIf { differ }, lo.takeIf { differ })
}

@Composable
private fun NewTrend(m: TrendMetric, days: Int, back: Int, span: Span, choose: @Composable () -> Unit) {
    val now = LocalTrends.current.now
    var picked by remember(days, back) { mutableStateOf<Pick?>(null) }
    val read by pointsOf(m, days, back, span); val usual by usualOf(m)
    val n = numbers(m, read.orEmpty(), span.cal, now)
    val average = Stats.mean(n.counted.map { it.value })
    Part {
        choose()
        Column(Modifier.padding(top = 14.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(4.dp)) { Caps(caption(picked, days), 12.0, Palette.text2, lines = 1); Shown(m, picked?.value ?: average) }
        // The highest and the lowest have tiles of their own, so a sentence that only repeats them is left out.
        if (n.high == null || usual != null || m in setOf(TrendMetric.STRAIN, TrendMetric.RECOVERY, TrendMetric.SLEEP_SCORE)) W(if (read == null) " " else words(m, average, usual, n.points), 15.5, color = Palette.body, modifier = Modifier.padding(top = 10.dp))
        if (usual != null) UsualKey(16.dp)
        Spacer(Modifier.height(if (usual == null) 26.dp else 14.dp))
        Box(contentAlignment = Alignment.Center) { TrendChart(m, span, back == 0, n.points, usual, picked, 240.dp) { picked = it }; if (read == null) Turning { WateenMark(24.dp, Palette.text3) } }
        if (n.counted.size < n.points.size) InfoLine(tr("Average doesn't include today (%@)", dayMonth(now, isArabic)))
        if (n.points.any { it.imported }) W(tr("Faded points are from your Whoop export."), 12.0, color = Palette.text3, modifier = Modifier.padding(top = 8.dp))
    }
    if (n.high != null && n.low != null) Two { for ((name, p) in listOf("Highest" to n.high, "Lowest" to n.low)) Column(Modifier.weight(1f).fillMaxHeight().card(18.dp).padding(15.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.dp)) {
        W(tr(name), 14.0, FontWeight.SemiBold, Palette.text2, lines = 1); Shown(m, p.value, 27.0); W(dayTitle(p.day, isArabic), 12.5, color = Palette.text2, lines = 1)
    } }
    if (m == TrendMetric.RECOVERY || m == TrendMetric.SLEEP_SCORE || m == TrendMetric.STRAIN) Part { Breakdown(m, n.counted.map { it.value }, 0.dp, 16.0) }
    WhatIs(m, Modifier)
    Box(Modifier.padding(top = 14.dp)) { LearnMore(m.explainer) }
    Bests()
}

/** A card of words with a 21-point title. */
@Composable
fun WordsCard(title: String, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth().card(16.dp).padding(horizontal = 18.dp, vertical = 22.dp), Arrangement.spacedBy(16.dp)) {
    W(title, 21.0, FontWeight.SemiBold, modifier = Modifier.semantics { heading() }); content()
}

private val listGround = Tone(0xFFFFFF, 0x0B0C0D)

/** The chosen metric; tapping opens the list right under it. */
@Composable
private fun MetricList(metric: TrendMetric, open: Boolean, toggle: () -> Unit, pick: (TrendMetric) -> Unit) = Column(Modifier.padding(top = 12.dp)) {
    val low = if (open) 0.dp else 16.dp
    Row(Modifier.fillMaxWidth().tap(tr("Metric: %@", tr(metric.title)), onClick = toggle).background(Palette.text.now.copy(alpha = 0.08f), RoundedCornerShape(16.dp, 16.dp, low, low)).height(64.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) {
        Box(Modifier.width(30.dp), Alignment.Center) { Glyph(metric.icon, 23.dp, Palette.text2, 1.6.dp) }
        Caps(tr(metric.title), 13.5, modifier = Modifier.weight(1f), lines = 1, shrinkTo = 0.7); Glyph(if (open) Icon.CHEVRON_UP else Icon.CHEVRON_DOWN, 17.dp, Palette.text, 2.8.dp)
    }
    AnimatedVisibility(open, enter = fadeIn(tween(200)), exit = fadeOut(tween(200))) {
        Column(Modifier.fillMaxWidth().background(listGround.now, RoundedCornerShape(0.dp, 0.dp, 16.dp, 16.dp)).heightIn(max = 300.dp).verticalScroll(rememberScrollState()).padding(bottom = 10.dp)) {
            for ((name, items) in groups) {
                Caps(tr(name), 11.0, Palette.text2, Modifier.padding(start = 18.dp, end = 18.dp, top = 16.dp, bottom = 6.dp).semantics { heading() })
                for (m in items) Row(Modifier.padding(horizontal = 6.dp).fillMaxWidth().semantics { selected = m == metric }.tap { pick(m) }.background(if (m == metric) Palette.text.now.copy(alpha = 0.10f) else Color.Transparent, RoundedCornerShape(10.dp)).height(50.dp).padding(horizontal = 12.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) {
                    Box(Modifier.width(30.dp), Alignment.Center) { Glyph(m.icon, 20.dp, Palette.text2, 1.5.dp) }; Caps(tr(m.title), 12.5, lines = 1, shrinkTo = 0.7)
                }
            }
        }
    }
}

@Composable
private fun words(m: TrendMetric, average: Double?, usual: ClosedFloatingPointRange<Double>?, points: List<TrendPoint>): String {
    if (average == null) return tr(when (m) { TrendMetric.VO2 -> "Wateen keeps one VO₂ max estimate a day, starting from when you updated. Wateen Age shows today's."; in unfinished -> "No days with this yet in this period."; else -> "Wear the band to sleep so Wateen can measure your nights for this." })
    if (usual != null) {
        val range = m.number(usual.start) + "–" + m.number(usual.endInclusive)
        return tr("Your average %@ in this period was ${if (average > usual.endInclusive) "above" else if (average < usual.start) "below" else "inside"} your usual range (%@).", tr(m.title), range)
    }
    return when (m) {
        TrendMetric.STRAIN -> tr("Your strain averaged %@ (%@) in this period.", tr(strainWord(average)).lowercase(), decimal(average))
        TrendMetric.RECOVERY -> tr(if (average >= 67) "Your recovery averaged green in this period. Your body has been coping well with what you asked of it." else if (average >= 34) "Your recovery averaged yellow in this period. Your body has been holding steady." else "Your recovery averaged red in this period. Lighter days and earlier nights give your body room to catch up.")
        TrendMetric.SLEEP_SCORE -> tr(if (average >= 85) "Your sleep performance has been optimal in this period." else if (average >= 70) "Your sleep performance has been sufficient in this period." else "Your sleep performance has been poor in this period. Nights well short of your need leave your body less time to recover.")
        else -> {
            if (points.size < 2) return tr("One day with this so far in this period.")
            val hi = points.maxBy { it.value }; val lo = points.minBy { it.value }
            if (m.text(hi.value) == m.text(lo.value)) tr("It was %@ on every day measured in this period.", m.text(hi.value))
            else tr("Your highest was %@ on %@ and your lowest %@ on %@.", m.text(hi.value), weekdayNumber(hi.day, isArabic), m.text(lo.value), weekdayNumber(lo.day, isArabic))
        }
    }
}

private class Slot(val day: Moment, val value: Double?, val imported: Boolean)

private fun marks(m: TrendMetric, slots: List<Slot>, usual: ClosedFloatingPointRange<Double>?): List<Double> {
    when (m) { TrendMetric.RECOVERY -> return listOf(0.0, 33.0, 66.0, 100.0); TrendMetric.SLEEP_SCORE, TrendMetric.EFFICIENCY, TrendMetric.HOURS_NEEDED, TrendMetric.CONSISTENCY -> return listOf(0.0, 25.0, 50.0, 75.0, 100.0)
        TrendMetric.SLEEP_STRESS -> return (slots.mapNotNull { it.value }.maxOrNull() ?: 0.0).let { top -> if (top <= 10) 2.0 else if (top <= 25) 5.0 else if (top <= 50) 10.0 else 20.0 }.let { step -> (0..5).map { it * step } }
       ; TrendMetric.STRAIN -> return listOf(0.0, 5.0, 10.0, 15.0, 21.0); else -> {} }
    val v = slots.mapNotNull { it.value } + listOfNotNull(usual?.start, usual?.endInclusive)
    val hi = v.maxOrNull() ?: return listOf(0.0, 1.0)
    val bars = m in barred
    val lo = if (bars) 0.0 else v.min()
    val raw = maxOf(hi - lo, abs(hi) * 0.1, 1.0) * (if (bars) 1.25 else 1.6) / 5
    val power = 10.0.pow(floor(log10(raw)))
    val step = listOf(1.0, 2.0, 2.5, 5.0, 10.0).map { it * power }.firstOrNull { it >= raw } ?: raw
    val base = if (bars) 0.0 else floor(((lo + hi) / 2 - step * 2.5) / step) * step
    return (0..5).map { base + it * step }
}

@Composable
private fun TrendChart(m: TrendMetric, span: Span, latest: Boolean, points: List<TrendPoint>, usual: ClosedFloatingPointRange<Double>?, picked: Pick?, plot: Dp = 330.dp, pick: (Pick?) -> Unit) = LeftToRight {
    val cal = span.cal; val ar = isArabic
    val slots = remember(points, span.days, span.start) {
        val by = points.associateBy { it.day.t }
        val all = (0 until span.days).map { cal.startOfDay(span.start, it) }
        if (span.days == 182) all.chunked(7).map { c -> c.mapNotNull { by[it.t] }.let { p -> Slot(c[0], Stats.mean(p.map { it.value }), p.any { it.imported }) } } else all.map { d -> Slot(d, by[d.t]?.value, by[d.t]?.imported ?: false) }
    }
    val ticks = marks(m, slots, usual); val lo = ticks.first(); val hi = ticks.last()
    val axis = 46.dp; val week = span.days == 7; val bars = m in barred
    val neutral = SleepTint.neutralBar.now; val line = SleepTint.line.now; val ink = Palette.text.now; val hole = cardBottom.now
    val tints = slots.mapIndexed { i, s -> when (m) {
        TrendMetric.RECOVERY -> if (latest && i == slots.lastIndex || (s.value ?: 0.0) >= 67) Palette.recovery((s.value ?: 0.0).roundedInt()).now else neutral
        in sleeps -> Palette.sleep.now
        TrendMetric.STRAIN, TrendMetric.STEPS, TrendMetric.CALORIES -> Palette.activity.now
        else -> line
    } }
    fun y(v: Double): Dp = plot * (1 - (v.coerceIn(lo, hi) - lo) / maxOf(hi - lo, 0.0001)).toFloat()
    val about = tr(m.title) + ": " + slots.mapNotNull { s -> s.value?.let { dayMonth(s.day, ar) + " " + m.text(it) } }.joinToString(", ")
    BoxWithConstraints(Modifier.fillMaxWidth().height(plot + 56.dp).semantics { contentDescription = about }) {
        val col = (maxWidth - axis) / slots.size
        fun x(i: Int) = axis + col * (i + 0.5f)
        Canvas(Modifier.matchParentSize().pointerInput(slots) { detectTapGestures { p -> val i = floor((p.x.toDp() - axis) / col).toInt(); val v = slots.getOrNull(i)?.value; pick(if (v == null || picked?.day == slots[i].day) null else Pick(slots[i].day, v)) } }) {
            val left = axis.toPx()
            usual?.let { drawRect(ink.copy(alpha = 0.09f), Offset(left - 18.dp.toPx(), y(it.endInclusive).toPx()), Size(size.width - left + 18.dp.toPx(), maxOf(3.dp.toPx(), (y(it.start) - y(it.endInclusive)).toPx()))) }
            for (t in ticks) drawLine(ink.copy(alpha = 0.1f), Offset(left, y(t).toPx()), Offset(size.width, y(t).toPx()), 1.dp.toPx())
            if (bars) slots.forEachIndexed { i, s -> s.value?.let { v ->
                val h = maxOf(1.dp, plot - y(v)); val w = (col * 0.42f).coerceIn(3.dp, 36.dp)
                drawRoundRect(tints[i], Offset((x(i) - w / 2).toPx(), (plot - h).toPx()), Size(w.toPx(), h.toPx()), CornerRadius(2.dp.toPx()), alpha = if (s.imported) 0.45f else 1f)
            } } else {
                val dots = slots.mapIndexedNotNull { i, s -> s.value?.let { Offset(x(i).toPx(), y(it).toPx()) } }
                if (dots.isNotEmpty()) {
                    val fill = Path().apply { moveTo(dots.first().x, plot.toPx()); dots.forEach { lineTo(it.x, it.y) }; lineTo(dots.last().x, plot.toPx()); close() }
                    drawPath(fill, Brush.verticalGradient(listOf(line.copy(alpha = 0.14f), line.copy(alpha = 0.02f)), dots.minOf { it.y }, plot.toPx()))
                }
                dots.zipWithNext { a, b -> drawLine(line.copy(alpha = 0.75f), a, b, 2.dp.toPx()) }
                val r = if (week) 6.5.dp.toPx() else 3.5.dp.toPx()
                for (d in dots) { drawCircle(hole, r, d); drawCircle(line, r, d, style = Stroke(2.5.dp.toPx())) }
            }
            picked?.let { p -> slots.indexOfFirst { it.day == p.day }.takeIf { it >= 0 }?.let { drawLine(ink.copy(alpha = 0.7f), Offset(x(it).toPx(), 0f), Offset(x(it).toPx(), plot.toPx()), 1.2.dp.toPx(), pathEffect = dashes(4.dp.toPx(), 4.dp.toPx())) } }
        }
        for (t in ticks) At(axis / 2 - 4.dp, y(t)) {
            val tone = if (m != TrendMetric.RECOVERY) Palette.text2 else if (t >= 100) Palette.recoveryHigh else if (t >= 66) Palette.recoveryMid else Palette.recoveryLow
            W(when (m) { in scores -> percent(t); TrendMetric.BREATHING -> decimal(t); TrendMetric.SKIN_TEMP -> signed(t); TrendMetric.STEPS, TrendMetric.CALORIES -> grouped(t); else -> decimal(t, if (t.rounded() == t) 0 else 1) }, 12.5, FontWeight.SemiBold, tone, face = Face.NUMBER, lines = 1)
        }
        if (week) slots.forEachIndexed { i, s -> s.value?.let { v -> At(x(i), y(v) - if (bars) 13.dp else 19.dp) { W(m.number(v), if (!bars) 15.0 else if (plot < 300.dp && (m == TrendMetric.STEPS || m == TrendMetric.CALORIES)) 12.0 else 14.0, FontWeight.SemiBold, tint = if (bars) tints[i] else line, face = Face.NUMBER, lines = 1) } } }
        slots.forEachIndexed { i, s ->
            val label = when (span.days) {
                7 -> weekday(s.day, ar, true) to dayNumber(s.day)
                30 -> if (i % 7 == 0) month(s.day, ar) to dayNumber(s.day) else null
                else -> if (i == 0 || month(slots[i - 1].day, ar) != month(s.day, ar)) month(s.day, ar) to "" else null
            }
            if (label != null) At((x(i) + if (week) 0.dp else col * 1.5f).coerceAtMost(maxWidth - if (week) 0.dp else 20.dp), plot + 30.dp) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) { W(label.first, if (ar && week) 11.0 else 13.5, color = Palette.text2, lines = 1); if (label.second.isNotEmpty()) W(label.second, 13.0, FontWeight.SemiBold, Palette.text2, lines = 1) }
            }
        }
        // Press and slide; the last day stays picked, as a tap would leave it.
        Slide(slots.size, axis, col) { i -> slots[i].value?.let { pick(Pick(slots[i].day, it)) } }
    }
}

/** A finger held on a chart, then slid: the column under it. A quick swipe still scrolls. */
@Composable
private fun BoxWithConstraintsScope.Slide(count: Int, axis: Dp, col: Dp, at: (Int) -> Unit) {
    val points = remember(count, axis, col) { (0 until count).map { axis + col * (it + 0.5f) to 0.dp } }
    val latest by rememberUpdatedState(at)
    Scrub(points, 0.dp, picked = { it?.let(latest) }) { Reading(null, null) }
}

@Composable
private fun Breakdown(m: TrendMetric, v: List<Double>, top: Dp = 30.dp, size: Double = 19.0) = Column(Modifier.padding(top = top).padding(horizontal = if (top == 0.dp) 0.dp else 4.dp), Arrangement.spacedBy(if (top == 0.dp) 11.dp else 14.dp)) {
    val blue = Palette.activity.now
    fun count(a: Double, b: Double) = v.count { it >= a && it < b }
    val none = Double.NEGATIVE_INFINITY; val any = Double.POSITIVE_INFINITY
    val bands = when (m) {
        TrendMetric.RECOVERY -> listOf(Triple(count(67.0, any), Palette.recoveryHigh.now, "Green (67–99%)"), Triple(count(34.0, 67.0), Palette.recoveryMid.now, "Yellow (34–66%)"), Triple(count(none, 34.0), Palette.recoveryLow.now, "Red (1–33%)"))
        TrendMetric.STRAIN -> listOf(Triple(count(18.0, any), blue, "All out (18 and up)"), Triple(count(14.0, 18.0), blue.copy(alpha = 0.85f), "Strenuous (14–17.9)"), Triple(count(10.0, 14.0), blue.copy(alpha = 0.7f), "Moderate (10–13.9)"), Triple(count(none, 10.0), blue.copy(alpha = 0.55f), "Light (under 10)"))
        else -> listOf(Triple(count(85.0, any), SleepTint.optimal.now, "Optimal (85%+)"), Triple(count(70.0, 85.0), SleepTint.sufficient.now, "Sufficient (70–85%)"), Triple(count(none, 70.0), SleepTint.poor.now, "Poor (under 70%)"))
    }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { Caps(tr(when (m) { TrendMetric.RECOVERY -> "Recovery breakdown"; TrendMetric.STRAIN -> "Strain breakdown"; else -> "Sleep breakdown" }), 12.5); Caps(tr("(Days)"), 12.5, Palette.text2) }
    ShareStrip(bands.map { it.first.toDouble() to it.second }, 14.dp, 3.dp)
    for ((n, c, name) in bands) Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        Box(Modifier.size(14.dp).background(c)); Box(Modifier.widthIn(min = 38.dp)) { W(tr("%lldx", n), size + 2, FontWeight.Bold, face = Face.NUMBER, lines = 1) }; W(tr(name), size, color = Palette.text2)
    }
}

/** One bar split into parts. */
@Composable
private fun ShareStrip(parts: List<Pair<Double, Color>>, height: Dp, gap: Dp) = LeftToRight {
    Row(Modifier.fillMaxWidth().height(height).background(if (parts.all { it.first == 0.0 }) Palette.text.now.copy(alpha = 0.1f) else Color.Transparent), Arrangement.spacedBy(gap)) { for ((v, c) in parts) if (v > 0) Box(Modifier.weight(v.toFloat()).fillMaxHeight().background(c)) }
}

/** Bests and lows over 1 month, 3 months or all time. */
@Composable
fun Bests() = Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
    val data = LocalTrends.current
    var span by remember { mutableIntStateOf(30) }
    val h by produceState<Highlights?>(null, span, data) { val all = listOf(TrendMetric.RECOVERY, TrendMetric.SLEEP_HOURS, TrendMetric.STRAIN, TrendMetric.HRV, TrendMetric.RESTING_HR).associateWith { data.series(it, span, data.now) }; value = Highlights { all.getValue(it) } }
    Title("Highlights", Modifier.padding(top = 8.dp))
    Segments(listOf(30 to "1 month", 91 to "3 months", 3650 to "All time"), span) { span = it }
    Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(8.dp)) {
        val x = h
        if (x == null || x.isEmpty) PendingNote(tr("Your bests and lows appear after a few days with the band."))
        else {
            @Composable fun row(name: String, p: TrendPoint?, m: TrendMetric) = Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp)) {
                W(tr(name), 13.0, color = Palette.text2, modifier = Modifier.weight(1f).alignByBaseline())
                if (p != null) { W(dayMonthYear(p.day, isArabic), 12.0, color = Palette.text3, modifier = Modifier.alignByBaseline(), lines = 1); W(m.text(p.value), 15.0, FontWeight.SemiBold, modifier = Modifier.alignByBaseline(), lines = 1) } else W("—", 15.0, color = Palette.text3)
            }
            @Composable fun count(name: String, n: Int) = Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) { W(tr(name), 13.0, color = Palette.text2, modifier = Modifier.weight(1f)); W("$n", 15.0, FontWeight.SemiBold, lines = 1) }
            row("Peak recovery", x.bestRecovery, TrendMetric.RECOVERY); row("Lowest recovery", x.lowestRecovery, TrendMetric.RECOVERY); row("Longest sleep", x.longestSleep, TrendMetric.SLEEP_HOURS); row("Highest strain", x.maxStrain, TrendMetric.STRAIN)
            row("Highest HRV", x.highestHRV, TrendMetric.HRV); row("Lowest HRV", x.lowestHRV, TrendMetric.HRV); row("Lowest resting HR", x.lowestResting, TrendMetric.RESTING_HR); row("Highest resting HR", x.highestResting, TrendMetric.RESTING_HR)
            Rule()
            count("Nights with 7 hours or more", x.sevenHourNights); count("Days with high recovery (67+)", x.highRecoveryDays); count("Hard days (strain 14+)", x.hardDays)
        }
    }
}

// Zones and strength time

enum class ZoneKind(val title: String, val icon: Icon, val zones: List<Int>) { LOW("HR zones 1-3", Icon.HEART_LINE, listOf(0, 1, 2)), HIGH("HR zones 4-5", Icon.HEART, listOf(3, 4)), STRENGTH("Strength activity time", Icon.DUMBBELL, emptyList()) }

private fun total(d: List<Pair<Moment, List<Double>?>>) = d.mapNotNull { it.second }.takeIf { it.isNotEmpty() }?.sumOf { it.sum() }

@Composable
fun ZoneTrendPage(kind: ZoneKind, byMonth: Boolean = false) {
    if (LocalChoices.current.newDesign) return NewTrends(kind.name, byMonth)
    val data = LocalTrends.current; val mine = LocalActivities.current; val types = activityTypes()
    val cal = remember { Cal() }
    var days by remember { mutableIntStateOf(if (byMonth) 30 else 7) }
    var back by remember { mutableIntStateOf(0) }
    var adding by remember { mutableStateOf(false) }
    val span = Span(days, back, data.now, cal)
    val all = zoneDays(kind, days, back, span)
    val shown = all.orEmpty().takeLast(days)
    val sum = total(shown); val week = days == 7
    val colors = if (kind == ZoneKind.STRENGTH) listOf(Palette.activity.now) else kind.zones.map { zoneTints[it] }
    InnerPage("Trend view") {
        Row(Modifier.padding(top = 12.dp).fillMaxWidth().background(Palette.text.now.copy(alpha = 0.08f), RoundedCornerShape(16.dp)).height(64.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) { Box(Modifier.width(30.dp), Alignment.Center) { Glyph(kind.icon, 23.dp, Palette.text2, 1.6.dp) }; Caps(tr(kind.title), 13.5, lines = 1, shrinkTo = 0.7) }
        Row(Modifier.fillMaxWidth().padding(top = 28.dp).padding(horizontal = 4.dp)) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(6.dp)) { Caps(tr("Total"), 12.5, Palette.text2); LeftToRight { W(sum?.let(::clock) ?: "—", 46.0, FontWeight.Bold, if (sum == null) Palette.text3 else Palette.text, face = Face.NUMBER, lines = 1) } }
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(16.dp)) { PeriodPicker(listOf(com.wateen.app.pages.week, month), days) { days = it; back = 0 }; RangeKeys(span, back) { back = it } }
        }
        W(zoneWords(kind, days, all), 17.0, modifier = Modifier.padding(top = 30.dp, bottom = 30.dp).padding(horizontal = 8.dp))
        MinutesChart(week, shown, colors)
        InfoLine(tr(kind.source))
        if (kind != ZoneKind.STRENGTH) ZoneParts(kind, week, shown, colors, Modifier.padding(top = 30.dp).padding(horizontal = 4.dp))
        AddRow(Modifier.padding(top = 24.dp)) { adding = true }
        Box(Modifier.padding(top = 30.dp)) { LearnMore(if (kind == ZoneKind.STRENGTH) "activities" else "zones") }
        Column(Modifier.padding(top = 24.dp), Arrangement.spacedBy(16.dp)) { if (kind == ZoneKind.STRENGTH) StrengthWords(types) else ZoneWords(data.zones) }
    }
    if (adding) AddActivity({ mine.manual.change { a -> a + it } }) { adding = false }
}

/** The period and the one before it, oldest first; null while they are read. */
@Composable
private fun zoneDays(kind: ZoneKind, days: Int, back: Int, span: Span): List<Pair<Moment, List<Double>?>>? {
    val data = LocalTrends.current; val mine = LocalActivities.current; val types = activityTypes(); val cal = span.cal
    val raw by produceState<List<StrainDay>?>(null, days, back, data) { value = null; value = data.strainDays(2 * days, cal.startOfDay(span.end, 1)) }
    return raw?.map { d -> d.day to if (kind == ZoneKind.STRENGTH) mine.strengthMinutes(d.workouts, d.day, types, cal).let { m -> if (d.zones == null && m == 0.0) null else listOf(m) } else d.zones?.let { z -> kind.zones.map { z[it] } } }
}
@Composable
private fun zoneWords(kind: ZoneKind, days: Int, all: List<Pair<Moment, List<Double>?>>?): String {
    if (all == null) return " "
    val now = tr(if (days == 7) "these 7 days" else "these 30 days"); val then = tr(if (days == 7) "the 7 days before" else "the 30 days before")
    val what = tr(when (kind) { ZoneKind.STRENGTH -> "Your strength activity time"; ZoneKind.LOW -> "Your time in HR zones 1-3"; ZoneKind.HIGH -> "Your time in HR zones 4-5" })
    val sum = total(all.takeLast(days)) ?: return tr("No band data in these days yet.")
    val old = total(all.dropLast(days)) ?: return tr("%@ over %@ was %@.", what, now, clock(sum))
    return tr(if (clock(old) == clock(sum)) "%@ over %@ (%@) matched %@ (%@)." else if (sum > old) "%@ over %@ (%@) was above %@ (%@)." else "%@ over %@ (%@) was below %@ (%@).", what, now, clock(sum), then, clock(old))
}
private val ZoneKind.source get() = if (this == ZoneKind.STRENGTH) "Strength time comes from strength workouts Wateen found and ones you added" else "Zone time comes from your band's heart rate across the whole day"
@Composable
private fun ZoneParts(kind: ZoneKind, week: Boolean, shown: List<Pair<Moment, List<Double>?>>, colors: List<Color>, modifier: Modifier) = Column(modifier, Arrangement.spacedBy(14.dp)) {
    val sums = kind.zones.indices.map { i -> shown.mapNotNull { it.second }.sumOf { it[i] } }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { Caps(tr("HR zones breakdown"), 12.5); Caps(tr(if (week) "(Weekly total)" else "(30-day total)"), 12.5, Palette.text2) }
    ShareStrip(sums.mapIndexed { i, v -> v to colors[i] }, 12.dp, 2.dp)
    sums.forEachIndexed { i, v -> Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Box(Modifier.size(10.dp).background(colors[i])); W(clock(v), 16.0, FontWeight.Bold, face = Face.NUMBER, lines = 1); W(tr("Zone %lld", kind.zones[i] + 1), 16.0) } }
}
@Composable
private fun AddRow(modifier: Modifier, card: Boolean = false, tap: () -> Unit) = Row(modifier.fillMaxWidth().tap(onClick = tap).then(if (card) Modifier.card(18.dp) else Modifier.background(Palette.text.now.copy(alpha = 0.08f), RoundedCornerShape(14.dp))).height(58.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) { Glyph(Icon.PLUS, 20.dp, Palette.text2, 1.4.dp); Caps(tr("Add activity"), 13.5, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 17.dp, Palette.text, 2.2.dp) }

@Composable
private fun NewZone(kind: ZoneKind, days: Int, back: Int, span: Span, choose: @Composable () -> Unit) {
    val mine = LocalActivities.current
    var adding by remember { mutableStateOf(false) }
    val all = zoneDays(kind, days, back, span); val shown = all.orEmpty().takeLast(days); val sum = total(shown)
    Part {
        choose()
        Column(Modifier.padding(top = 14.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(4.dp)) { Caps(tr("Total"), 12.0, Palette.text2); LeftToRight { W(sum?.let(::clock) ?: "—", 46.0, FontWeight.Bold, if (sum == null) Palette.text3 else Palette.text, face = Face.NUMBER, lines = 1) } }
        W(zoneWords(kind, days, all), 15.5, color = Palette.body, modifier = Modifier.padding(top = 10.dp, bottom = 26.dp))
        MinutesChart(days == 7, shown, kind.tints, 230.dp)
        InfoLine(tr(kind.source))
    }
    if (kind != ZoneKind.STRENGTH) Part { ZoneParts(kind, days == 7, shown, kind.tints, Modifier) }
    AddRow(Modifier, true) { adding = true }
    if (kind == ZoneKind.STRENGTH) StrengthWords(activityTypes()) else ZoneWords(LocalTrends.current.zones)
    Box(Modifier.padding(top = 14.dp)) { LearnMore(if (kind == ZoneKind.STRENGTH) "activities" else "zones") }
    if (adding) AddActivity({ mine.manual.change { a -> a + it } }) { adding = false }
}
private val ZoneKind.tints @Composable get() = if (this == ZoneKind.STRENGTH) listOf(Palette.activity.now) else zones.map { zoneTints[it] }

/** Stacked minutes with a clock scale on the left. */
@Composable
private fun MinutesChart(week: Boolean, days: List<Pair<Moment, List<Double>?>>, colors: List<Color>, plot: Dp = 300.dp) = LeftToRight {
    val most = days.mapNotNull { it.second?.sum() }.maxOrNull() ?: 0.0
    val top = listOf(4, 8, 12, 20, 30, 40, 60, 80, 120, 180, 240, 360, 480, 720, 960, 1440).firstOrNull { it >= most * 1.05 }?.toDouble() ?: maxOf(most, 1.0)
    val axis = 46.dp; val ink = Palette.text.now; val ar = isArabic
    val about = days.mapNotNull { (d, p) -> p?.let { weekdayNumber(d, ar) + " " + clock(it.sum()) } }.joinToString(", ")
    BoxWithConstraints(Modifier.fillMaxWidth().height(plot + 50.dp).semantics { contentDescription = about }) {
        val col = (maxWidth - axis) / maxOf(1, days.size)
        fun x(i: Int) = axis + col * (i + 0.5f)
        fun y(v: Double) = plot * (1 - minOf(v, top) / top).toFloat()
        Canvas(Modifier.matchParentSize()) {
            for (i in 0..4) drawLine(ink.copy(alpha = 0.1f), Offset(axis.toPx(), y(top * i / 4).toPx()), Offset(size.width, y(top * i / 4).toPx()), 1.dp.toPx())
            val w = (col * 0.42f).coerceIn(3.dp, 22.dp).toPx()
            days.forEachIndexed { i, (_, p) ->
                val sum = p?.sum() ?: return@forEachIndexed
                var at = plot.toPx(); val whole = at - y(sum).toPx()
                p.forEachIndexed { j, v -> if (v > 0) { val h = whole * (v / maxOf(sum, 0.0001)).toFloat(); drawRect(colors[j], Offset(x(i).toPx() - w / 2, at - h + 0.75.dp.toPx()), Size(w, maxOf(1.dp.toPx(), h - 1.5.dp.toPx()))); at -= h } }
            }
        }
        for (i in 0..4) At(axis / 2 - 4.dp, y(top * i / 4)) { W(clock(floor(top * i / 4)), 12.5, FontWeight.SemiBold, Palette.text2, face = Face.NUMBER, lines = 1) }
        days.forEachIndexed { i, (d, p) ->
            if (week && p != null) At(x(i), y(p.sum()) - 12.dp) { W(clock(p.sum()), 13.5, FontWeight.SemiBold, face = Face.NUMBER, lines = 1) }
            if (week || i % 7 == 0) At(x(i), plot + 26.dp) { Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) { W(if (week) weekday(d, ar, true) else month(d, ar), if (ar && week) 11.0 else 13.0, color = Palette.text2, lines = 1); W(dayNumber(d), 12.0, FontWeight.SemiBold, Palette.text2, lines = 1) } }
        }
        Scrub(days.mapIndexed { i, d -> if (d.second == null) null else x(i) to 0.dp }, plot) { Reading(clock(days[it].second!!.sum()), dayTitle(days[it].first, ar)) }
    }
}

@Composable
private fun ZoneWords(z: HeartZones?) {
    WordsCard(tr("What is heart rate zone training?")) {
        Para("Wateen splits your heart rate into five zones, from an easy walk to an all-out sprint. Each zone is a share of your heart rate reserve: the gap between your resting heart rate and your max.")
        Para("As your fitness changes, your resting heart rate moves, so your zones move with it.")
        val names = listOf("Very light", "Easy", "Moderate", "Hard", "All out"); val shares = listOf("50–59%", "60–69%", "70–79%", "80–89%", "90–100%")
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (i in 4 downTo 0) W("• " + tr("Zone %lld (%@): %@", i + 1, z?.let { tr("%lld–%lld bpm", it.lowerBounds[i].toInt(), it.upperBounds[i].toInt()) } ?: shares[i], tr(names[i])), 17.0, color = Palette.text2)
        }
        Pyramid()
    }
    WordsCard(tr("Why does exercise intensity matter?")) {
        Para("Most of your weekly time in zones 1-3 builds your aerobic base: a heart and muscles that keep going for longer with less effort. It's the base everything else stands on.")
        Para("Short spells in zones 4-5 push your heart to pump harder and teach your body to handle hard efforts. They also cost more recovery, so space them out.")
        Para("A week that mixes both, with easy days between the hard ones, tends to raise fitness without running you down.")
    }
}

/** Zone 1 at the wide base, zone 5 at the tip. */
@Composable
private fun Pyramid() = LeftToRight {
    val ink = Palette.text.now
    BoxWithConstraints(Modifier.padding(top = 8.dp).fillMaxWidth().height(170.dp).clearAndSetSemantics {}) {
        val h = maxHeight; val w = minOf(maxWidth, h * 1.15f); val mid = maxWidth / 2; val band = h / 5
        Canvas(Modifier.matchParentSize()) {
            for (i in 0..4) {
                val low = (h - band * i).toPx(); val high = low - band.toPx() + 2.dp.toPx(); val c = mid.toPx()
                fun half(y: Float) = w.toPx() / 2 * y / size.height
                drawPath(Path().apply { moveTo(c - half(low), low); lineTo(c + half(low), low); lineTo(c + half(high), high); lineTo(c - half(high), high); close() }, if (i == 0) ink.copy(alpha = 0.12f) else zoneTints[i].copy(alpha = 0.35f))
            }
        }
        for (i in 0..4) At(mid, h - band * (i + 0.5f) + 3.dp) { W("${i + 1}", 15.0, FontWeight.Bold, tint = if (i == 0) ink else zoneTints[i], lines = 1) }
    }
}

@Composable
private fun StrengthWords(types: List<ActivityType>) {
    WordsCard(tr("What is strength activity time?")) { Para("Time spent working your muscles against resistance: weights, machines, your own body weight or bands."); Para("Wateen reads heart rate only, so it counts the time rather than the load on your muscles.") }
    WordsCard(tr("The full-body benefits of strength training")) { Para("Regular strength work keeps muscle and bone strong as you age, helps your body handle blood sugar, and makes everyday jobs like carrying, climbing stairs and getting up easier.") }
    WordsCard(tr("Which activities count towards strength activity time?")) { Column(verticalArrangement = Arrangement.spacedBy(6.dp)) { for (t in types) if (t.group == "strength" || t.id == "gym") W("• " + tr(t.name), 17.0, color = Palette.text2) } }
}
