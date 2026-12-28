package com.wateen.app.settings

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.R
import com.wateen.app.cycle.Contraception
import com.wateen.app.cycle.CycleGoal
import com.wateen.app.cycle.HormonalSetup
import com.wateen.app.design.*
import com.wateen.app.pages.*
import com.wateen.app.setup.goals
import com.wateen.app.setup.levels
import com.wateen.app.setup.why
import com.wateen.shared.intake.ActivityLevel
import com.wateen.shared.intake.WeightGoal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.abs

// The controls behind each settings row (SettingsView.swift, NotificationsView.swift, HideMetricsView.swift, TodayLayout.swift).

private val sexes = listOf("unset" to "Not set", "man" to "Male", "woman" to "Female")

@Composable
fun AccountPage() {
    val p = LocalProfile.current; val tools = LocalSettings.current; val edit = tools.edit
    SettingsPage("My account") {
        // Typed here first, so the letters never wait for the save.
        var name by remember { mutableStateOf(p.name) }
        FieldRow("First name", name, "Your first name") { name = it; edit(p.copy(name = it)) }
        MenuRow("Sex", p.sex, sexes) { edit(p.copy(sex = it)) }
        if (p.woman) ToggleRow("Cycle tracking", p.cycle) { edit(p.copy(cycle = it)) }
        ToggleRow("Caffeine", p.caffeine) { edit(p.copy(caffeine = it)) }
        ToggleRow("Hijri date", p.hijri) { edit(p.copy(hijri = it)) }
        SettingsGroup("Body and calories") {
            StepRow("Born in", p.birthYear.toDouble(), 1930.0..2015.0, format = { "${it.toInt()}" }) { edit(p.copy(birthYear = it.toInt())) }
            StepRow("Height", p.heightCm, 120.0..230.0, format = { tr("%lld cm", it.toInt()) }) { edit(p.copy(heightCm = it)) }
            StepRow("Weight", p.weightKg, 35.0..220.0, format = { tr("%lld kg", it.toInt()) }) { edit(p.copy(weightKg = it)) }
            MenuRow("Activity", p.level, ActivityLevel.entries.map { it to levels.getValue(it) }) { edit(p.copy(activity = it.key)) }
            MenuRow("Goal", p.goal, WeightGoal.entries.map { it to goals.getValue(it) }) { edit(p.copy(weightGoal = it.key)) }
        }
        val target = remember(p) { p.target(Moment.now()) }; val known = p.sex != "unset"
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            // Within the steppers' ranges, so the first tap doesn't jump.
            OutlinedPill(tr("Use %lld kcal · %lld g protein", target.kcal.toInt(), target.proteinG.toInt()), Palette.recoveryHigh, known) {
                edit(p.copy(kcalGoal = target.kcal.coerceIn(1200.0, 4500.0), proteinGoal = target.proteinG.coerceIn(40.0, 300.0), carbsGoal = target.carbsG.coerceIn(50.0, 500.0), fatGoal = target.fatG.coerceIn(20.0, 200.0)))
            }
            SettingsNote(if (!known) "Set Sex above for an accurate target." else tr(why.getValue(p.goal)) + " " +
                tr("Mifflin-St Jeor resting energy (%lld kcal) times your activity, then adjusted for your goal. Carbs %lld g and fat %lld g fill the rest.", target.restingKcal.toInt(), target.carbsG.toInt(), target.fatG.toInt()))
        }
        DarkPill("Run setup again", Modifier.padding(top = 8.dp), tools.setupAgain)
    }
}

@Composable
fun LanguagePage() {
    val tools = LocalSettings.current; val arabic = isArabic; val eastern = LocalWords.current.arabicDigits
    var changed by remember { mutableStateOf(false) }
    SettingsPage("Language preferences") {
        MenuRow("Language", arabic, listOf(true to "العربية", false to "English")) { if (it != arabic) { changed = true; tools.arabic(it) } }
        if (arabic) SettingsGroup("Digits") {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for ((on, sample) in listOf(false to "123", true to "١٢٣")) {
                    val name = tr(if (on) "Arabic digits" else "Western digits")
                    Box(Modifier.weight(1f).semantics { selected = on == eastern; contentDescription = name }.tap { tools.arabicDigits(on) }.outlined(on == eastern).heightIn(min = 52.dp), Alignment.Center) { W(sample, 17.0, FontWeight.SemiBold, asTyped = true) }
                }
            }
        }
        SettingsNote(if (changed) "Done. A few system texts, like Siri and notifications, switch the next time you open Wateen." else "Arabic switches the whole app to right-to-left, and lets you pick how numbers look.")
    }
}

