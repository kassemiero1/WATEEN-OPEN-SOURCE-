package com.wateen.app.setup

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wateen.app.band.BandState
import com.wateen.app.design.*
import com.wateen.app.settings.Profile
import com.wateen.shared.intake.ActivityLevel
import com.wateen.shared.intake.WeightGoal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import java.util.Locale

/**
 * First-run setup (OnboardingView.swift).
 */
enum class SetupStep { WELCOME, SEX, FEATURES, HEALTH, BODY, GOALS, AI, BAND, WHOOP, DONE }

class SetupActions(
    /** Every edit; [SetupActions.keep] saves. */
    val change: (Profile) -> Unit = {}, val keep: () -> Unit = {}, val finish: () -> Unit = {},
    val arabic: (Boolean) -> Unit = {}, val arabicDigits: (Boolean) -> Unit = {},
    val search: () -> Unit = {}, val stopSearch: () -> Unit = {}, val pair: (String) -> Unit = {},
)

@Composable
fun Setup(profile: Profile, band: BandState, act: SetupActions, start: SetupStep = SetupStep.WELCOME, startPage: Int = 0) = Page {
    var step by rememberSaveable { mutableStateOf(start) }
    var forward by remember { mutableStateOf(true) }
    var page by rememberSaveable { mutableStateOf(startPage) }
    // Once: coming back to the goals must not wipe the person's edits.
    var targetSet by rememberSaveable { mutableStateOf(false) }
    var help by remember { mutableStateOf<Help?>(null) }
    val touch = LocalHapticFeedback.current
    val focus = LocalFocusManager.current
    // Left out on a phone that can't have Health Connect.
    val link = com.wateen.app.health.LocalHealth.current; val healthy = link == null || link.state != com.wateen.app.health.HealthLink.State.UNAVAILABLE
    LaunchedEffect(link) { link?.look() }
    fun go(by: Int) {
        var next = SetupStep.entries.getOrNull(step.ordinal + by) ?: return
        if (next == SetupStep.HEALTH && !healthy) next = SetupStep.entries[next.ordinal + by]
        focus.clearFocus()
        act.keep()
        forward = by > 0
        if (next == SetupStep.BAND) page = 0
        if (next == SetupStep.GOALS && by > 0) {
            val p = if (targetSet) profile else profile.withTarget(Moment.now())
            targetSet = true
            act.change(if (p.waterGoal == 2500.0) p.copy(waterGoal = (p.weightKg * 35 / 250).rounded() * 250) else p)
        }
        touch.performHapticFeedback(HapticFeedbackType.SegmentTick)
        step = next
    }
    BackHandler(step != SetupStep.WELCOME) { if (step == SetupStep.BAND && page > 0) { forward = false; page -= 1 } else go(-1) }
    val plain by androidx.compose.animation.core.animateFloatAsState(if (step == SetupStep.BAND) 1f else 0f, tween(if (LocalStill.current) 0 else 250), label = "plain")
    if (plain > 0) Box(Modifier.fillMaxSize().background(stage.now.copy(alpha = plain)))
    Column(Modifier.fillMaxSize().belowStatusBar().aboveNavigation().then(if (LocalStatusBar.current == null) Modifier.windowInsetsPadding(WindowInsets.ime) else Modifier)) {
        if (step != SetupStep.WELCOME && step != SetupStep.DONE) SetupTop(step.ordinal, SetupStep.DONE.ordinal - 1) {
            if (step == SetupStep.BAND && page > 0) { forward = false; page -= 1 } else go(-1)
        }
        val still = LocalStill.current
        val away = if (isArabic) -1 else 1
        AnimatedContent(step to if (step == SetupStep.BAND) page else 0, Modifier.weight(1f).fillMaxWidth(), transitionSpec = {
            val way = if (forward) away else -away
            if (still) fadeIn(tween(200)) togetherWith fadeOut(tween(200))
            else (slideInHorizontally(pageSpring()) { it * way } + fadeIn(pageSpring())) togetherWith (slideOutHorizontally(pageSpring()) { -it * way } + fadeOut(pageSpring()))
        }, label = "setup") { (at, clip) ->
            when (at) {
                SetupStep.WELCOME -> Welcome(act)
                SetupStep.SEX -> About(profile, act.change)
                SetupStep.FEATURES -> Features(profile, act.change)
                SetupStep.HEALTH -> com.wateen.app.health.HealthStep(profile, act.change)
                SetupStep.BODY -> Body(profile, act.change)
                SetupStep.GOALS -> Goals(profile, act.change)
                SetupStep.AI -> YourAI()
                SetupStep.BAND -> BandPage(clip, band, at == step && clip == page, act, { help = it }, { act.pair(it); go(1) })
                SetupStep.WHOOP -> FromWhoop()
                SetupStep.DONE -> Done()
            }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 10.dp), Arrangement.spacedBy(12.dp)) {
            if (step == SetupStep.BAND) BandButtons(page, band, { forward = true; page += 1; touch.performHapticFeedback(HapticFeedbackType.SegmentTick) }) { go(1) }
            else SetupButton(when (step) { SetupStep.WELCOME -> "Get started"; SetupStep.DONE -> "Open Wateen"; SetupStep.HEALTH -> if (link?.state == com.wateen.app.health.HealthLink.State.CONNECTED) "Continue" else "Skip for now"; else -> "Continue" }, Modifier.weight(1f), enabled = step != SetupStep.SEX || profile.sex != "unset") {
                if (step == SetupStep.DONE) act.finish() else go(1)
            }
        }
    }
    help?.let { HelpSheet(it) { help = null } }
}

