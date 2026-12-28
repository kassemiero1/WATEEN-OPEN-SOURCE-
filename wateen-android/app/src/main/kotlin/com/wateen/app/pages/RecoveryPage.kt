package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.shared.health.*
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.exp

// RecoveryView.swift.

/** What the Recovery page shows for one day. [label] is null for today. [habits]: names of yesterday's habits that can move it. */
data class RecoveryReading(
    val label: Moment? = null, val night: SleepNight? = null, val score: Int? = null, val sleep: Int? = null, val week: Week,
    val habits: List<String> = emptyList(), val yesterdayStrain: Double? = null, val recovery: RecoveryScore? = null, val baseline: Baseline? = null, val nightsLeft: Int = 0,
) {
    companion object { val metrics = listOf(TrendMetric.RECOVERY, TrendMetric.HRV, TrendMetric.RESTING_HR, TrendMetric.BREATHING, TrendMetric.SLEEP_SCORE) }
}

/** One of the four rows under a page's ring. */
@Composable
internal fun RingRow(title: String, icon: Icon, /** The trend it opens, on the month as in WHOOP. */ place: String, height: Int, size: Double, value: Double?, usual: Double?, scale: Double, higherIsBetter: Boolean = true, step: Double = 0.5, format: (Double) -> String) {
    val go = LocalGo.current
    Row(Modifier.fillMaxWidth().tap(tr("Trend view")) { go("$place/month") }.height(height.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Box(Modifier.width(24.dp), Alignment.Center) { Glyph(icon, 19.dp, Palette.text2, 1.4.dp) }
        Caps(tr(title), size, modifier = Modifier.weight(1f), lines = 1, shrinkTo = 0.7)
        if (value != null) Versus(value, usual, higherIsBetter, step, scale, format) else W("—", 24.0, FontWeight.Bold, Palette.text3, lines = 1)
    }
}

@Composable
fun RecoveryPage(r: RecoveryReading) {
    if (com.wateen.app.settings.LocalChoices.current.newDesign) return NewRecovery(r)
    val go = LocalGo.current
    val title = r.label?.let { dayTitle(it, isArabic) } ?: tr("Today")
    val week = r.week
    InnerPage(title, trailing = { RingButton(Icon.INFO, tr("About recovery")) { go("guide/recovery") } }) {
        RecoveryRing(r.score)
        Spacer(Modifier.height(30.dp))
        RingCard {
            RingRow("Heart rate variability", Icon.PULSE, "trend/HRV", 66, 10.3, r.night?.rmssd, week.usual[TrendMetric.HRV], 0.7) { decimal(it, 0) }; Rule()
            RingRow("Resting heart rate", Icon.HEART_LINE, "trend/RESTING_HR", 66, 10.3, r.night?.restingHR, week.usual[TrendMetric.RESTING_HR], 0.7, false) { decimal(it, 0) }; Rule()
            RingRow("Respiratory rate", Icon.LUNGS, "trend/BREATHING", 66, 10.3, r.night?.respiratoryRate, week.usual[TrendMetric.BREATHING], 0.7, false, 0.05) { decimal(it, 1) }; Rule()
            RingRow("Sleep performance", Icon.MOON_LINE, "trend/SLEEP_SCORE", 66, 10.3, r.sleep?.toDouble(), week.usual[TrendMetric.SLEEP_SCORE], 0.7, format = ::percent)
            VersusLegend(title)
        }
        val chips = r.chips()
        if (chips.isNotEmpty()) Behaviour(chips, Modifier.padding(top = 24.dp))
        if ((week.of(TrendMetric.RECOVERY) + week.of(TrendMetric.HRV)).any { it != null }) {
            Title("Weekly Trends", Modifier.padding(top = 34.dp, bottom = 10.dp).padding(horizontal = 4.dp))
            Column(verticalArrangement = Arrangement.spacedBy(16.dp)) { for (c in recoveryCharts(week)) TrendCard(c.title, c.place, c.content) }
        }
        if (r.label == null) More(r)
    }
}

/** A week of one number. [short]: its name where there is little room. */
/** [place] is the trend page the chart opens. */
internal class WeekChart(val title: String, val short: String, val place: String, val content: @Composable ColumnScope.() -> Unit) {
    constructor(title: String, short: String, metric: TrendMetric, content: @Composable ColumnScope.() -> Unit) : this(title, short, "trend/${metric.name}", content)
}

internal fun recoveryCharts(week: Week): List<WeekChart> {
    fun line(title: String, short: String, m: TrendMetric, digits: Int = 0) = WeekChart(title, short, m) { WeekLines(week.days, listOf(week.of(m) to SleepTint.line.now), above = true) { decimal(it, digits) } }
    return listOfNotNull(
        WeekChart("Recovery", "Recovery", TrendMetric.RECOVERY) {
            WeekBars(week.days, 100.0, week.of(TrendMetric.RECOVERY), ::percent) { i, v -> (if (i == 6 || v >= 67) Palette.recovery(v.toInt()) else SleepTint.neutralBar).now }
        },
        line("Heart rate variability", "HRV", TrendMetric.HRV), line("Resting heart rate", "Resting HR", TrendMetric.RESTING_HR),
        line("Respiratory rate", "Respiratory rate", TrendMetric.BREATHING, 1).takeIf { week.of(TrendMetric.BREATHING).any { it != null } },
        WeekChart("Sleep performance", "Sleep", TrendMetric.SLEEP_SCORE) { WeekBars(week.days, 100.0, week.of(TrendMetric.SLEEP_SCORE), ::percent) },
    )
}

/** What you did yesterday that may have moved today's numbers. */
@Composable
internal fun RecoveryReading.chips() = listOfNotNull(yesterdayStrain?.takeIf { it >= 10 }?.let { tr("%@+ strain", if (it >= 14) "14" else "10") }) + habits.map { tr(it) }

@Composable
internal fun RecoveryRing(score: Int?) = Box(Modifier.fillMaxWidth().padding(top = 8.dp), Alignment.Center) {
    val go = LocalGo.current
    val about = tr("Recovery") + ", " + (score?.let { "$it%" } ?: tr("No score yet"))
    Box(Modifier.tap(tr("Trend view")) { go("trend/RECOVERY/month") }.semantics { contentDescription = about }) {
        Dial(score?.let { it / 100.0 }, score?.let(Palette::recovery) ?: Palette.track, 244.dp, 16.dp) { RingWords(score?.toString(), "%", "Recovery") }
    }
}

/** The mark, the number and the name inside a page's big ring. */
@Composable
internal fun RingWords(value: String?, unit: String?, name: String) = Column(horizontalAlignment = Alignment.CenterHorizontally) {
    RingMark(); Spacer(Modifier.height(2.dp)); DialNumber(value, unit, 66.0)
    Caps(tr(name), 12.5, modifier = Modifier.padding(top = 6.dp), align = TextAlign.Center)
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun Behaviour(chips: List<String>, modifier: Modifier = Modifier) {
    val go = LocalGo.current
    BigCard(modifier.tap(tr("Behavior insights")) { go("journal") }) {
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            Glyph(Icon.BULB, 20.dp, Palette.text2, 1.4.dp); Caps(tr("Behavior insights"), 12.0, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 14.dp, Palette.text2, 1.8.dp)
        }
        W(tr("Some of what you did yesterday may have moved today's recovery."), 15.0, color = Palette.body, modifier = Modifier.padding(vertical = 14.dp))
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (c in chips) Row(Modifier.height(38.dp).border(1.5.dp, Palette.text.now.copy(alpha = 0.22f), RoundedCornerShape(10.dp)).padding(horizontal = 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Glyph(Icon.HOURGLASS, 14.dp, Palette.text, 1.7.dp); W(c, 15.0, FontWeight.Medium, lines = 1)
            }
        }
    }
}

@Composable
private fun More(r: RecoveryReading) = Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(16.dp)) {
    val go = LocalGo.current
    Title("More from Wateen", Modifier.padding(horizontal = 4.dp))
    RecoveryCalibration(r.baseline)
    Moved(r, 16.dp)
    UsualTiles(r.baseline)
    GuideLink(go)
}

