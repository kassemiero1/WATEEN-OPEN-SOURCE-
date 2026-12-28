package com.wateen.app.pages

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.background
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.settings.*
import com.wateen.shared.intake.CaffeineDose
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// SleepPlanViews.swift and the goal page of SleepGoals.swift.

/** Tonight's bedtime, wind-down, last meal and last coffee. [week]: hours asleep on the last nights. */
@Composable
fun PlanCard(now: Moment, week: List<Double>, doses: List<CaffeineDose>, controls: Boolean = true) {
    val c = LocalChoices.current
    val plan = c.plan(now, week, doses)
    Card {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { CardTitle(tr("Tonight's plan"), Icon.BED, Palette.sleep); ClaimChip(Claim.ESTIMATE) }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            W(if (now >= plan.bedtime && now < plan.wake) tr("Now") else timeText(plan.bedtime, isArabic), 28.0, FontWeight.Bold, face = Face.NUMBER, lines = 1, modifier = Modifier.alignByBaseline()); W(tr("in bed"), 15.0, color = Palette.text2, modifier = Modifier.alignByBaseline())
        }
        W(tr("For %@ of sleep before %@.", hoursText(c.targetHours(week, now = now)), timeText(plan.wake, isArabic)), 13.0, color = Palette.text2)
        Rule()
        PlanLine(Icon.MOON_SLEEP, "Wind down", timeText(plan.windDown, isArabic))
        PlanLine(Icon.FORK, "Last big meal", timeText(plan.lastMeal, isArabic))
        if (LocalProfile.current.caffeine) {
            PlanLine(Icon.CUP, "Last coffee", plan.coffeeCutoff?.let { if (it <= now + 300.0) tr("Now at the latest") else timeText(it, isArabic) } ?: tr("None today"))
            val left = plan.caffeineAtBedtime
            if (left >= 1) W(if (left > c.sleepSafe) tr("About %lld mg of caffeine will still be active at bedtime, above your %lld mg sleep-safe level.", left.toInt(), c.sleepSafe.toInt())
                else tr("About %lld mg of caffeine will still be active at bedtime.", left.toInt()), 12.0, color = if (left > c.sleepSafe) Palette.caution else Palette.text2)
        }
        if (!controls) return@Card
        Rule()
        StepLine("Sleep need", hoursText(c.sleepNeed), { c.sleepNeed -= 0.25 }.takeIf { c.sleepNeed > 6 }, { c.sleepNeed += 0.25 }.takeIf { c.sleepNeed < 10 })
        TimeField("Usual wake time", c.usualWake) { c.usualWake = it }
        val remind = LocalRemind.current
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) { W(tr("Wind-down reminder"), 15.0, modifier = Modifier.weight(1f)); Switch(c.windDown, Palette.sleep) { remind(it) } }
        W(tr("Uses your alarm time when an alarm is on. Once the band is paired, your need adapts to last night's sleep and today's strain."), 12.0, color = Palette.text3)
    }
}

/** Turns the wind-down reminder on or off, asking for notifications when needed. */
val LocalRemind = staticCompositionLocalOf<(Boolean) -> Unit> { {} }

@Composable
private fun PlanLine(icon: Icon, title: String, value: String) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
    Glyph(icon, 18.dp, Palette.text); W(tr(title), 15.0, modifier = Modifier.weight(1f)); W(value, 15.0, FontWeight.SemiBold, lines = 1)
}

/** Weekdays from the phone's first day; 1 is Sunday. */
fun weekdays(): List<Int> = (0..6).map { (java.util.Calendar.getInstance().firstDayOfWeek - 1 + it) % 7 + 1 }

@Composable
fun SleepGoalPage() = SettingsPage("Sleep goal") {
    val c = LocalChoices.current
    val cal = remember { Cal() }
    SettingsGroup("Sleep goal", "Your bedtime in Tonight's plan aims for this. Most adults do best on all of their need; less is fine for a busy stretch.") {
        for (g in SleepGoal.entries) PickRow(g.title, g.detail, c.sleepGoal == g, Palette.sleep) { c.sleepGoal = g }
    }
    SettingsGroup("Wake time by day", "For days off or early shifts. Days that are off use your usual wake time. An alarm that's on still comes first.") {
        val sunday = Moment(1_798_000_000.0).let { cal.addingDays(it, 1 - cal.weekday(it)) }
        for (d in weekdays()) Column(Modifier.fillMaxWidth().background(settingsFill.now, RoundedCornerShape(12.dp)).padding(horizontal = 18.dp, vertical = 12.dp), Arrangement.spacedBy(10.dp)) {
            val at = c.wakeSchedule[d]
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Caps(weekday(cal.addingDays(sunday, d - 1), isArabic, false), 13.0, modifier = Modifier.weight(1f))
                Switch(at != null, Palette.sleep) { on -> c.wakeSchedule = if (on) c.wakeSchedule + (d to c.usualWake) else c.wakeSchedule - d }
            }
            if (at != null) TimeField("Wake at", at) { c.wakeSchedule += d to it }
        }
    }
}