/** A filled box, green around the picked one. */
@Composable
private fun Modifier.outlined(on: Boolean): Modifier = background(settingsFill.now, RoundedCornerShape(12.dp)).border(2.dp, if (on) Palette.recoveryHigh.now else Color.Transparent, RoundedCornerShape(12.dp))

private val looks = listOf("automatic" to "Automatic", "light" to "Light (appearance)", "dark" to "Dark")

@Composable
fun LookPage() {
    val c = LocalChoices.current; val go = LocalGo.current; val tools = LocalSettings.current
    var reset by remember { mutableStateOf(false) }
    SettingsPage("Appearance and Today") {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SettingsRow("Customise Today", Icon.LAYOUT) { go("settings/today") }
            SettingsRow("Sleep goal and wake times", Icon.BED) { go("sleepGoal") }
        }
        OutlinedPill(if (reset) "Introductions will show again" else "Show introductions again", enabled = !reset) { c.introsAgain(); reset = true }
        SettingsGroup("Appearance") { ChoiceChips(c.appearance, looks) { c.appearance = it } }
        SettingsGroup("App icon", "Pick the icon on your home screen. Some phones take a moment to show it.") {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                for ((key, name) in looks) {
                    val on = c.appIcon == key
                    // Automatic shows the icon Android uses now: the dark one.
                    val light = key == "light"
                    Column(Modifier.weight(1f).semantics { selected = on }.tap { c.appIcon = key; tools.icon(key) }.background(settingsFill.now, RoundedCornerShape(12.dp)).padding(vertical = 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                        Box(Modifier.size(60.dp).clip(RoundedCornerShape(14.dp)).background(if (light) Color.White else Color.Black)
                            .border(if (on) 2.5.dp else 1.dp, if (on) Palette.recoveryHigh.now else Palette.separator.now, RoundedCornerShape(14.dp)), Alignment.Center) {
                            // The drawing leaves the margin launchers cut off.
                            Image(painterResource(R.drawable.icon_mark), null, Modifier.requiredSize(90.dp), colorFilter = if (light) ColorFilter.tint(Color.Black) else null)
                        }
                        Caps(tr(name), 10.5, if (on) Palette.text else Palette.text2, lines = 1, shrinkTo = 0.7)
                    }
                }
            }
        }
    }
}

/** Sections of Today you can hide. */
enum class TodaySection(val key: String, val title: String, val hidden: Boolean = false) {
    BRIEFING("briefing", "Today's briefing"), RESPONSES("responses", "How your body responded"), BODY("body", "Body: heart rate and HRV"), FUEL("fuel", "Fuel: nutrition and water"), TIMELINE("timeline", "Today's timeline", true);
    val hide get() = "today.hide.$key"
}

@Composable
fun TodayLayout() {
    val c = LocalChoices.current
    SettingsPage("Customise Today") {
        for (s in TodaySection.entries) ToggleRow(s.title, !c.on(s.hide, s.hidden)) { c.turn(s.hide, !it) }
        SettingsNote("Recovery always stays at the top. Hidden sections are still on their own pages.")
    }
}

@Composable
fun NutritionGoals() {
    val p = LocalProfile.current; val edit = LocalSettings.current.edit; val c = LocalChoices.current
    SettingsPage("Nutrition goals") {
        SettingsGroup("Food") {
            StepRow("Daily calories", p.kcalGoal, 1200.0..4500.0, 50.0, { tr("%lld kcal", it.roundedInt()) }) { edit(p.copy(kcalGoal = it)) }
            StepRow("Protein", p.proteinGoal, 40.0..300.0, 5.0, { tr("%lld g", it.roundedInt()) }) { edit(p.copy(proteinGoal = it)) }
            StepRow("Carbs", p.carbsGoal, 50.0..500.0, 10.0, { tr("%lld g", it.roundedInt()) }) { edit(p.copy(carbsGoal = it)) }
            StepRow("Fat", p.fatGoal, 20.0..200.0, 5.0, { tr("%lld g", it.roundedInt()) }) { edit(p.copy(fatGoal = it)) }
        }
        SettingsGroup("Water") { StepRow("Daily water goal", p.waterGoal, 1000.0..5000.0, 250.0, { water(it) }) { edit(p.copy(waterGoal = it)) } }
        SettingsGroup("Caffeine", "Most adults clear half their caffeine in about 5 hours, but it ranges from 3 to 7. Once the band is paired, Wateen can learn yours from sleep data.") {
            StepRow("Caffeine half-life", c.halfLife, 3.0..8.0, 0.5, { hoursText(it) }) { c.halfLife = it }
            StepRow("Sleep-friendly level", c.sleepSafe, 20.0..150.0, 10.0, { tr("%lld mg", it.roundedInt()) }) { c.sleepSafe = it }
        }
    }
}