@Composable
internal fun RecoveryCalibration(b: Baseline?) = CalibrationStrip(3, minOf(b?.hrvNights ?: 0, b?.rhrNights ?: 0), "Wear the band to sleep for %lld more nights to fully calibrate your recovery.")

@Composable
internal fun Moved(r: RecoveryReading, corner: androidx.compose.ui.unit.Dp) {
    Column(Modifier.fillMaxWidth().card(corner).padding(16.dp), Arrangement.spacedBy(14.dp)) {
        Caps(tr("What moved it"), 12.0)
        val s = r.recovery
        if (s != null) {
            s.drivers.forEach { DriverRow(it) }
            s.tempDelta?.takeIf { abs(it) >= 0.5 }?.let {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Glyph(Icon.THERMOMETER, 18.dp, Palette.caution, 1.6.dp)
                    W(tr("Skin temperature was %@° from your usual. It isn't part of the score, but a rise can come with illness.", signed(it)), 13.0, color = Palette.text2)
                }
            }
            Rule()
            W(if (s.isOwnMethod) tr("A normal day for you scores about %lld. The bars show how many points each part added or took away.", s.neutral)
              else tr("The score shown comes from the method that matched Whoop best in Lab > Scores. The bars show Wateen's own method (%lld), which uses the same inputs.", s.ownScore), 12.0, color = Palette.text2)
        } else PendingNote(if (r.nightsLeft > 0) tr("Learning your baseline: %lld more nights before your first score.", r.nightsLeft)
            else tr("Your recovery score needs a few nights with the band to learn your baseline HRV and resting heart rate."))
    }
}

