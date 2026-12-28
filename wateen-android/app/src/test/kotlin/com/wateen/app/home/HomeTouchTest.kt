package com.wateen.app.home

import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.wateen.app.MainActivity
import com.wateen.app.design.WateenTheme
import com.wateen.app.design.Words
import com.wateen.app.design.dayTitle
import com.wateen.shared.health.InsightCard
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w402dp-h874dp-480dpi")
class HomeTouchTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val empty = HomeState("و", null, 0, null, false, null, null, null, null, null, null, emptyList())

    @Test fun pullingFarRefreshesOnceAndShowsTheBannerForAMoment() {
        var times = 0
        rule.mainClock.autoAdvance = false
        rule.setContent { WateenTheme(Words(false, emptyMap()), false) { HomeScreen(empty, actions = HomeActions(refresh = { times++; "3:00 PM" })) } }
        rule.mainClock.advanceTimeBy(500)
        rule.onRoot().performTouchInput { swipe(center.copy(y = height * .3f), center.copy(y = height * .38f), 300) }
        rule.mainClock.advanceTimeBy(2000); assertEquals("a short pull does nothing", 0, times)
        rule.onRoot().performTouchInput { swipe(center.copy(y = height * .3f), center.copy(y = height * .85f), 400) }
        rule.mainClock.advanceTimeBy(2400); assertEquals(1, times)
        rule.onNodeWithText("3:00 PM").assertExists()
        rule.mainClock.advanceTimeBy(4000); rule.onNodeWithText("3:00 PM").assertDoesNotExist()
    }

    @Test fun aSwipeOrTheCheckTakesTheTopCardAway() {
        var cards by mutableStateOf(listOf("one", "two", "three").map { InsightCard(it, it, "body $it", "") })
        rule.setContent { WateenTheme(Words(false, emptyMap()), false) { HomeScreen(empty.copy(insights = cards), actions = HomeActions(dismiss = { id -> cards = cards.filter { it.id != id } })) } }
        rule.onNodeWithText("one").performTouchInput { swipe(center, center.copy(x = center.x + 60), 400) }; rule.waitForIdle()
        assertEquals("a small nudge springs back", 3, cards.size)
        rule.onNodeWithText("body one").performTouchInput { swipe(center, center.copy(x = center.x - 700), 200) }; rule.waitForIdle()
        assertEquals(listOf("two", "three"), cards.map { it.id })
        rule.onNodeWithText("2").performClick(); rule.waitForIdle()
        assertEquals(listOf("three"), cards.map { it.id })
    }
}

