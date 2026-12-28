package com.wateen.app.lab

import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.wateen.app.Samples
import com.wateen.app.band.BandStore
import com.wateen.app.design.WateenTheme
import com.wateen.app.design.Words
import com.wateen.app.food.FoodLog
import com.wateen.app.food.LocalFood
import com.wateen.app.journal.JournalLog
import com.wateen.app.journal.LocalJournal
import com.wateen.app.pages.Kept
import com.wateen.app.pages.LocalGo
import com.wateen.app.settings.Choices
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.bakeoff.*
import com.wateen.shared.health.Experiment
import com.wateen.shared.time.Moment
import java.io.File
import java.nio.file.Files
import javax.crypto.spec.SecretKeySpec
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** The new design's Lab, and the switch back to the earlier one. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w402dp-h2300dp-480dpi")
class NewLabTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val key = { SecretKeySpec(ByteArray(32), "AES") }
    private fun folder() = Files.createTempDirectory("lab").toFile()
    private val choices by lazy { Choices(RuntimeEnvironment.getApplication().getSharedPreferences("newLab", 0)) }
    private val lab by lazy { Lab(BandStore(folder(), { error(it) }, "1", key), Kept(File(folder(), "x.sealed"), Experiment.serializer(), key, { error(it) })) }
    private val went = mutableListOf<String>()
    private val numbers = LabNumbers(Samples.nights, Samples.baseline, listOf(61.0, 70.0))
    private fun close(m: BakeoffMetric, whoop: Double, off: Double, days: Int = 6) = CloseNumber(m, List(days) { CloseDay(Moment(1_798_000_000.0 + it * 86400), whoop, whoop + off) })
    private val measured = listOf(close(BakeoffMetric.hrv, 50.0, 1.0), close(BakeoffMetric.recovery, 60.0, 20.0), close(BakeoffMetric.restingHR, 55.0, 2.0), close(BakeoffMetric.skinTemp, 34.0, 0.1, 3))

    private fun show(page: @Composable () -> Unit) = rule.setContent { WateenTheme(Words(false, emptyMap()), true, still = true) {
        CompositionLocalProvider(LocalGo provides { went += it }, LocalLab provides lab, LocalChoices provides choices, LocalFood provides FoodLog(folder(), key, { error(it) }), LocalJournal provides JournalLog(folder(), key, { error(it) }, choices)) { page() } } }
    private fun tap(name: String, at: Int = 0) { rule.onAllNodesWithText(name, substring = false)[at].performClick(); rule.waitForIdle() }

    @Test fun everyPartOpensItsPage() {
        show { NewLab(numbers, {}, measured, emptyList()) }
        // Skin temperature has only three days, so it isn't counted either way.
        rule.onNodeWithText("2 of 3 numbers are close").assertExists()
        for (name in listOf("HOW CLOSE TO WHOOP", "SEE ALL", "ALL", "Resting HR", "Learn", "Your data")) tap(name)
        assertEquals(listOf("close", "impacts", "trends", "trend/RESTING_HR", "learn", "labData"), went)
    }

    @Test fun withNoExportTheTargetAsksForOne() {
        show { NewLab(numbers, {}) }
        tap("Compare with your WHOOP"); assertEquals(listOf("whoopImport"), went)
    }

    @Test fun aTappedNumberTakesTheBigCard() {
        show { ClosePage(measured) }
        rule.onNodeWithText("RECOVERY").assertDoesNotExist(); rule.onNodeWithText("Quite close").assertExists(); rule.onNodeWithText("Not close").assertExists(); rule.onNodeWithText("Not enough nights yet").assertExists()
        tap("Recovery", 1)
        rule.onNodeWithText("RECOVERY").assertExists(); assertTrue(rule.onAllNodesWithText("80").fetchSemanticsNodes().isNotEmpty()); rule.onNodeWithText("HRV").assertExists()
        for (name in listOf("What counts as close", "Day by day", "Update WHOOP's numbers", "Methods and advanced")) tap(name)
        assertEquals(listOf("closeRule", "comparison", "whoopImport", "methods"), went)
    }

    @Test fun theSwitchBringsBackTheEarlierLab() {
        choices.newDesign = false
        show { LabPage(numbers) }
        rule.onNodeWithText("What affects you").assertDoesNotExist(); rule.onNodeWithText("PATTERNS").assertExists()
        choices.newDesign = true; rule.waitForIdle()
        rule.onNodeWithText("What affects you").assertExists(); rule.onNodeWithText("PATTERNS").assertDoesNotExist()
    }
}