/** Your usual ranges, and how many nights they come from. */
@Composable
internal fun UsualTiles(b: Baseline?) = Tiles(b?.lnRMSSD?.let { tr("%lld–%lld ms", exp(it.mean - it.sd).roundedInt(), exp(it.mean + it.sd).roundedInt()) } to "HRV range",
        b?.restingHR?.let { tr("%lld–%lld bpm", (it.mean - it.sd).roundedInt(), (it.mean + it.sd).roundedInt()) } to "Resting HR range", "${b?.nights ?: 0}" to "Nights used")

@Composable
internal fun GuideLink(go: (String) -> Unit) = LinkRow("Strain and recovery", "How the two work together, and your training zones", Icon.SYNC, Palette.activity) { go("guide/together") }

/** One part of Recovery as a bar pushing left (lower) or right (higher). */
@Composable
internal fun DriverRow(d: RecoveryScore.Driver) {
    val high = d.z >= 0.5; val low = d.z <= -0.5
    val (name, detail) = when (d.kind) {
        RecoveryScore.Kind.HRV -> "HRV" to if (high) "Higher than usual" else if (low) "Lower than usual" else "About usual"
        RecoveryScore.Kind.RESTING_HR -> "Resting HR" to if (high) "Higher than usual" else if (low) "Lower than usual" else "About usual"
        RecoveryScore.Kind.SLEEP -> "Sleep vs need" to if (high) "Enough sleep" else if (low) "Short of your need" else "A little short"
    }
    val tone = if (d.points >= 0) Palette.recoveryHigh else Palette.alert
    val about = tr(name) + ", " + tr(detail) + ", " + tr("%@ points", signed(d.points, 0))
    Column(Modifier.clearAndSetSemantics { contentDescription = about }, Arrangement.spacedBy(4.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            W(tr(name), 15.0, FontWeight.SemiBold, modifier = Modifier.alignByBaseline(), lines = 1)
            W(tr(detail), 12.0, color = Palette.text2, modifier = Modifier.weight(1f).alignByBaseline(), lines = 1)
            W(signed(d.points, 0), 15.0, FontWeight.SemiBold, tone, Modifier.alignByBaseline(), lines = 1)
        }
        val track = Palette.track.now; val mark = Palette.text3.now; val ink = tone.now
        LeftToRight {
            Canvas(Modifier.fillMaxWidth().height(8.dp)) {
                val half = size.width / 2; val round = CornerRadius(size.height / 2)
                drawRoundRect(track, cornerRadius = round)
                drawRect(mark, Offset(half, 0f), Size(1.dp.toPx(), size.height))
                val w = (half * abs(d.points).toFloat() / 25).coerceIn(4.dp.toPx(), half)
                drawRoundRect(ink, Offset(if (d.points >= 0) half else half - w, 0f), Size(w, size.height), round)
            }
        }
    }
}

private val upTint = Tone(0x1E7F4F, 0x0F5A3C)
private val downTint = Tone(0x8A5A1E, 0x5E4220)