@Composable
private fun YourAI() = SetupPage("Your AI", "Optional. Connect your own Claude, ChatGPT or Gemini to switch on Coach and meal logging by photo or text. You can do this later in Settings.") {
    val ai = com.wateen.app.ai.LocalAI.current; var provider by remember { mutableStateOf(ai.provider) }
    Box(Modifier.border(1.5.dp, com.wateen.app.home.aiBrush, RoundedCornerShape(12.dp))) { SetupCard { com.wateen.app.ai.AIConnect(setup = true) { provider = it } } }
    SetupNote(com.wateen.app.ai.aiPrivacy(provider))
}

/** Your WHOOP history, so Recovery has a baseline from day one. */
@Composable
private fun FromWhoop() = SetupPage("Coming from Whoop?", "Optional. Import your Whoop history so recovery has a baseline from day one. You can do this later in Settings.") {
    val r = com.wateen.app.lab.LocalLab.current.imported; val doing = com.wateen.app.lab.rememberWhoopImport()
    SetupCard {
        if (r == null) com.wateen.app.lab.ImportSteps() else Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row { Caps(tr("Whoop data imported"), 12.0, modifier = Modifier.weight(1f)); Glyph(Icon.CHECK, 14.dp, Palette.recoveryHigh, 2.4.dp) }
            Row { for ((n, title) in listOf(r.days.size to "Days", r.nights.size to "Nights", r.workouts.size to "Workouts")) Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.dp)) { W("$n", 34.0, FontWeight.Bold, face = Face.NUMBER, lines = 1); W(tr(title), 13.0, color = Palette.text2) } }
            W(tr(com.wateen.app.lab.baselineNote(r)), 13.0, color = Palette.text2)
        }
    }
    SetupButton(com.wateen.app.lab.importWord(doing.busy, r != null), Modifier.fillMaxWidth(), filled = false, enabled = !doing.busy, height = 46.dp, onClick = doing.choose)
    doing.error?.let { com.wateen.app.lab.ImportError(it) }
}

// Welcome

@Composable
private fun Welcome(act: SetupActions) = Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
    val w = LocalWords.current
    Spacer(Modifier.weight(1f))
    SetupLockup()
    SetupRings(0.85, 0.67, 0.5, Modifier.padding(top = 58.dp).padding(horizontal = 16.dp))
    Spacer(Modifier.weight(2f))
    val language = tr("Language")
    Box(Modifier.semantics { contentDescription = language }) { Pill(listOf(Triple("English", null, !w.arabic), Triple("العربية", null, w.arabic)), 96.dp) { act.arabic(it == 1) } }
    if (w.arabic) Column(Modifier.padding(top = 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
        W(tr("Numbers"), 13.0, FontWeight.SemiBold, Palette.text2)
        Pill(listOf(Triple("123", tr("Western digits"), !w.arabicDigits), Triple("١٢٣", tr("Arabic digits"), w.arabicDigits)), 72.dp) { act.arabicDigits(it == 1) }
    }
    W(tr("Everything Wateen measures and works out stays on this iPhone."), 12.5, color = Palette.text3, modifier = Modifier.padding(horizontal = 42.dp, vertical = 16.dp), align = TextAlign.Center, lineSpacing = 2.0)
}

// About you

