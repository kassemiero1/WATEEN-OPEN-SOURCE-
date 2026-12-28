package com.wateen.app.setup

import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.wateen.app.band.BandState
import com.wateen.app.band.BandStore
import com.wateen.app.band.Found
import com.wateen.app.band.Phase
import com.wateen.app.design.WateenTheme
import com.wateen.app.design.Words
import com.wateen.app.design.arabicIndic
import com.wateen.app.settings.Profile
import com.wateen.app.settings.ProfileStore
import com.wateen.shared.band.BandRecord
import com.wateen.shared.time.Moment
import java.io.File
import javax.crypto.KeyGenerator
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w402dp-h874dp-480dpi")
class SetupTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private var profile by mutableStateOf(Profile())
    private var band by mutableStateOf(BandState())

    private val lab by lazy {
        val aes = { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") }; val place = java.nio.file.Files.createTempDirectory("lab").toFile()
        com.wateen.app.lab.Lab(BandStore(place, { error(it) }, "1", aes), com.wateen.app.pages.Kept(File(place, "x.sealed"), com.wateen.shared.health.Experiment.serializer(), aes, { error(it) }))
    }
    private fun show(step: SetupStep, page: Int = 0, act: SetupActions = SetupActions(change = { profile = it })) =
        rule.setContent { WateenTheme(Words(false, emptyMap()), false) { androidx.compose.runtime.CompositionLocalProvider(com.wateen.app.lab.LocalLab provides lab) { Setup(profile, band, act, step, page) } } }

    @Test fun showingAPageChangesNothing() {
        profile = Profile("Sara", "woman", 1901, 175.4, 260.0)
        val before = profile
        show(SetupStep.BODY); rule.waitForIdle()
        assertEquals(before, profile)
    }

    @Test fun theRulerFollowsTheFingerAndStopsAtItsEnds() {
        show(SetupStep.BODY)
        val height = rule.onNodeWithContentDescription("Height")
        // Nine points a year: 90 to the left is ten more.
        height.performTouchInput { down(bottomCenter.copy(y = bottom - 20 * density)); repeat(30) { moveBy(androidx.compose.ui.geometry.Offset(-3 * density, 0f), 40) }; advanceEventTime(400); up() }; rule.waitForIdle()
        assertTrue("${profile.heightCm}", profile.heightCm in 181.0..186.0)
        assertEquals(1995, profile.birthYear)
        repeat(6) { height.performTouchInput { val from = bottomCenter.copy(y = bottom - 20 * density); swipe(from, from.copy(x = from.x - 180 * density), 60) }; rule.waitForIdle() }
        assertEquals(230.0, profile.heightCm, 0.0)
        height.performSemanticsAction(SemanticsActions.SetProgress) { it(200f) }; rule.waitForIdle()
        assertEquals("TalkBack goes one at a time", 229.0, profile.heightCm, 0.0)
    }

    @Test fun goalsAreWorkedOutOnceThenLeftAlone() {
        profile = Profile("", "man", weightKg = 80.0)
        show(SetupStep.BODY)
        rule.onNodeWithText("CONTINUE").performClick(); rule.waitForIdle()
        val worked = profile.withTarget(Moment.now())
        assertEquals(worked.kcalGoal, profile.kcalGoal, 0.0); assertEquals(2750.0, profile.waterGoal, 0.0)
        val calories = rule.onNodeWithContentDescription("Calories")
        calories.performTouchInput { click(center.copy(x = width - 31 * density)) }; rule.waitForIdle()
        assertEquals(worked.kcalGoal + 50, profile.kcalGoal, 0.0)
        rule.onNode(SemanticsMatcher("back") { it.config.getOrNull(SemanticsActions.OnClick)?.label == "Back" }).performClick(); rule.waitForIdle()
        rule.onNodeWithText("CONTINUE").performClick(); rule.waitForIdle()
        assertEquals("coming back keeps the edit", worked.kcalGoal + 50, profile.kcalGoal, 0.0)
        rule.onNodeWithText("Cut").performClick(); rule.waitForIdle()
        assertEquals("cut", profile.weightGoal); assertTrue(profile.kcalGoal < worked.kcalGoal)
    }

    @Test fun holdingPlusRepeatsUpToTheLimit() {
        profile = Profile(waterGoal = 4000.0)
        show(SetupStep.GOALS)
        rule.mainClock.autoAdvance = false
        val water = rule.onNodeWithContentDescription("Water").performScrollTo()
        water.performTouchInput { down(center.copy(x = width - 31 * density)) }; rule.mainClock.advanceTimeBy(3000)
        water.performTouchInput { up() }; rule.mainClock.advanceTimeBy(500)
        assertEquals(5000.0, profile.waterGoal, 0.0)
    }

    @Test fun choosingFemaleTurnsCycleOn() {
        show(SetupStep.SEX)
        rule.onNodeWithText("CONTINUE").assertIsNotEnabled()
        rule.onNodeWithText("FEMALE").performClick(); rule.onNodeWithText("CONTINUE").assertIsEnabled().performClick(); rule.waitForIdle()
        assertTrue(profile.cycle)
        rule.onNodeWithText("CYCLE TRACKING").performClick(); rule.waitForIdle(); assertFalse(profile.cycle)
    }

    @Test fun tappingABandPairsItAndGoesOn() {
        var searches = 0; var paired: String? = null
        show(SetupStep.BAND, 3, SetupActions(search = { searches++; band = BandState(Phase.Scanning) }, pair = { paired = it }))
        assertEquals("only the last page searches", 0, searches)
        rule.onNodeWithText("START PAIRING").performClick(); rule.waitUntil { searches == 1 }
        band = BandState(Phase.Scanning, listOf(Found("a", "WHOOP 5AG01", -50), Found("b", "WHOOP 5AG02", -60))); rule.waitForIdle()
        rule.onNodeWithText("WHOOP 5AG02").performClick(); rule.waitForIdle()
        assertEquals("b", paired); assertEquals(1, searches)
        rule.onNodeWithText("Coming from Whoop?").assertExists()
    }

    @Test fun aPairedBandIsNotSearchedFor() {
        var searches = 0
        band = BandState(Phase.Connected, savedId = "x")
        show(SetupStep.BAND, 4, SetupActions(search = { searches++ })); rule.waitForIdle()
        assertEquals(0, searches)
        rule.onNodeWithText("ALREADY PAIRED").assertExists(); rule.onNodeWithText("PAIR LATER").assertDoesNotExist()
        rule.onNodeWithText("CONTINUE").performClick(); rule.waitForIdle(); rule.onNodeWithText("Coming from Whoop?").assertExists()
    }

    @Test fun helpOpensAndCloses() {
        show(SetupStep.BAND, 1)
        rule.onNodeWithText("Need help?").performScrollTo().performClick(); rule.waitForIdle()
        rule.onNodeWithText("Getting the fit right").assertExists()
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }; rule.waitForIdle()
        rule.onNodeWithText("Getting the fit right").assertDoesNotExist(); rule.onNodeWithText("Put it on").assertExists()
    }
}