@Composable
fun RecoveryGuide() = Guide("Recovery", "recovery") {
    BigHeading("What is recovery?")
    Para("A morning reading of how ready your body is for the day. Wateen compares last night with your own usual, never with other people.")
    Para("It doesn't tell you how much to train. It shows how well your body is coping with everything that loads it: training, work, worry, illness and short nights.")
    Para("Sleep matters a lot, but it isn't everything. Food, water, a late meal, travel or a stressful day can all show up here, so a good night can still bring a low score, and the other way round.")
    BigHeading("What do the colours mean?", 14.dp)
    Box(Modifier.fillMaxWidth(), Alignment.Center) { RecoveryScale() }
    Para("Recovery runs from 1 to 99%:")
    SubPara("Green (67% and up)", "Your body is well recovered. A hard day is a reasonable choice.", Palette.recoveryHigh)
    SubPara("Yellow (34–66%)", "Your body is holding steady. A normal day is fine; listen to how you feel before going all out.", Palette.recoveryMid)
    SubPara("Red (33% and under)", "Your body is working to recover. A lighter day, more water and an early night will help.", Palette.recoveryLow)
    BigHeading("How does Wateen work it out?", 14.dp)
    Column(Modifier.fillMaxWidth().padding(vertical = 10.dp).clearAndSetSemantics {}, Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
        Row(horizontalArrangement = Arrangement.spacedBy(34.dp)) { for (i in listOf(Icon.PULSE, Icon.HEART_LINE, Icon.MOON_LINE)) Glyph(i, 34.dp, Palette.text, 1.2.dp) }
        Glyph(Icon.DOWN_SOFT, 22.dp, Palette.text3, 1.8.dp)
        Dial(0.78, Palette.recoveryHigh, 96.dp, 8.dp) { WateenMark(26.dp) }
    }
    Para("Once the band has a few nights of your sleep, Wateen knows your usual numbers. Each morning it checks how far last night sat from them:")
    SubPara("Heart rate variability (HRV)", "The small changes in time between heartbeats while you sleep. Higher than your usual is a good sign. It counts the most.")
    SubPara("Resting heart rate", "Your lowest steady heart rate during sleep. Lower than your usual is a good sign.")
    SubPara("Sleep against your need", "How much of tonight's sleep need you got. Short nights pull the score down.")
    Para("Respiratory rate and skin temperature are shown beside the score but don't change it. A sudden change in either can be an early sign of illness.")
    BigHeading("How do I raise my recovery?", 14.dp)
    Habits()
    Para("Sleep is the biggest lever: go to bed at a steady time and give yourself enough hours for your need.")
    Para("Drink enough water through the day, keep dinner light and at least three hours before bed, and leave shisha, cigarettes and late caffeine out of the evening.")
    Para("Log your evenings in the Journal. After a few weeks, Wateen can show which habits move your recovery most.")
}

/** An (i) page: its words, then the key to how the number is worked out. */
@Composable
internal fun Guide(title: String, metric: String, content: @Composable ColumnScope.() -> Unit) {
    var method by remember { mutableStateOf(false) }
    InnerPage(title, side = 20.dp) {
        Column(Modifier.padding(top = 12.dp), Arrangement.spacedBy(14.dp)) { content(); OutlineButton("How Wateen works it out", Modifier.padding(top = 20.dp)) { method = true } }
    }
    if (method) MetricSheet(metric) { method = false }
}

/** Habits that help (up) and hurt (down). */
@Composable
private fun Habits() = LeftToRight {
    val items = listOf(Icon.BOOK to true, Icon.FORK to false, Icon.MOON_SLEEP to true, Icon.SMOKE to false, Icon.DROP to true, Icon.PHONE to false, Icon.WALK to true, Icon.PLANE to false, Icon.WIND to true)
    Column(Modifier.fillMaxWidth().padding(vertical = 10.dp).clearAndSetSemantics {}, Arrangement.spacedBy(24.dp), Alignment.CenterHorizontally) {
        for (row in items.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(26.dp)) {
            for ((icon, up) in row) Box(Modifier.size(84.dp, 64.dp), Alignment.Center) {
                Glyph(icon, 44.dp, Palette.text3, 1.dp)
                Box(Modifier.align(Alignment.BottomEnd).offset(y = 4.dp).size(26.dp).background((if (up) upTint else downTint).now, RoundedCornerShape(3.dp)), Alignment.Center) {
                    Glyph(if (up) Icon.UP else Icon.DOWN, 12.dp, Tone(0xFFFFFF, 0xFFFFFF))
                }
            }
        }
    }
}
