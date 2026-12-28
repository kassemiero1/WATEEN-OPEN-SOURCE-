package com.wateen.app.home

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.Dp
import com.wateen.app.design.*

// The lower half of the iPhone's Home: tonight's sleep, My Journal, calibration and My Dashboard.

/** [bedtime] and [wake] are clock times without AM or PM; [alarm] is the alarm's mode when one is on. */
data class Tonight(val bedtime: String, val wake: String, val alarm: String? = null, /** The wake time with AM or PM. */ val wakeTime: String? = null,
                   /** Bedtime has passed and the wake time hasn't come: "Now", as WHOOP says it. */ val bedNow: Boolean = false)

/** One day of this week in the Journal card. */
data class JournalDay(val short: String, val full: String, val logged: Boolean, val today: Boolean)

enum class Trend { UP, DOWN, FLAT }

/** A dashboard row: today's value over the 30-day normal. Null means no reading. [good] is null when neither way is better. */
data class DashItem(val metric: DashMetric, val value: String? = null, val normal: String? = null, val trend: Trend = Trend.FLAT, val good: Boolean? = null)

/** My Dashboard's rows, in the iPhone's order. [key] is the name it saves. [page] is null for rows that open nothing. */
enum class DashMetric(val key: String, val title: String, val icon: Icon, val page: String?) {
    HRV("hrv", "Heart rate variability", Icon.PULSE, "trend/HRV"), RESTING_HR("restingHR", "Resting heart rate", Icon.HEART_LINE, "trend/RESTING_HR"), STEPS("steps", "Steps", Icon.STEPS, "trend/STEPS"),
    ZONES_LOW("zones13", "HR zones 1-3 (weekly)", Icon.HEART_CARD, "zones/low"), ZONES_HIGH("zones45", "HR zones 4-5 (weekly)", Icon.HEART_CARD, "zones/high"), STRENGTH("strengthTime", "Strength activity time", Icon.DUMBBELL, "zones/strength"),
    VO2("vo2max", "VO₂ max", Icon.LUNGS, "trend/VO2"), CALORIES("calories", "Calories", Icon.FLAME_LINE, "trend/CALORIES"),
    STRESS_CHART("stressChart", "Stress monitor", Icon.WAVEFORM, "stress"), WEEK_CHART("strainRecoveryChart", "Strain & recovery", Icon.CHART, "strain"), SLEEP_DEBT("sleepDebt", "Sleep debt", Icon.MOON_SLEEP, "trend/SLEEP_DEBT"),
    AVG_HR("avgHR", "Average heart rate", Icon.HEART_LINE, null), DAY_STRAIN("dayStrain", "Day strain", Icon.BOLT, "trend/STRAIN"), ASLEEP("hoursOfSleep", "Hours of sleep", Icon.BED, "trend/SLEEP_HOURS"),
    ZONES_ALL("zonesAll", "HR zones all (weekly)", Icon.HEART_CARD, null), RECOVERY("recovery", "Recovery", Icon.SYNC, "trend/RECOVERY"), BREATHING("respiratoryRate", "Respiratory rate", Icon.LUNGS, "trend/BREATHING"),
    RESTORATIVE("restorativePct", "Restorative sleep (%)", Icon.MOON_LINE, null), RESTORATIVE_HOURS("restorativeHours", "Restorative sleep (hours)", Icon.MOON_LINE, "trend/RESTORATIVE"),
    CONSISTENCY("sleepConsistency", "Sleep consistency", Icon.CLOCK_BACK, "trend/CONSISTENCY"), EFFICIENCY("sleepEfficiency", "Sleep efficiency", Icon.BARS, "trend/EFFICIENCY"), NEEDED("sleepNeeded", "Sleep needed", Icon.BED, null),
    PERFORMANCE("sleepPerformance", "Sleep performance", Icon.MOON_LINE, "trend/SLEEP_SCORE"), IN_BED("timeInBed", "Time in bed", Icon.BED, "trend/TIME_IN_BED"), WEIGHT("weight", "Weight", Icon.SCALES, null),
    WATER("water", "Water", Icon.DROP, null), CAFFEINE("caffeine", "Caffeine", Icon.CUP, null), PROTEIN("protein", "Protein", Icon.FORK, null), SKIN_TEMP("skinTemp", "Skin temperature", Icon.THERMOMETER, "trend/SKIN_TEMP");

