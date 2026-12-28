package com.wateen.app.home

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.wateen.app.design.Icon
import com.wateen.app.design.Palette
import com.wateen.app.design.WateenTheme
import com.wateen.app.design.Words
import com.wateen.app.pages.LocalGo
import com.wateen.shared.health.StrainPlanner
import com.wateen.shared.time.Moment
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The new design's Home (Settings, App settings, New design). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w402dp-h2300dp-480dpi")
class NewHomeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val words = Words(false, emptyMap())
    private val s = HomeState("S", null, 0, null, false, 80, 70, 3.0, StrainPlanner.target(70), null, null,
        listOf(ActivityRow(Icon.WALK, "4.1", "Walk", "8:20 AM", "8:52 AM", Palette.activity, null, "activity/1", 32.0)), Tonight("11:00", "07:00", "Exact time", "7:00 AM"),
        week(Moment(1_798_000_000.0), false), DashMetric.START.map { DashItem(it, "50", "48") }, 0, newDesign = true)

    @Test fun theSentenceFollowsRecoveryAndTheStrainTarget() {
        val t = 10.0..12.0
        fun of(recovery: Int?, strain: Double?, target: ClosedFloatingPointRange<Double>? = t, left: Int = 0) = sentence(s.copy(recovery = recovery, strain = strain, target = target, nightsLeft = left), words)
        assertEquals("You're recovered." to "Aim for a Strain of 10.0 to 12.0 today.", of(67, null))
        assertEquals("You're partly recovered." to "You reached today's Strain target, 10.0 to 12.0.", of(66, 10.0))
        assertEquals("Your body needs rest." to "You passed today's Strain target, 10.0 to 12.0.", of(33, 12.1))
        assertEquals("Your body needs rest." to "Take it easy today.", of(33, 1.0, null))
        assertEquals("No night yet", of(null, 1.0).first)
        assertEquals("Getting to know you", of(null, null, null, 3).first)
    }

    @Test fun tilesGoInPairsAndChartsStandAlone() {
        val m = DashMetric.entries.filter { !it.chart }
        val rows = tileRows(listOf(m[0], DashMetric.STRESS_CHART, m[1], m[2], m[3]).map { DashItem(it) }).map { r -> r.map { it.metric } }
        assertEquals(listOf(listOf(m[0]), listOf(DashMetric.STRESS_CHART), listOf(m[1], m[2]), listOf(m[3])), rows)
    }

    @Test fun everyPartOpensItsPage() {
        val went = mutableListOf<String>()
        rule.setContent { WateenTheme(words, true, still = true) { CompositionLocalProvider(LocalGo provides { went += it }) { HomeScreen(s) } } }
        rule.onNodeWithText("8:20 AM · 32m").assertExists(); rule.onNodeWithText("ALARM ON").assertExists()
        for (name in listOf("RECOVERY", "DAILY OUTLOOK", "Walk", "EDIT ALARM", "How was yesterday?", "HRV")) { rule.onNodeWithText(name).performClick(); rule.waitForIdle() }
        assertEquals(listOf("recovery", "outlook", "activity/1", "alarm", "journal/morning", "trend/HRV"), went)
    }

    @Test fun atNightHomeLooksBackAndBedIsNow() {
        val cal = com.wateen.shared.time.Cal(); val day = cal.startOfDay(Moment(1_798_000_000.0))
        assertEquals(listOf(true, true, false, false, true), listOf(0.0, 4.9, 5.0, 19.9, 20.0).map { NightHome.isNight(day + it * 3600, cal) })
        rule.setContent { WateenTheme(words, true, still = true) { HomeScreen(s.copy(night = true, tonight = Tonight("2:15", "11:20", null, "11:20 AM", bedNow = true))) } }
        rule.onNodeWithText("DAY IN REVIEW").assertExists(); rule.onNodeWithText("Now").assertExists()
        rule.onNodeWithText("DAILY OUTLOOK").assertDoesNotExist(); rule.onNodeWithText("2:15").assertDoesNotExist()
    }

    @Test fun anAnsweredJournalLeadsToItsInsights() {
        val went = mutableListOf<String>()
        rule.setContent { WateenTheme(words, true, still = true) { CompositionLocalProvider(LocalGo provides { went += it }) { HomeScreen(s.copy(yesterdayLogged = true)) } } }
        rule.onNodeWithText("INSIGHTS").performClick(); rule.onNodeWithText("Yesterday is logged").performClick(); rule.waitForIdle()
        assertEquals(listOf("impacts", "journal"), went)
    }

    @Test fun hidingRecoveryHidesTheSentence() {
        rule.setContent { WateenTheme(words, true, still = true) { HomeScreen(s.copy(hidden = true)) } }
        rule.onNodeWithText("You're recovered.").assertDoesNotExist(); rule.onNodeWithText("DAILY OUTLOOK").assertExists()
    }
}
