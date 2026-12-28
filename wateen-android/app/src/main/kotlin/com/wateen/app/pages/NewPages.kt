package com.wateen.app.pages

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.home.Spark
import com.wateen.app.home.WeekPoint
import com.wateen.shared.health.*

// What the new design's pages share, and its Recovery and Sleep pages (NewPages.swift). Settings > App settings > New design.
// The same numbers as the earlier pages, from the same readings; only the layout differs.

/** The soft light behind a page's ring, in its colour. It scrolls away with it. */
@Composable
internal fun Modifier.ringGlow(tone: Tone?): Modifier {
    val color = tone?.now?.copy(alpha = if (LocalDark.current) 0.32f else 0.16f) ?: return this
    return drawBehind {
        val r = 255.dp.toPx(); val at = Offset(size.width / 2, 130.dp.toPx())
        drawCircle(Brush.radialGradient(listOf(color, color.copy(alpha = 0f)), at, r), r, at)
    }
}

/** What the ring means today: a title and a line. */
@Composable
internal fun Says(title: String, line: String?) = Column(Modifier.fillMaxWidth().padding(top = 22.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
    W(title, 22.0, FontWeight.SemiBold, modifier = Modifier.semantics { heading() }, align = TextAlign.Center)
    if (line != null) W(line, 15.5, color = Palette.body, align = TextAlign.Center)
}

@Composable
internal fun Head(title: String, trailing: @Composable () -> Unit = {}) = Title(title, Modifier.padding(top = 26.dp, bottom = 6.dp).padding(horizontal = 4.dp), trailing)

/** Last night's value, a [note] and your usual under it, and the last seven days as a small line. Opens the month's trend. */
@Composable
internal fun PageTile(title: String, place: String, tint: Tone, value: Double?, usual: Double?, week: List<Double?>, unit: String? = null, higherIsBetter: Boolean = true, step: Double = 0.5, level: Level? = null, modifier: Modifier, format: (Double) -> String) {
    val go = LocalGo.current
    val higher = if (value == null || usual == null || format(value) == format(usual)) null else if (value > usual + step) true else if (value < usual - step) false else null
    Column(modifier.tap(tr("Trend view")) { go("$place/month") }.card(18.dp).padding(15.dp).semantics(mergeDescendants = true) {}) {
        W(tr(title), 14.0, FontWeight.SemiBold, Palette.text2, lines = 1, shrinkTo = 0.7)
        Row(Modifier.padding(top = 3.dp), Arrangement.spacedBy(4.dp)) {
            W(value?.let(format) ?: "—", 31.0, FontWeight.Bold, if (value == null) Palette.text3 else Palette.text, Modifier.alignByBaseline(), Face.NUMBER, lines = 1, shrinkTo = 0.6)
            if (value != null && unit != null) W(tr(unit), 13.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1)
            if (higher != null) Box(Modifier.padding(start = 3.dp).align(Alignment.CenterVertically)) { Glyph(if (higher) Icon.UP else Icon.DOWN, 9.dp, if (higher == higherIsBetter) SleepTint.optimal else SleepTint.poor) }
        }
        if (level != null) Row(Modifier.padding(top = 2.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
            Box(Modifier.size(8.dp).background(level.tone.now, CircleShape)); W(tr(level.word), 13.0, FontWeight.SemiBold, if (level == Level.SUFFICIENT) Palette.text2 else level.tone, lines = 1)
        }
        if (usual != null) W(tr("Usually %@", format(usual)), 12.5, color = Palette.text2, modifier = Modifier.padding(top = 1.dp), lines = 1)
        val points = week.mapIndexedNotNull { i, v -> v?.let { WeekPoint(week.lastIndex - i, it) } }
        if (points.size >= 2) { Spacer(Modifier.weight(1f)); Spark(points, tint.now) }
    }
}

@Composable
internal fun Two(content: @Composable RowScope.() -> Unit) = Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(12.dp), content = content)

@Composable
internal fun PickChip(title: String, on: Boolean, name: String = title, modifier: Modifier = Modifier, tap: () -> Unit) = Box(modifier.heightIn(min = 44.dp).tap(tr(name), onClick = tap).semantics { selected = on }, Alignment.Center) {
    Box(Modifier.background(if (on) Palette.ink.now else Palette.text.now.copy(alpha = 0.08f), CircleShape).heightIn(min = 34.dp).padding(horizontal = 14.dp), Alignment.Center) {
        W(tr(title), 13.5, FontWeight.SemiBold, if (on) Palette.onInk else Palette.text, lines = 1)
    }
}

/** The week one number at a time, instead of a card for each. */
@Composable
internal fun WeekCard(charts: List<WeekChart>) {
    val go = LocalGo.current
    var picked by rememberSaveable { mutableStateOf(charts.first().place) }
    val chart = charts.firstOrNull { it.place == picked } ?: charts.first()
    Column(Modifier.fillMaxWidth().card(18.dp).padding(vertical = 16.dp)) {
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) {
            for (c in charts) {
                PickChip(c.short, c === chart, c.title) { picked = c.place }
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 6.dp).tap(tr("Trend view")) { go(chart.place) }.heightIn(min = 44.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
            Caps(tr(chart.title), 12.0, modifier = Modifier.weight(1f))
            W(tr("Trend view"), 13.0, color = Palette.text2, lines = 1); Glyph(Icon.FORWARD, 12.dp, Palette.text2, 1.8.dp)
        }
        Column(Modifier.padding(top = 8.dp).padding(horizontal = 16.dp)) { key(chart.place) { chart.content(this) } }
    }
}

// MARK: Recovery

/** The part that added most to today's Recovery and the one that took most away, of a point or more. */
internal fun moved(s: RecoveryScore): kotlin.Pair<RecoveryScore.Kind?, RecoveryScore.Kind?> =
    s.drivers.filter { it.points >= 1 }.maxByOrNull { it.points }?.kind to s.drivers.filter { it.points <= -1 }.minByOrNull { it.points }?.kind

private fun helped(k: RecoveryScore.Kind) = when (k) {
    RecoveryScore.Kind.HRV -> "Your HRV helped most."; RecoveryScore.Kind.RESTING_HR -> "Your resting heart rate helped most."; RecoveryScore.Kind.SLEEP -> "Your sleep helped most."
}
private fun heldBack(k: RecoveryScore.Kind) = when (k) {
    RecoveryScore.Kind.HRV -> "Your HRV held it back most."; RecoveryScore.Kind.RESTING_HR -> "Your resting heart rate held it back most."; RecoveryScore.Kind.SLEEP -> "Short sleep held it back most."
}

internal fun recoverySays(r: RecoveryReading, w: Words): kotlin.Pair<String, String?> {
    val score = r.score ?: return if (r.nightsLeft > 0) w.tr("Getting to know you") to w.tr("Your scores appear after a few nights with the band.")
        else w.tr("No night yet") to w.tr("Sleep with the band on to see your Recovery.").takeIf { r.label == null }
    val title = w.tr(if (score >= 67) "You're recovered." else if (score >= 34) "You're partly recovered." else "Your body needs rest.")
    val (up, down) = r.recovery?.takeIf { r.label == null }?.let(::moved) ?: (null to null)
    val line = listOfNotNull(up?.let { w.tr(helped(it)) }, down?.let { w.tr(heldBack(it)) }).joinToString(" ")
    return title to line.ifEmpty { null }
}

@Composable
internal fun NewRecovery(r: RecoveryReading) {
    val go = LocalGo.current
    val title = r.label?.let { dayTitle(it, isArabic) } ?: tr("Today")
    val week = r.week
    InnerPage(title, trailing = { RingButton(Icon.INFO, tr("About recovery")) { go("guide/recovery") } }) {
        Box(Modifier.ringGlow(r.score?.let(Palette::recovery))) { RecoveryRing(r.score) }
        val (says, line) = recoverySays(r, LocalWords.current)
        Says(says, line)
        Column(Modifier.padding(top = 24.dp), Arrangement.spacedBy(12.dp)) {
            Two {
                PageTile("HRV", "trend/HRV", Palette.hrv, r.night?.rmssd, week.usual[TrendMetric.HRV], week.of(TrendMetric.HRV), "ms", modifier = Modifier.weight(1f).fillMaxHeight()) { decimal(it, 0) }
                PageTile("Resting HR", "trend/RESTING_HR", Palette.heartRate, r.night?.restingHR, week.usual[TrendMetric.RESTING_HR], week.of(TrendMetric.RESTING_HR), "bpm", false, modifier = Modifier.weight(1f).fillMaxHeight()) { decimal(it, 0) }
            }
            Two {
                PageTile("Respiratory rate", "trend/BREATHING", Palette.water, r.night?.respiratoryRate, week.usual[TrendMetric.BREATHING], week.of(TrendMetric.BREATHING), null, false, 0.05, modifier = Modifier.weight(1f).fillMaxHeight()) { decimal(it, 1) }
                PageTile("Sleep performance", "trend/SLEEP_SCORE", Palette.sleep, r.sleep?.toDouble(), week.usual[TrendMetric.SLEEP_SCORE], week.of(TrendMetric.SLEEP_SCORE), modifier = Modifier.weight(1f).fillMaxHeight(), format = ::percent)
            }
            if (r.label == null) { RecoveryCalibration(r.baseline); Moved(r, 18.dp) }
            val chips = r.chips()
            if (chips.isNotEmpty()) Behaviour(chips)
        }
        if ((week.of(TrendMetric.RECOVERY) + week.of(TrendMetric.HRV)).any { it != null }) { Head("Weekly Trends"); WeekCard(recoveryCharts(week)) }
        if (r.label == null) { Head("Your usual"); Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { UsualTiles(r.baseline); GuideLink(go) } }
    }
}

// MARK: Sleep

internal enum class NightView(val title: String) { STAGES("Stages"), HEART("Heart rate"), STRESS("Stress") }

internal fun sleepSays(r: SleepReading, w: Words, arabic: Boolean): kotlin.Pair<String, String?> {
    val n = r.night ?: return w.tr("No night yet") to w.tr("Sleep with the band on to see your night.").takeIf { r.label == null }
    val title = w.tr(when (val s = r.score?.score) { null -> "This night isn't scored."; else -> when (Level.of(s.toDouble(), 85.0, 70.0)) { Level.OPTIMAL -> "You slept well."; Level.SUFFICIENT -> "A decent night."; Level.POOR -> "Not your best night." } })
    return title to w.tr("You slept %@ and needed %@.", duration(n.asleepMinutes, arabic), duration(r.need * 60, arabic))
}

@Composable
internal fun NewSleep(r: SleepReading, share: (() -> Unit)? = null, start: NightView = NightView.STAGES) {
    val go = LocalGo.current
    var info by remember { mutableStateOf<SleepInfo?>(null) }
    val open = { i: SleepInfo -> info = i }
    val title = r.label?.let { dayTitle(it, isArabic) } ?: tr("Today")
    InnerPage(title, trailing = {
        if (share != null) RingButton(Icon.SHARE, tr("Share last night"), share)
        RingButton(Icon.INFO, tr("About sleep")) { go("guide/sleep") }
    }) {
        val night = r.night; val week = r.detail.week; val before = week.dropLast(1)
        Box(Modifier.fillMaxWidth().ringGlow(Palette.sleep.takeIf { r.score?.score != null }).padding(top = 8.dp), Alignment.Center) { Box(Modifier.tap(tr("Trend view")) { go("trend/SLEEP_SCORE/month") }) { SleepRing(r.score?.score?.coerceIn(0, 100)) } }
        val (says, line) = sleepSays(r, LocalWords.current, isArabic)
        Says(says, line)
        Column(Modifier.padding(top = 24.dp), Arrangement.spacedBy(12.dp)) {
            val stress = night?.let { StressShares.of(r.detail.stress, it.inBed, it.outOfBed)?.highPercent }
            @Composable fun RowScope.tile(name: String, m: TrendMetric, value: Double?, usual: Double?, days: List<Double?>, level: Level?, higherIsBetter: Boolean = true) =
                PageTile(name, "trend/${m.name}", Palette.sleep, value, usual, days, null, higherIsBetter, level = level, modifier = Modifier.weight(1f).fillMaxHeight(), format = ::percent)
            Two {
                tile("Hours vs. needed", TrendMetric.HOURS_NEEDED, r.score?.hours, before.mapNotNull { it.hoursPercent }.mean(), week.map { it.hoursPercent }, r.score?.let { Level.of(it.hours, 85.0, 70.0) })
                tile("Sleep consistency", TrendMetric.CONSISTENCY, r.score?.regularity, before.mapNotNull { it.consistency }.mean(), week.map { it.consistency }, r.score?.regularity?.let { Level.of(it, 80.0, 70.0) })
            }
            Two {
                tile("Sleep efficiency", TrendMetric.EFFICIENCY, r.score?.efficiency, r.prior.map { it.efficiency * 100 }.mean(), week.map { d -> d.night?.let { it.efficiency * 100 } }, r.score?.let { Level.of(it.efficiency, 85.0, 70.0) })
                tile("High sleep stress", TrendMetric.SLEEP_STRESS, stress, before.mapNotNull { it.stress?.highPercent }.mean(), week.map { it.stress?.highPercent }, stress?.let(Level::stress), false)
            }
            if (r.label == null) SleepCalibration(r)
        }
        Head("Last Night's Sleep")
        if (night == null) BigCard(top = 16.dp, bottom = 16.dp) { PendingNote(tr("Wear the band tonight. After the first night you'll see stages and time asleep. Patterns need about two weeks.")) }
        else Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            NightCard(r, night, start, open)
            Part { CardHead("Hours vs. needed") { open(SleepInfo.NEEDED) }; NeedParts(night, r) }
            ConsistencyCard(week, r.score?.regularity, null, open, Modifier, number = false)
            Part { CardHead("Sleep efficiency") { open(SleepInfo.EFFICIENCY) }; WakeBars(night) }
            if (r.label == null) { BodyTiles(r, night); QualityCard(night) }
        }
        if (week.any { it.night != null }) { Head("Weekly Trends"); WeekCard(sleepCharts(week)) }
        if (r.label == null) { Head("Tonight"); Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { Tonight(r) } }
    }
    info?.let { InfoSheet(it) { info = null } }
}