    val chart get() = this == STRESS_CHART || this == WEEK_CHART
    /** Taken off Home by "Hide recovery & sleep". */
    val sleepy get() = this in setOf(RECOVERY, WEEK_CHART, ASLEEP, RESTORATIVE, RESTORATIVE_HOURS, CONSISTENCY, EFFICIENCY, NEEDED, PERFORMANCE, IN_BED, SLEEP_DEBT)
    companion object {
        /** What Home starts with. */
        val START = entries.take(11)
    }
}

private val good = Tone(0x1E9E5A, 0x6EEDA5)

@Composable
private fun CardHead(title: String, size: Double = 11.3) = Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
    Caps(title, size)
    Glyph(Icon.FORWARD, 15.dp, weight = 1.6.dp)
}

@Composable
fun TonightCard(t: Tonight, modifier: Modifier, corner: Dp = 12.dp) = Column(modifier.fillMaxWidth().tap(onClick = opens("alarm")).card(corner).padding(start = 16.dp, end = 16.dp, top = 17.dp, bottom = 16.dp)) {
    CardHead(tr("Tonight's sleep"))
    Row(Modifier.padding(top = 22.dp)) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
            Row(Modifier.height(25.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Glyph(Icon.SUNSET, 23.dp, weight = 1.4.dp)
                if (t.bedNow) W(tr("Now"), 21.0, FontWeight.Bold) else W(t.bedtime, 21.0, FontWeight.Bold, face = Face.NUMBER)
            }
            Caps(tr("Recommended bedtime"), 10.8, Palette.text2, align = TextAlign.Center)
        }
        val dots = Palette.text3.now
        Canvas(Modifier.padding(top = 12.dp).size(58.dp, 1.dp)) {
            val dash = 3.dp.toPx()
            drawLine(dots, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash)))
        }
        Column(Modifier.weight(1f), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
            Row(Modifier.height(25.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                BandAlarmGlyph()
                W(t.wake, 21.0, FontWeight.Bold, face = Face.NUMBER)
            }
            Column(verticalArrangement = Arrangement.spacedBy(6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(7.dp).background((if (t.alarm != null) good else Palette.text3).now, CircleShape))
                    Caps(tr(if (t.alarm != null) "Alarm on" else "Alarm off"), 10.8, if (t.alarm != null) good else Palette.text2)
                }
                t.alarm?.let { Caps(it, 10.8, Palette.text2) }
            }
        }
    }
    HomeButton(Icon.PENCIL_SOLID, tr("Edit alarm"), Modifier.padding(top = 20.dp).fillMaxWidth(), "alarm")
}

@Composable
fun JournalCard(days: List<JournalDay>, modifier: Modifier) = Column(modifier.fillMaxWidth().tap(onClick = opens("journal")).card().padding(start = 16.dp, end = 16.dp, top = 17.dp, bottom = 16.dp)) {
    CardHead(tr("My Journal"))
    Row(Modifier.fillMaxWidth().padding(top = 35.dp), Arrangement.Center) {
        for (d in days) {
            val state = tr(if (d.logged) "Logged" else "Not logged")
            Column(Modifier.width(45.3.dp).clearAndSetSemantics { contentDescription = d.full; stateDescription = state }, Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
                Caps(d.short, 9.5, if (d.today) Palette.text else Palette.text2, lines = 1, shrinkTo = 0.7)
                JournalMark(d.logged, d.today)
            }
        }
    }
    HomeButton(Icon.BULB, tr("Behavior insights"), Modifier.padding(top = 31.dp).fillMaxWidth(), "impacts")
}

private val emptyRing = Tone(0xC9CDD0, 0x55585A)