@Composable
private fun About(p: Profile, change: (Profile) -> Unit) = SetupPage("About you", "This sets your baselines and which features Wateen turns on. You can change it later.") {
    val label = tr("Name")
    val focus = LocalFocusManager.current
    val scale = LocalDensity.current.fontScale
    val style = TextStyle(Palette.text.now, (21 / scale).sp, FontWeight.SemiBold, fontFamily = if (isArabic) FontFamily.Default else LocalFonts.current.text)
    SetupCard {
        Caps(label, 12.0, modifier = Modifier.clearAndSetSemantics {})
        // What is typed shows at once; the profile follows.
        var typed by remember { mutableStateOf(p.name) }
        BasicTextField(typed, { typed = it; change(p.copy(name = it.trim())) }, Modifier.padding(top = 10.dp).fillMaxWidth().heightIn(min = 28.dp).semantics { contentDescription = label }, singleLine = true, textStyle = style,
            cursorBrush = SolidColor(Palette.activity.now), keyboardOptions = KeyboardOptions(KeyboardCapitalization.Words, imeAction = ImeAction.Done), keyboardActions = KeyboardActions { focus.clearFocus() },
            decorationBox = { field -> Box(contentAlignment = Alignment.CenterStart) { if (typed.isEmpty()) W(tr("Your first name"), 21.0, FontWeight.SemiBold, placeholder, lines = 1); field() } })
    }
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Choice("Male", Icon.MAN, p.sex == "man", Modifier.weight(1f)) { change(p.copy(sex = "man", cycle = false)) }
        Choice("Female", Icon.WOMAN, p.sex == "woman", Modifier.weight(1f)) { change(p.copy(sex = "woman", cycle = true)) }
    }
}
private val placeholder = Tone(0x3C3C43, 0xEBEBF5, 0.3f, 0.3f)

@Composable
private fun Choice(title: String, icon: Icon, on: Boolean, modifier: Modifier, pick: () -> Unit) {
    val shape = RoundedCornerShape(12.dp)
    val tick by animateFloatAsState(if (on) 1f else 0f, if (LocalStill.current) tween(0) else spring(0.7f, 322f), label = "tick")
    Box(modifier.height(164.dp).card().then(if (on) Modifier.border(2.dp, Palette.ink.now, shape) else Modifier).selectable(on, null, null, role = Role.RadioButton, onClick = pick), Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Glyph(icon, 58.dp, Palette.text, 3.dp)
            Caps(tr(title), 12.0)
        }
        if (tick > 0) Box(Modifier.align(Alignment.TopEnd).padding(12.dp).graphicsLayer { scaleX = tick; scaleY = tick; alpha = tick.coerceIn(0f, 1f) }.size(20.dp).background(Palette.ink.now, CircleShape), Alignment.Center) {
            Glyph(Icon.CHECK, 11.dp, Palette.onInk, 2.dp)
        }
    }
}

// Your features

@Composable
private fun Features(p: Profile, change: (Profile) -> Unit) = SetupPage("Your features",
    if (p.woman) "Picked for you. Cycle tracking uses your skin temperature and resting heart rate once the band is on." else "Picked for you. Turn on or off anything you like.") {
    SetupCard(top = 4.dp) {
        Feature("Recovery, sleep and strain", "From your band", Icon.HEART_LINE, Palette.recoveryHigh, true, null)
        if (p.woman) { Rule(); Feature("Cycle tracking", "Phases, and how they shift your recovery", Icon.CYCLE, Palette.sleep, p.cycle) { change(p.copy(cycle = it)) } }
        Rule(); Feature("Caffeine", "How much is still active, and when it's sleep-safe", Icon.CUP, Palette.nutrition, p.caffeine) { change(p.copy(caffeine = it)) }
        Rule(); Feature("Hijri date", "Shown next to today's date", Icon.MOON_STARS, Palette.ai, p.hijri) { change(p.copy(hijri = it)) }
        Rule(); Feature("Ramadan mode", "Fasting timer and hydration plan during Ramadan", Icon.SUNSET, Palette.heartRate, p.ramadan != "off") { change(p.copy(ramadan = if (it) "automatic" else "off")) }
    }
}