class ProfileStoreTest {
    @get:Rule val temp = TemporaryFolder()
    private val master = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()
    private fun store() = ProfileStore(File(temp.root, "profile")) { master }

    @Test fun keepsAnswersSealedAndApartFromTheBandsData() {
        val sara = Profile("Sara-Test", "woman", 1990, 162.0, 58.0)
        assertEquals("the iPhone's starting values", Profile(), store().read())
        assertTrue(store().save(sara)); assertEquals(sara, store().read())
        for (f in File(temp.root, "profile").listFiles()!!) assertFalse("Sara-Test" in f.readBytes().toString(Charsets.ISO_8859_1))
        val band = BandStore(File(temp.root, "band")) { master }
        band.save(listOf(BandRecord(Moment(1_790_000_000.0), 60))); band.eraseAll()
        assertEquals("erasing band data keeps the profile", sara, store().read())
    }

    @Test fun aLostKeyNeverReplacesTheAnswers() {
        store().save(Profile("Sara"))
        val other = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()
        val broken = ProfileStore(File(temp.root, "profile")) { other }
        assertEquals(Profile(), broken.read()); assertFalse(broken.save(Profile("Else")))
        assertEquals("Sara", store().read().name)
    }

    @Test fun thePersonBehindTheCalculations() {
        val now = Moment(1_798_000_000.0)
        assertEquals(31, Profile().person(now, null).age)
        val p = Profile(sex = "woman", birthYear = 2015, heightCm = 160.0, weightKg = 50.0).person(now, 188.0)
        assertEquals(14, p.age); assertTrue(p.female); assertEquals(50.0, p.weightKg, 0.0); assertEquals(160.0, p.heightCm, 0.0); assertEquals(188.0, p.highestSeen!!, 0.0)
    }

    @Test fun arabicCountsFollowTheNumber() {
        for ((from, to) in listOf("1 ليالٍ" to "1 ليلة", "بقي 2 يوم" to "بقي يومان", "خلال 2 أيام" to "خلال يومين", "5 يوم" to "5 أيام", "7 ليالي نوم" to "7 ليالي نوم",
            "30 يوم" to "30 يومًا", "12 ليالٍ" to "12 ليلة", "100 يومًا" to "100 يوم", "103 يوم" to "103 أيام", "14 يومًا" to "14 يومًا", "2 أسبوع" to "أسبوعان",
            "4 نتيجة" to "4 نتائج", "2 من 3 نموذج" to "2 من 3 نماذج", "15 مجموعات" to "15 مجموعة", "ابدأ بـ 11 عادات" to "ابدأ بـ 11 عادة", "ارتفع تعافيك 34 نقطة" to "ارتفع تعافيك 34 نقطة", "1.6 سنة" to "1.6 سنة", "10,000 خطوة" to "10,000 خطوة"))
            assertEquals(to, com.wateen.app.design.Words.count(from))
    }

    @Test fun arabicDigitsLeaveNamesAlone() {
        for ((from, to) in listOf("2,630 kcal" to "٢٬٦٣٠ kcal", "2.75 لتر" to "٢٫٧٥ لتر", "95%" to "٩٥٪", "SpO2" to "SpO2", "Whoop 5.0" to "Whoop 5.0", "gpt-4o" to "gpt-4o", "5AG0012" to "5AG0012", "3-5" to "٣-٥", "11:57" to "١١:٥٧", "عند 7. ثم" to "عند ٧. ثم"))
            assertEquals(to, arabicIndic(from))
    }
}