/** A green tick, today's open ring, or an empty circle. */
@Composable
private fun JournalMark(logged: Boolean, today: Boolean) = Box(Modifier.size(20.dp), Alignment.Center) {
    val ring = emptyRing.now
    val green = good.now
    Canvas(Modifier.fillMaxSize()) {
        if (logged) return@Canvas drawCircle(green)
        val line = Stroke(2.dp.toPx(), cap = StrokeCap.Round)
        drawCircle(ring, style = line)
        if (today) drawArc(green, -90f, 108f, false, style = line)
    }
    if (logged) Glyph(Icon.CHECK, 11.dp, Tone(0x000000, 0x000000), 2.3.dp)
}

/** Until Recovery knows you: nights left of three. */
@Composable
fun CalibrationCard(left: Int, modifier: Modifier) = Column(modifier.fillMaxWidth().tap(onClick = opens("calibration")).card().padding(horizontal = 20.dp, vertical = 22.dp), Arrangement.spacedBy(18.dp)) {
    CardHead(tr("Calibration timeline"), 12.0)
    Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
        W(if (left == 1) tr("One more night to a fully personal Recovery.") else tr("%lld more nights to a fully personal Recovery.", left), 15.5, color = Palette.text2, modifier = Modifier.weight(1f), lineSpacing = 3.0)
        val done = maxOf(0, 3 - left)
        Dial(done / 3.0, Palette.ai, 56.dp, 4.dp) { W("$done/3", 17.0, FontWeight.Bold) }
    }
}

@Composable
fun CustomizeButton() = Row(Modifier.height(36.dp).tap(onClick = opens("dashboard")), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
    Caps(tr("Customize"), 11.3)
    Glyph(Icon.PENCIL_SOLID, 18.dp, Palette.text)
}

@Composable
internal fun Personalizing() = Column(Modifier.padding(top = 6.dp), Arrangement.spacedBy(6.dp)) {
    W(tr("Personalization in progress"), 16.0, FontWeight.SemiBold)
    W(tr("As your band calibrates to your body, you'll gain more insight into your trends here."), 15.0, color = Palette.body)
}

@Composable
fun Dashboard(items: List<DashItem>, nightsLeft: Int, stress: StressChart?, days: List<WeekDay>) {
    if (nightsLeft > 0) Personalizing()
    Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(14.dp)) {
        for (item in items) {
            when (item.metric) {
                DashMetric.STRESS_CHART -> stress?.let { Box(Modifier.tap(onClick = opens("stress"))) { StressCard(it, nightsLeft) } }
                DashMetric.WEEK_CHART -> if (days.isNotEmpty()) Box(Modifier.tap(onClick = opens("strain"))) { WeekCard(days) }
                else -> DashRow(item)
            }
        }
    }
}

@Composable
private fun DashRow(d: DashItem) = Row(
    Modifier.fillMaxWidth().then(d.metric.page?.let { Modifier.tap(onClick = opens(it)) } ?: Modifier).heightIn(min = 58.dp).card().padding(horizontal = 16.dp, vertical = 10.dp).semantics(mergeDescendants = true) {},
    Arrangement.spacedBy(9.dp), Alignment.CenterVertically,
) {
    Box(Modifier.width(20.dp), Alignment.Center) { Glyph(d.metric.icon, 20.dp, weight = 1.3.dp) }
    Caps(tr(d.metric.title), 11.3, modifier = Modifier.weight(1f), lines = 1, shrinkTo = 0.7)
    if (d.metric == DashMetric.VO2 && d.value == null) return@Row Glyph(Icon.FORWARD, 14.dp, weight = 1.9.dp)
    LeftToRight {
        Column(horizontalAlignment = Alignment.End) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                W(d.value ?: "—", 19.0, FontWeight.Bold, if (d.value == null) Palette.text3 else Palette.text, face = Face.NUMBER)
                val tone = if (d.trend == Trend.FLAT || d.good == null) Palette.text3 else if (d.good) Palette.recoveryHigh else Palette.heartRate
                when (d.trend) {
                    Trend.FLAT -> Box(Modifier.size(5.dp).background(tone.now, CircleShape))
                    else -> Glyph(if (d.trend == Trend.UP) Icon.UP else Icon.DOWN, 9.dp, tone)
                }
            }
            d.normal?.let { W(it, 11.0, FontWeight.SemiBold, Palette.text2, Modifier.padding(end = 15.dp), Face.NUMBER) }
        }
    }
}