@Composable
private fun TimeBox(title: String, minutes: Int, change: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    ValueBox(title) { Box(Modifier.tap(tr(title)) { open = true }.background(Palette.raised.now, CircleShape).padding(horizontal = 12.dp, vertical = 7.dp)) { W(minuteText(minutes), 15.0, lines = 1) } }
    if (open) FullSheet { TimeSheet(title, minutes, change) { open = false } }
}

@Composable
fun RamadanPage() {
    val p = LocalProfile.current; val edit = LocalSettings.current.edit
    SettingsPage("Ramadan and Hijri") {
        SettingsGroup("Ramadan", "Automatic turns on with the Hijri month. Set the times from your local mosque; iftar follows Riyadh sunset until you change it.") {
            MenuRow("Ramadan mode", p.ramadan, listOf("automatic" to "Automatic", "on" to "On", "off" to "Off")) { edit(p.copy(ramadan = it)) }
            TimeBox("Suhoor ends", p.suhoorEndMinutes) { edit(p.copy(suhoorEnd = it)) }
            TimeBox("Iftar", p.iftarMinutes(Moment.now())) { edit(p.copy(iftar = it)) }
            if (p.iftar >= 0) OutlinedPill("Use sunset in Riyadh for iftar") { edit(p.copy(iftar = -1)) }
        }
        SettingsGroup("Hijri date", "Based on the Umm al-Qura calendar. Adjust if your country follows a local moon sighting.") {
            StepRow("Adjustment", p.hijriShift.toDouble(), -2.0..2.0, format = { v -> val n = v.toInt(); if (n == 0) tr("None") else (if (n > 0) "+" else "−") + tr(if (abs(n) == 1) "%lld day" else "%lld days", abs(n)) }) { edit(p.copy(hijriShift = it.toInt())) }
        }
    }
}

@Composable
fun AboutPage() {
    val tools = LocalSettings.current
    SettingsPage("About") {
        InfoRow("Version", tools.version)
        InfoRow("Build", tools.build)
        SettingsNote("Wateen is open source. Everything is computed and stored on this iPhone.")
        com.wateen.app.demo.DemoSwitch()
    }
}

/** A switch with a note, further apart than other settings. */
@Composable
private fun NoticeRow(title: String, note: String, on: Boolean, gap: Int = 14, change: (Boolean) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(gap.dp)) {
    ToggleRow(title, on, change = change)
    W(tr(note), 15.0, color = Palette.text2)
}

/** [extra] sits under the switches when the Stress monitor's gear opens this as a sheet. */
@Composable
fun NotificationsPage(close: (() -> Unit)? = null, extra: @Composable () -> Unit = {}) = InnerPage("Notifications", close, side = 20.dp, closes = close != null) {
    val c = LocalChoices.current; val tools = LocalSettings.current; val remind = LocalRemind.current
    fun turn(key: String, on: Boolean) { c.turn(key, on); if (on) tools.notices() }
    Column(Modifier.padding(top = 26.dp), Arrangement.spacedBy(34.dp)) {
        NoticeRow("Daily stress summary", "A notification at 9 PM with today's time in high stress.", c.on(Notice.STRESS_EVENING)) { turn(Notice.STRESS_EVENING, it) }
        NoticeRow("Recovery ready", "One quiet notification when last night has synced and your recovery is scored.", c.on(Notice.RECOVERY_READY)) { turn(Notice.RECOVERY_READY, it) }
        NoticeRow("Time to wind down", "A reminder 30 minutes before the bedtime in your Sleep planner.", c.windDown) { remind(it) }
        NoticeRow("Device off-body", "A silent notification when the band is connected but off your body for over 10 minutes.", c.on(Notice.OFF_WRIST, true)) { turn(Notice.OFF_WRIST, it) }
        for (k in Notice.entries) NoticeRow(k.title, k.note, c.on(k.key, true)) { turn(k.key, it) }
        extra()
    }
}

/** Phone notifications from what the band measured (SmartNotices.swift). On until switched off. */
enum class Notice(word: String, val title: String, val note: String) {
    NAP("nap", "Nap for the win", "When the band finds a nap today and tonight's sleep need drops."),
    STRAIN_REACHED("strainReached", "Strain target reached", "Once a day, when today's Strain reaches your target."),
    STRAIN_OVER("strainOver", "Past your Strain target", "Once a day, when today's Strain goes past the top of your target."),
    ACTIVITY("activity", "Activity detected", "When the band finds a workout in your heart rate, soon after it ends."),
    HIGH_STRESS("highStress", "High stress", "Once a day, when your stress has just been 2.5 or higher while you were still (8 AM to 10 PM)."),
    LOW_BATTERY("lowBattery", "Band battery low", "When the band drops to 20% and isn't charging. Again only after it's charged.");
    val key = "notify.smart.$word"
    companion object { const val STRESS_EVENING = "stress.eveningSummary"; const val RECOVERY_READY = "notify.recoveryReady"; const val OFF_WRIST = "offWrist.reminder" }
}