@Composable
private fun Feature(title: String, detail: String, icon: Icon, color: Tone, on: Boolean, change: ((Boolean) -> Unit)?) =
    Row(Modifier.fillMaxWidth().toggleable(on, null, null, enabled = change != null, role = Role.Switch) { change?.invoke(it) }.padding(vertical = 13.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        SetupRow(icon, title, tr(detail), Modifier.weight(1f), color)
        Box(Modifier.alpha(if (change == null) 0.5f else 1f)) { Switch(on, Palette.activity, null) }
    }

// Body basics

@Composable
private fun Body(p: Profile, change: (Profile) -> Unit) = SetupPage("Body basics", "Used for heart-rate zones, calories and strain. Rough numbers are fine.") {
    SetupRuler("Born in", null, 1930..2015, p.birthYear) { change(p.copy(birthYear = it)) }
    SetupRuler("Height", "cm", 120..230, p.heightCm.roundedInt()) { change(p.copy(heightCm = it.toDouble())) }
    SetupRuler("Weight", "kg", 35..220, p.weightKg.roundedInt()) { change(p.copy(weightKg = it.toDouble())) }
}

// Daily goals

internal val levels = mapOf(ActivityLevel.SEDENTARY to "Mostly sitting", ActivityLevel.LIGHT to "Light (1-3 workouts a week)", ActivityLevel.MODERATE to "Moderate (3-5 a week)",
    ActivityLevel.ACTIVE to "Active (6-7 a week)", ActivityLevel.VERY_ACTIVE to "Very active (hard daily training)")
internal val goals = mapOf(WeightGoal.LOSE to "Lose weight", WeightGoal.CUT to "Cut", WeightGoal.RECOMP to "Recomp", WeightGoal.MAINTAIN to "Maintain", WeightGoal.MUSCLE to "Gain muscle", WeightGoal.GAIN to "Bulk")
internal val why = mapOf(
    WeightGoal.LOSE to "About 20% under maintenance.", WeightGoal.CUT to "About 20% under maintenance, high protein to keep muscle.", WeightGoal.RECOMP to "Slightly under maintenance, high protein. Lose fat and build muscle slowly.",
    WeightGoal.MAINTAIN to "Eat what you burn.", WeightGoal.MUSCLE to "A small surplus (lean bulk) for muscle with little fat.", WeightGoal.GAIN to "A bigger surplus to gain size and strength faster.")

@Composable
private fun Goals(p: Profile, change: (Profile) -> Unit) = SetupPage("Daily goals", "Worked out from your body and activity. Adjust anything.") {
    val now = remember { Moment.now() }
    val target = p.target(now)
    SetupCard {
        Caps(tr("Activity"), 12.0)
        // "Light (1-3 workouts a week)" is "Light" on its button; the rest shows under the row.
        SetupChoices(ActivityLevel.entries, p.level, 5, { if (it == ActivityLevel.SEDENTARY) tr("Sitting") else tr(levels.getValue(it)).substringBefore("(").trim() }, Modifier.padding(top = 11.dp)) { change(p.copy(activity = it.key).withTarget(now)) }
        W(tr(levels.getValue(p.level)), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 8.dp))
        Caps(tr("Goal"), 12.0, modifier = Modifier.padding(top = 16.dp))
        SetupChoices(WeightGoal.entries, p.goal, 3, { tr(goals.getValue(it)) }, Modifier.padding(top = 11.dp)) { change(p.copy(weightGoal = it.key).withTarget(now)) }
        W(tr(why.getValue(p.goal)), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 8.dp))
    }
    SetupGoal(Icon.FLAME_LINE, "Calories", tr("%lld kcal", p.kcalGoal.roundedInt()), p.kcalGoal, 1200.0..4500.0, 50.0) { change(p.copy(kcalGoal = it)) }
    SetupGoal(Icon.FORK, "Protein", tr("%lld g", p.proteinGoal.roundedInt()), p.proteinGoal, 40.0..300.0, 5.0) { change(p.copy(proteinGoal = it)) }
    SetupGoal(Icon.DROP, "Water", tr("%@ L", litres(p.waterGoal)), p.waterGoal, 1000.0..5000.0, 250.0) { change(p.copy(waterGoal = it)) }
    // The iPhone groups these two: 1,693.
    fun whole(v: Double) = "%,d".format(Locale.ROOT, v.toInt())
    val words = LocalWords.current
    SetupNote(words.tr("Resting energy %lld kcal (Mifflin-St Jeor), maintenance %lld kcal.", whole(target.restingKcal), whole(target.maintenanceKcal)))
}

// You're set

@Composable
private fun Done() = Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
    val touch = LocalHapticFeedback.current
    LaunchedEffect(Unit) { touch.performHapticFeedback(HapticFeedbackType.Confirm) }
    Box(Modifier.padding(top = 36.dp)) { SetupWordmark() }
    SetupRings(null, null, null, Modifier.padding(top = 24.dp).padding(horizontal = 16.dp))
    W(tr("You're set"), 32.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 84.dp).semantics { heading() })
    W(tr("Wear the band tonight. Your first recovery score comes tomorrow morning."), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 7.dp).padding(horizontal = 46.dp), align = TextAlign.Center, lineSpacing = 3.0)
}