@Composable
internal fun Part(content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxWidth().card(18.dp).padding(16.dp), content = content)

/** The night, seen one way at a time: its stages, your heart rate or your stress. */
@Composable
private fun NightCard(r: SleepReading, night: SleepNight, start: NightView, open: (SleepInfo) -> Unit) = Part {
    var view by rememberSaveable { mutableStateOf(start) }
    CardHead("Hours of sleep") { open(if (view == NightView.STRESS) SleepInfo.STRESS else SleepInfo.HOURS) }
    Row(Modifier.fillMaxWidth().padding(top = 2.dp, bottom = 14.dp), Arrangement.SpaceBetween, Alignment.Bottom) {
        Versus(night.asleepMinutes, r.prior.map { it.asleepMinutes }.mean()) { clock(it) }
        W(tr("%@ to %@", timeText(night.inBed, isArabic), timeText(night.outOfBed, isArabic)), 14.0, color = Palette.text2, lines = 1)
    }
    Segments(NightView.entries.map { it to it.title }, view) { view = it }
    Spacer(Modifier.height(18.dp))
    when (view) {
        NightView.STAGES -> { StagesChart(night, 110.dp); StageRows(night, r.prior, dots = true) }
        NightView.HEART -> {
            NightHeart(r.detail.heart, night.inBed, night.outOfBed)
            r.detail.heart.takeIf { it.size > 1 }?.let { h -> W(tr("Lowest %@, highest %@", bpm(h.minOf { it.bpm }), bpm(h.maxOf { it.bpm })), 14.0, color = Palette.text2, modifier = Modifier.padding(top = 12.dp)) }
        }
        NightView.STRESS -> NightStressLevels(night, r.detail.stress, r.hrvReady)
    }
}