/** The whole app, started as on a phone with nothing saved. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w402dp-h874dp-480dpi")
class WholeAppTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    /** Through setup by hand, without a band. */
    private fun setUp() {
        rule.onNodeWithText("GET STARTED").performClick()
        rule.onNodeWithText("CONTINUE").assertIsNotEnabled()
        rule.onNodeWithText("Your first name", useUnmergedTree = true).assertExists()
        rule.onNode(hasSetTextAction()).performTextInput("Sara")
        rule.onNodeWithText("FEMALE").performClick()
        for (title in listOf("Your features", "Body basics", "Daily goals", "Your AI", "Unbox your band")) { rule.onNodeWithText("CONTINUE").performClick(); rule.waitForIdle(); rule.onNodeWithText(title).assertExists() }
        rule.onNodeWithText("PAIR LATER").performClick(); rule.waitForIdle()
        rule.onNodeWithText("Coming from Whoop?").assertExists(); rule.onNodeWithText("CONTINUE").performClick(); rule.waitForIdle()
        rule.onNodeWithText("You're set").assertExists()
        rule.onNodeWithText("OPEN WATEEN").performClick(); rule.waitForIdle()
        // Home's introduction, once.
        rule.mainClock.advanceTimeBy(1500); rule.waitForIdle()
        rule.onNodeWithText("Your day at a glance").assertExists()
        rule.onNodeWithText("SKIP").performClick(); rule.mainClock.advanceTimeBy(500); rule.waitForIdle()
        rule.onNodeWithText("Your day at a glance").assertDoesNotExist()
    }

    @Test fun coachOpensFromTheDock() {
        setUp()
        fun back() { rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }; rule.waitForIdle() }
        rule.onAllNodes(androidx.compose.ui.test.hasContentDescription("Coach")).onFirst().performClick(); rule.waitForIdle()
        rule.onNodeWithText("CONNECT AI").assertExists()
        rule.onNodeWithText("Memory").performClick(); rule.waitForIdle()
        rule.onNodeWithText("TEXT").performClick(); rule.waitForIdle()
        rule.onNode(hasSetTextAction()).performTextInput("Run a half marathon"); rule.waitForIdle()
        rule.onNodeWithText("ADD").assertExists()
        back(); rule.onNodeWithText("CONNECT AI").performClick(); rule.waitForIdle()
        rule.onNodeWithText("TEST AND CONNECT").performScrollTo().performClick(); rule.waitForIdle()
        rule.onNodeWithText("Paste your API key first.").assertExists()
        back(); back(); rule.onNodeWithText("CONNECT AI").assertDoesNotExist()
    }

    @Test fun setupThenHomeWithTheirLetter() { setUp(); rule.onNodeWithText("S", useUnmergedTree = true).assertExists(); rule.onNodeWithText("TODAY").assertExists() }

    @Test fun settingsKeepWhatIsChanged() {
        setUp()
        fun tap(text: String) { rule.onNodeWithText(text).performScrollTo().performClick(); rule.waitForIdle() }
        fun back() { rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }; rule.waitForIdle() }
        rule.onNodeWithText("S", useUnmergedTree = true).performClick(); rule.waitForIdle()
        rule.onNode(hasClickLabel("Settings")).performClick(); rule.waitForIdle()
        tap("MY ACCOUNT"); rule.onNode(hasSetTextAction()).performTextReplacement("Noor"); rule.waitForIdle(); back()
        tap("DEVICE SETTINGS"); rule.onNodeWithText("DEVICE SETTINGS").assertExists(); back()
        tap("APP SETTINGS"); tap("LANGUAGE PREFERENCES"); back()
        tap("HIDE METRICS"); rule.onNodeWithText("HIDE RECOVERY & SLEEP").assertExists(); back()
        back(); back(); back()
        rule.onNodeWithText("N", useUnmergedTree = true).assertExists()
    }

    @Test fun goingBackInSetup() {
        rule.onNodeWithText("GET STARTED").performClick(); rule.waitForIdle()
        rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }; rule.waitForIdle()
        rule.onNodeWithText("GET STARTED").assertExists()
    }

    @Test fun languageAndDigitsChangeAtOnce() {
        rule.onNodeWithText("العربية").performClick(); rule.waitForIdle()
        rule.onNodeWithText("ابدأ").assertExists()
        rule.onNodeWithText("١٢٣").performClick(); rule.waitForIdle()
        rule.onNodeWithText("ابدأ").performClick(); rule.waitForIdle()
        rule.onNodeWithText("١", useUnmergedTree = true).assertExists()
        rule.activityRule.scenario.recreate(); rule.waitForIdle()
        rule.onNodeWithText("١", useUnmergedTree = true).assertExists()
    }

    @Test fun backADayAndToTodayAgain() {
        setUp()
        val cal = Cal()
        val yesterday = dayTitle(cal.startOfDay(Moment.now(), -1), false).uppercase()
        rule.onNodeWithText("GET STARTED", ignoreCase = true).assertExists()
        rule.onNode(hasClickLabel("Previous day")).performClick()
        rule.waitUntil(5000) { rule.onAllNodesWithText("The band didn't record this day, so there's nothing to show.").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText(yesterday).assertExists().performClick()
        rule.onNodeWithText("Go to a day").assertExists()
        rule.onAllNodesWithText("Today").filterToOne(hasClickAction() and !isSelected()).performClick(); rule.waitForIdle()
        rule.onNodeWithText("Go to a day").assertDoesNotExist(); rule.onNodeWithText("TODAY").assertExists()
        rule.onNode(hasClickLabel("Previous day")).performClick(); rule.waitForIdle()
        rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }; rule.waitForIdle()
        rule.onNodeWithText("TODAY").assertExists()
        rule.onNode(hasClickLabel("Hide Get Started")).performClick(); rule.waitForIdle()
        rule.onNodeWithText("Get Started").assertDoesNotExist()
    }
    private fun hasClickLabel(label: String) = SemanticsMatcher("click label $label") { it.config.getOrNull(androidx.compose.ui.semantics.SemanticsActions.OnClick)?.label == label }
}