@Composable
fun HidePage() = InnerPage("Hide metrics", side = 20.dp) {
    val c = LocalChoices.current
    Column(Modifier.padding(top = 26.dp), Arrangement.spacedBy(34.dp)) {
        NoticeRow("Hide recovery & sleep", "This setting hides your Recovery, Sleep score and the sleep metrics on My Dashboard from Home, so a low number doesn't set your expectations on a day you need to perform. You can still open them from the Health tab.", c.hideRecovery, 16) { c.turn("hide.recoverySleep", it) }
        NoticeRow("Hide weight & body composition", "This setting hides your Weight from Home.", c.hideWeight, 16) { c.turn("hide.weightBody", it) }
        NoticeRow("Hide Wateen Age", "This setting hides your Wateen Age and pace of aging. Its card leaves the Health tab.", c.ageHidden, 16) { c.ageHidden = it }
    }
}

@Composable
fun HormonalPage() {
    val p = LocalProfile.current; val edit = LocalSettings.current.edit; var setup by remember { mutableStateOf(false) }
    SettingsPage("Hormonal insights") {
        MenuRow("Sex", p.sex, sexes) { edit(p.copy(sex = it)) }
        if (p.woman) {
            ToggleRow("Hormonal insights", p.cycle, "Cycle tracking adds a cycle card and calendar to Health, and lets Coach take your cycle into account.") { if (it && !p.cycleSetUp) setup = true else edit(p.copy(cycle = it)) }
            if (p.cycle) {
                InfoRow("Mode", tr("Menstruating"))
                GoalsRow(p) { edit(p.copy(cycleGoals = it)) }
                MenuRow("Contraception type", p.contraception, Contraception.entries.map { it.key to it.title }) { edit(p.copy(contraception = it)) }
                StepRow("Period length", p.periodLength.toDouble(), 2.0..10.0, format = { tr(if (it == 1.0) "%lld day" else "%lld days", it.toInt()) }) { edit(p.copy(periodLength = it.toInt())) }
                StepRow("Typical cycle length", p.cycleLength.toDouble(), 21.0..45.0, format = { tr("%lld days", it.toInt()) }) { edit(p.copy(cycleLength = it.toInt())) }
                OutlinedPill(tr("Run setup again")) { setup = true }
            }
        } else SettingsNote("Cycle tracking is for women. Set Sex to Female to turn it on.")
        Column(Modifier.padding(top = 10.dp), Arrangement.spacedBy(8.dp)) { W(tr("Privacy"), 19.0, FontWeight.SemiBold); SettingsNote("Your cycle data stays on this iPhone. Turning this off hides it; Data export and Backup include it.") }
    }
    if (setup) HormonalSetup(Moment.now()) { setup = false }
}

/** Several goals at once. */
@Composable
private fun GoalsRow(p: Profile, save: (String) -> Unit) {
    val picked = CycleGoal.of(p.cycleGoals); var open by remember { mutableStateOf(false) }
    ValueBox("Goal", Modifier.tap(tr("Goal")) { open = true }) { Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        W(if (picked.isEmpty()) tr("None") else CycleGoal.entries.filter(picked::contains).map { tr(it.title) }.joinToString(tr(", ")), 15.0, FontWeight.Medium, lines = 2, align = androidx.compose.ui.text.style.TextAlign.End, modifier = Modifier.widthIn(max = 200.dp)); Glyph(Icon.UP_DOWN, 13.dp, Palette.text2, 2.dp) } }
    if (open) FullSheet { Sheet({ open = false }) { Column(Modifier.fillMaxWidth().padding(bottom = 12.dp)) {
        Caps(tr("Goal"), 12.0, Palette.text2, Modifier.padding(bottom = 6.dp))
        for (g in CycleGoal.entries) Row(Modifier.fillMaxWidth().tap { save(CycleGoal.save(if (g in picked) picked - g else picked + g)) }.heightIn(min = 50.dp), verticalAlignment = Alignment.CenterVertically) {
            W(tr(g.title), 17.0, if (g in picked) FontWeight.SemiBold else FontWeight.Normal, modifier = Modifier.weight(1f)); if (g in picked) Glyph(Icon.CHECK, 16.dp, Palette.recoveryHigh, 2.4.dp)
        }
    } } }
}
