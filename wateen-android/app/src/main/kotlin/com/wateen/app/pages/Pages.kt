package com.wateen.app.pages

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.wateen.app.design.isArabic
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.shared.health.*
import com.wateen.shared.ai.CoachPage
import com.wateen.shared.time.Moment

/** The pages open over Home, the newest last. Each is a word and, after a slash, what it is about: "trend/HRV". */
class Stack(start: List<String> = emptyList()) {
    var pages by mutableStateOf(start); private set
    /** "" goes back; "=" closes this page on the way to another. */
    fun go(to: String) { if (to == "" || to == "=") pages = pages.dropLast(1) else if (known(to) && pages.lastOrNull() != to) pages = pages + to }
    fun close() { pages = emptyList() }
    companion object {
        private val words = setOf("coach", "chat", "memory", "memoryItem", "snapshot", "chats", "ai", "sleep", "recovery", "strain", "activity", "workout", "live", "zones", "trend", "heartZones", "guide", "articles", "sleepGoal",
            "close", "closeRule", "methods", "learn", "labData", "stress", "stressTrend", "breath", "vitals", "calibration", "trends", "age", "alarm", "alarmSettings", "profile", "levels", "streak", "achievements", "achievement", "device", "settings", "journal", "strength", "labs", "biomarkers", "marker", "untested", "cycle") + com.wateen.app.lab.labPages
        private val settings = setOf("", "app", "journal", "privacy", "tutorials", "export", "account", "language", "look", "today", "nutrition", "ramadan", "about", "notifications", "hide", "alerts", "hormonal", "integrations", "claude", "connector", "health", "backup")
        fun known(page: String) = page.substringBefore('/') in words && (!page.startsWith("settings/") || page.substringAfter('/') in settings)
        val saver = listSaver<Stack, String>({ it.pages }, { Stack(it) })
    }
}
@Composable fun rememberStack() = rememberSaveable(saver = Stack.saver) { Stack() }

private val glide = CubicBezierEasing(0.2f, 0.8f, 0.2f, 1f)
private const val SLIDE = 380

/** [home] with the open pages over it. A new page slides in from the side reading ends on, and out again. */
@Composable
fun Paged(stack: Stack, home: @Composable () -> Unit, page: @Composable (String) -> Unit) {
    val saved = rememberSaveableStateHolder()
    val side = if (isArabic) -1 else 1
    val pages = stack.pages
    val covered by animateFloatAsState(if (pages.isEmpty()) 0f else 1f, tween(SLIDE, easing = glide), label = "home")
    Box(Modifier.fillMaxSize().then(if (pages.isEmpty()) Modifier else Modifier.clearAndSetSemantics {}).graphicsLayer { translationX = -0.3f * covered * size.width * side }.drawWithContent { if (covered < 1f) drawContent() }) {
        CompositionLocalProvider(LocalGo provides stack::go) { home() }
    }
    BackHandler(pages.isNotEmpty()) { stack.go("") }
    AnimatedContent(pages, Modifier.fillMaxSize(), contentKey = { it.size to it.lastOrNull() }, label = "pages", transitionSpec = {
        val on = targetState.size >= initialState.size
        val move = tween<androidx.compose.ui.unit.IntOffset>(SLIDE, easing = glide)
        val still = 0.3f
        val enter = if (on) slideInHorizontally(move) { it * side } else slideInHorizontally(move) { (-it * still * side).toInt() }
        val exit = if (on) slideOutHorizontally(move) { (-it * still * side).toInt() } else slideOutHorizontally(move) { it * side }
        ContentTransform(enter, exit, if (on) 1f else -1f, null)
    }) { shown ->
        val top = shown.lastOrNull() ?: return@AnimatedContent
        val key = "${shown.size} $top"
        saved.SaveableStateProvider(key) { CompositionLocalProvider(LocalGo provides stack::go) { Box(Modifier.fillMaxSize()) { page(top) } } }
    }
    // What a closed page remembered goes with it.
    var open by remember { mutableStateOf(emptySet<String>()) }
    LaunchedEffect(pages) { val now = pages.mapIndexed { i, p -> "${i + 1} $p" }.toSet(); (open - now).forEach(saved::removeState); open = now }
}

/** One of the pages in [Stack], from the band's data. */
@Composable
fun PageOf(route: String, read: Reader, t: Today, now: Moment, person: Person, live: LiveWorkout, beat: Int?, askPlace: ((Boolean) -> Unit) -> Unit, share: ((SleepReading) -> Unit)?, report: () -> Unit = {}, ageAgain: () -> Unit = {}) {
    val word = route.substringBefore('/'); val about = route.substringAfter('/', "")
    val day = about.toDoubleOrNull()?.let(::Moment)
    val mine = LocalActivities.current
    CompositionLocalProvider(LocalTrends provides remember(t) { read.trends(t) }) {
        when (word) { "strain" -> FeatureIntro(IntroSet.SV); "stress" -> FeatureIntro(IntroSet.SM); "age" -> FeatureIntro(IntroSet.WA); "recovery" -> FeatureIntro(IntroSet.RC); "sleep" -> FeatureIntro(IntroSet.SL); "vitals" -> FeatureIntro(IntroSet.VI); "trends" -> FeatureIntro(IntroSet.TR) }
        Coached(word, about, day) { when (word) {
            "sleep" -> { val r by produceState(read.sleep(t, day, null, now), t) { value = read.sleepWhole(t, day, now) }; SleepPage(r, share?.let { s -> { s(r) } }) }
            "recovery" -> { val r by produceState(read.recovery(t, day, null), t) { value = read.recoveryWhole(t, day, now) }; RecoveryPage(r) }
            "strain" -> { val r by produceState(read.strain(t, day, null, now), t) { value = read.strainWhole(t, day, now) }; StrainPage(r) }
            "activity" -> {
                val found by produceState<Pair<DetectedWorkout, HeartZones>?>(null, t) { read.workout(t, day ?: return@produceState)?.let { value = it } }
                found?.let { (w, zones) -> val stats by produceState(ActivityStats(), w) { value = read.stats(t, w, zones) }; ActivityPage(w, zones, stats, now) } ?: InnerPage("") {}
            }
            "workout" -> { val m = mine.manual.all.firstOrNull { it.id == about }; if (m == null) InnerPage("") {} else WorkoutPage(m, null) }
            "live" -> LivePage(live, beat, read::meter, askPlace) { m -> mine.manual.change { it + m } }
            "zones" -> ZoneTrendPage(ZoneKind.entries.firstOrNull { it.name.equals(about.substringBefore('/'), true) } ?: ZoneKind.LOW, about.endsWith("/month"))
            "trend" -> TrendPage(TrendMetric.entries.firstOrNull { it.name == about.substringBefore('/') } ?: TrendMetric.RECOVERY, byMonth = about.endsWith("/month"))
            "heartZones" -> HeartZonesPage(t.baseline.effortRestingHR ?: t.effortRest, person.age, person.highestSeen)
            "guide" -> when (about) { "sleep" -> SleepGuide(); "recovery" -> RecoveryGuide(); "strain" -> StrainGuide(); else -> TogetherGuide(t.recovery?.score, t.strain?.strain, t.days.filter { it.day >= now - 30 * 86400.0 }) }
            "articles" -> Articles()
            "sleepGoal" -> SleepGoalPage()
            "stress" -> StressPage(remember(t) { read.stress(t) })
            "stressTrend" -> StressTrendPage(StressPart.entries.firstOrNull { it.name == about } ?: StressPart.TOTAL, remember(t) { read.stress(t) })
            "breath" -> BreathPage(BreathKind.entries.firstOrNull { it.name == about } ?: BreathKind.CALM, beat)
            "vitals" -> VitalsPage(remember(t) { VitalsReading.of(t, now, com.wateen.shared.time.Cal(), t.oxygen?.let { it.value to it.day }) }, beat, report = report)
            "calibration" -> CalibrationPage(t.nights.calibrating())
            "trends" -> TrendPage(TrendMetric.RECOVERY)
            "alarm" -> com.wateen.app.alarm.PlannerPage(now, t.nights.takeLast(7).map { it.asleepMinutes / 60 }, com.wateen.app.food.LocalFood.current.doses)
            "alarmSettings" -> com.wateen.app.alarm.AlarmPage(now)
            "profile" -> com.wateen.app.profile.ProfilePage(now)
            "levels" -> com.wateen.app.profile.LevelsPage()
            "streak" -> com.wateen.app.profile.StreakPage(now)
            "achievements" -> com.wateen.app.profile.AchievementsPage()
            "achievement" -> com.wateen.app.profile.AchievementPage(com.wateen.app.profile.LocalMedals.current.badges.firstOrNull { it.id == about })
            "journal" -> com.wateen.app.journal.JournalPage(now, morning = about == "morning")
            "strength" -> com.wateen.app.strength.StrengthPage(now, beat)
            "labs" -> com.wateen.app.labs.LabResultsPage()
            "biomarkers" -> com.wateen.app.labs.BiomarkersPage()
            "untested" -> com.wateen.app.labs.UntestedMarker(about)
            "marker" -> com.wateen.app.labs.MarkerPage(about)
            "cycle" -> com.wateen.app.cycle.CyclePage(now)
            "age" -> com.wateen.app.age.AgePage(com.wateen.app.age.LocalAge.current, ageAgain)
            in com.wateen.app.ai.coachPages -> com.wateen.app.ai.CoachPageOf(route, now)
        } }
    }
}

/** Pages with a bar of their own, and those that keep only the Coach key. */
private val barred = mapOf("sleep" to CoachPage.SLEEP, "recovery" to CoachPage.RECOVERY, "strain" to CoachPage.STRAIN, "activity" to CoachPage.STRAIN, "stress" to CoachPage.STRESS, "vitals" to CoachPage.VITALS, "trend" to CoachPage.TRENDS, "trends" to CoachPage.TRENDS)
private val keyed = setOf("workout", "zones", "heartZones", "guide", "sleepGoal", "stressTrend", "calibration", "age", "alarm", "alarmSettings", "profile", "levels", "achievements", "achievement", "labs", "biomarkers", "marker", "cycle", "memory", "memoryItem", "snapshot", "chats")

@Composable
private fun Coached(word: String, about: String, day: Moment?, content: @Composable () -> Unit) {
    val page = barred[word]
    if (page != null) com.wateen.app.ai.WithCoach(page, day.takeIf { word != "activity" }, if (word == "activity") com.wateen.app.design.tr("Ask Coach about this activity") else null, content)
    else if (word in keyed) com.wateen.app.ai.WithCoach(null, content = content) else content()
}
