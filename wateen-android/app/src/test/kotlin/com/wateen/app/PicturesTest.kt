package com.wateen.app

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import com.wateen.app.band.*
import com.wateen.app.design.*
import com.wateen.app.home.*
import com.wateen.app.pages.*
import com.wateen.app.settings.*
import com.wateen.app.setup.*
import com.wateen.shared.band.*
import com.wateen.shared.health.*
import com.wateen.shared.time.Moment
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Every screen at the iPhone pictures' size (402 x 874 points at 3x), to lay beside them (parity/side.py). */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w402dp-h874dp-480dpi")
class PicturesTest(private val arabic: Boolean, private val dark: Boolean) {
    @get:Rule val rule = createComposeRule()

    private fun picture(name: String, page: @Composable (Words) -> Unit) {
        val words = Words.load(RuntimeEnvironment.getApplication(), arabic)
        rule.setContent { WateenTheme(words, dark, still = true) { CompositionLocalProvider(LocalStatusBar provides 62.dp) { page(words) } } }
        rule.onRoot().captureRoboImage("build/pictures/$name-${if (arabic) "ar" else "en"}-${if (dark) "dark" else "light"}.png")
    }

    /** The iPhone's fixed Home numbers (HomePin). */
    @Test fun home() = picture("home") { w -> HomeScreen(homeState(w)) }

    /** The whole page at once, and as it is before the first night. */
    @Test @Config(qualifiers = "w402dp-h2700dp-480dpi") fun homeWhole() = picture("home-whole") { w -> HomeScreen(homeState(w)) }
    @Test @Config(qualifiers = "w402dp-h2700dp-480dpi") fun homeNew() = picture("home-new") { w ->
        HomeScreen(HomeState("و", null, 0, 95, true, null, null, null, null, null, null, emptyList(), Tonight("10:45", "07:00"), week(Moment(1_798_000_000.0), w.arabic), DashMetric.entries.map { DashItem(it) }, 3, stressChart = StressChart(emptyList(), Moment(0.0)), days = listOf(WeekDay("", "", null, null, true))))
    }

    /** The new design: the first screen, the whole page, before the first night, and an earlier day. */
    private fun newHome(w: Words, recovery: Int = 71) = homeState(w).copy(newDesign = true, recovery = recovery, sleep = 84, strain = 6.2, target = StrainPlanner.target(recovery),
        activities = homeState(w).activities + ActivityRow(Icon.WALK, "4.1", w.tr("Walk"), if (arabic) "8:20 ص" else "8:20 AM", "8:52 AM", Palette.activity, w.tr("Auto-detected"), minutes = 32.0),
        insights = listOf(card("bounce", "Big bounce back", "Recovery rose %@ points since yesterday. Whatever you did last night worked.", "34"), card("a", "", "")),
        weeks = DashMetric.entries.filter { it.trend != null }.associateWith { m -> listOf(6 to 42, 5 to 44, 4 to 41, 2 to 45, 1 to 48, 0 to 49).map { (b, v) -> com.wateen.app.home.WeekPoint(b, if (m == DashMetric.RESTING_HR) 100.0 - v else v.toDouble()) } })
    @Test fun homeFresh() = picture("home-fresh") { w -> HomeScreen(newHome(w)) }
    @Test @Config(qualifiers = "w402dp-h2300dp-480dpi") fun homeFreshWhole() = picture("home-fresh-whole") { w -> HomeScreen(newHome(w, 45).copy(yesterdayLogged = true)) }
    @Test @Config(qualifiers = "w402dp-h2300dp-480dpi") fun homeFreshNight() = picture("home-fresh-night") { w -> HomeScreen(newHome(w, 45).copy(yesterdayLogged = true, night = true, tonight = Tonight("2:15", "11:20", w.tr("Exact time"), "11:20", true))) }
    @Test @Config(qualifiers = "w402dp-h2300dp-480dpi") fun homeNight() = picture("home-night") { w -> HomeScreen(homeState(w).copy(night = true, tonight = Tonight("2:15", "11:20", null, "11:20", true))) }
    @Test @Config(qualifiers = "w402dp-h2300dp-480dpi") fun homeFreshStart() = picture("home-fresh-start") { w ->
        HomeScreen(HomeState("و", null, 0, 95, true, null, null, null, null, null, null, emptyList(), Tonight("10:45", "07:00"), week(Moment(1_798_000_000.0), w.arabic), DashMetric.START.map { DashItem(it) }, 3, stressChart = StressChart(emptyList(), Moment(0.0)), days = listOf(WeekDay("", "", null, null, true)), getStarted = true, newDesign = true))
    }

    private fun homeState(w: Words): HomeState {
        fun time(t: String, pm: Boolean) = if (arabic) t + " " + (if (pm) "م" else "ص") else t + " " + (if (pm) "PM" else "AM")
        return HomeState("S", "Sara", 5, 80, true, 80, 70, 10.0, StrainPlanner.target(70), 1.0, time("9:30", true), listOf(
            ActivityRow(Icon.MOON, "7:00", w.tr("Sleep"), time("12:00", false), time("7:30", false)),
            ActivityRow(Icon.ARMCHAIR, "0:30", w.tr("Nap"), time("2:00", true), time("2:30", true))), Tonight("11:00", "07:00"), week(Moment(1_797_930_000.0), arabic), listOf(
            DashItem(DashMetric.HRV, "60", "56", Trend.UP, true), DashItem(DashMetric.RESTING_HR, "54", "55"), DashItem(DashMetric.STEPS, null, "8,000"),
            DashItem(DashMetric.ZONES_LOW, "0:25", "0:25"), DashItem(DashMetric.ZONES_HIGH, "0:10", "0:10"), DashItem(DashMetric.STRENGTH, "0:00", "0:00"),
            DashItem(DashMetric.VO2), DashItem(DashMetric.CALORIES, "2,300", "2,100", Trend.UP), DashItem(DashMetric.STRESS_CHART), DashItem(DashMetric.WEEK_CHART), DashItem(DashMetric.SLEEP_DEBT, "0:40", "0:15", Trend.UP, false)),
            stressChart = stress(), days = listOf(60 to 9.0, 75 to 11.0, 55 to 12.5, 40 to 7.0, 65 to 10.5, 80 to 13.0, 70 to null).mapIndexed { i, (r, s) ->
                val day = Moment(1_797_930_000.0) + (i - 6) * 86400.0; WeekDay(weekday(day, arabic, true), dayNumber(day), s, r, i == 6) })
    }

    private fun stress(): StressChart {
        val start = 1_797_915_600.0
        return StressChart((0 until 1140).map { i ->
            val v = if (i % 130 in 20..30) 2.9 else if (i < 1000) 1.7 + 0.15 * kotlin.math.sin(i / 7.0) else 0.6 + 0.4 * kotlin.math.sin(i / 20.0)
            com.wateen.shared.health.StressPoint(Moment(start + i * 60), v, false)
        }, Moment(start + 1140 * 60))
    }

    /** Scrolled past the rings: they stay at the top, small. The iPhone's "todayWhoop" page 4. */
    @Test fun homeScrolled() = picture("home-scrolled") { w -> HomeScreen(homeState(w), androidx.compose.foundation.ScrollState(4278)) }

    @Test fun homeActivities() = picture("home-activities") { w ->
        fun row(i: Icon, name: String) = ActivityRow(i, "11.4", w.tr(name), "4:03 PM", "4:53 PM", Palette.activity, w.tr("Auto-detected"))
        HomeScreen(homeState(w).copy(health = com.wateen.shared.health.HealthCheck.Flag("Very elevated", com.wateen.shared.health.Vital.Kind.SKIN_TEMP, 1, true), overMidnight = true,
            activities = listOf(ActivityRow(Icon.PERSON, "11.4", w.tr("Activity"), "4:03 PM", "4:53 PM", Palette.activity), row(Icon.WALK, "Walk"), row(Icon.RUN, "Run"), row(Icon.HIKE, "Hiking"))), androidx.compose.foundation.ScrollState(500))
    }

    /** The iPhone's "todayPast". */
    @Test fun homePast() = picture("home-past") { w ->
        val day = Moment(1_797_843_600.0)
        fun row(i: Icon, v: String, name: String, a: String, b: String, t: Tone) = ActivityRow(i, v, w.tr(name), a, b, t)
        HomeScreen(HomeState("S", "Sara", 20, null, false, 85, 82, 12.2, StrainPlanner.target(82), null, null, listOf(row(Icon.MOON, "7:30", "Sleep", "11:00 PM", "7:00 AM", Palette.sleep), row(Icon.PERSON, "11.4", "Activity", "4:03 PM", "4:53 PM", Palette.activity)),
            week = week(day, arabic), dayTitle = dayTitle(day, arabic), canGoBack = true, past = PastView(true, bothDates(day, arabic))))
    }
    /** The iPhone's "today": a new account. */
    @Test fun homeStart() = picture("home-start") { w ->
        HomeScreen(homeState(w).copy(streak = 20, sleep = null, recovery = null, strain = null, target = null, stress = null, nightsLeft = 3, getStarted = true, insights = listOf(card("calibrating", "Getting to know you", "Wear the band to sleep tonight. Recovery becomes fully personal after 3 nights."))))
    }
    private fun card(id: String, title: String, body: String, arg: String = "") = com.wateen.shared.health.InsightCard(id, title, body, arg)
    @Test fun homeRefreshing() = picture("home-refreshing") { w ->
        HomeScreen(homeState(w).copy(insights = listOf(card("bounce", "Big bounce back", "Recovery rose %@ points since yesterday. Whatever you did last night worked.", "34"), card("a", "", ""), card("b", "", ""))),
            pull = HomePull(3f, androidx.compose.runtime.rememberCoroutineScope(), { null }, 60f, true))
    }
    /** The cards' pictures, a few at a time on top, then the last one gone. */
    @Test fun insightCards() = picture("home-cards") { w ->
        val s = homeState(w).copy(nightHours = listOf(6.2, 7.0, 5.5, 7.6, 6.6, 7.1, 8.0))
        androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.padding(16.dp), androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
            for (c in listOf(card("debt-down", "Less sleep debt", "You paid off %@ of sleep debt last night. An early night helps clear the rest.", "1:20"), card("strain-target", "Today's strain target", "Aim for %@ today, based on your recovery.", "12.5–15.5"),
                card("green-twice", "Back-to-back green", "Two green days in a row. Your body is handling your load well."), card("vitals-normal", "Your vitals look normal", "Everything measured last night is inside your usual range."),
                card("charge", "Charge your band before bed", "It's at %@%%. A full charge makes sure tonight's sleep is recorded.", "18"), card("calibrating", "Getting to know you", "Wear the band to sleep tonight. Recovery becomes fully personal after 3 nights.")))
                com.wateen.app.home.InsightStack(s.copy(insights = listOf(c, card("walk", "Time for a walk", ""), card("x", "", ""))), false, {}, androidx.compose.ui.Modifier)
            com.wateen.app.home.AllSet(androidx.compose.ui.Modifier.fillMaxWidth().height(100.dp))
        }
    }
    @Test fun homeCaughtUp() = picture("home-caught-up") { w -> HomeScreen(homeState(w), pull = HomePull(3f, androidx.compose.runtime.rememberCoroutineScope(), { null }, caughtUp = "3:00 PM")) }
    @Test fun calendar() = picture("calendar") { w ->
        val today = com.wateen.shared.time.Cal().startOfDay(Moment(1_797_930_000.0))
        HomeScreen(homeState(w)); DayCalendar(today - 86400.0, today - 12 * 86400.0, today, {}) {}
    }

    private fun device(state: BandState, night: Coverage? = null, ask: Boolean = false) = DeviceInfo(state, null, ask, "", night)
    private val paired = BandState(Phase.Connected, savedId = "x", band = BandStatus("50.42.1.0", "1A2B", 95.0, false, 62, LockDetector.State.Unlocked, listenOnly = false))

    @Test fun device() = picture("device") { DeviceSettings(device(paired), DeviceActions()) }
    @Test fun deviceAdvanced() = picture("device-advanced") { DeviceSettings(device(paired), DeviceActions(), startAdvanced = true) }
    @Test fun devicePairing() = picture("device-pairing") { DeviceSettings(device(BandState(Phase.Scanning, listOf(Found("a", "WHOOP 5A00", -50)))), DeviceActions()) }

    /** The whole page at once, with everything that can show. */
    @Test @Config(qualifiers = "w402dp-h1700dp-480dpi") fun deviceWhole() = picture("device-whole") {
        val start = Moment(1_790_000_000.0)
        val night = Coverage((0L until 28_000L).map { BandRecord(start + it.toDouble(), 55, motion = MotionState.of(0)) }, start, start + 86400.0)
        DeviceSettings(device(paired.copy(band = paired.band.copy(problem = Note("The band disconnected. Sync resumes next time."), sync = SyncStatus.Syncing(12480), lastSync = start)), night, ask = true), DeviceActions())
    }
    private fun intro(name: String, set: com.wateen.app.intro.IntroSet, page: Int) = picture("intro-$name") { com.wateen.app.intro.IntroView(set, page) {} }
    @Test fun introFirst() = intro("first", com.wateen.app.intro.IntroSet.WA, 0)
    @Test fun introGap() = intro("gap", com.wateen.app.intro.IntroSet.WA, 2)
    @Test fun introPace() = intro("pace", com.wateen.app.intro.IntroSet.WA, 8)
    @Test fun introScene() = intro("scene", com.wateen.app.intro.IntroSet.SM, 1)
    /** Every card's picture and words, small: the iPhone's "introGallery". */
    @Test @Config(qualifiers = "w402dp-h2300dp-480dpi") fun introAll() = picture("intro-all") {
        val all = com.wateen.app.intro.IntroSet.entries.flatMap { s -> s.cards.map { s to it } }
        androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color(0xFF12171A)).padding(10.dp), androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
            for (row in all.chunked(4)) androidx.compose.foundation.layout.Row(androidx.compose.ui.Modifier, androidx.compose.foundation.layout.Arrangement.spacedBy(6.dp)) {
                for ((s, c) in row) androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.width(91.dp)) { com.wateen.app.intro.IntroArt(c, s.colors, 88.dp); com.wateen.app.design.W(com.wateen.app.design.tr(c.title), 7.0, color = com.wateen.app.design.always(0xFFFFFF)) }
            }
        }
    }

    /** The newest introductions, larger. */
    @Test @Config(qualifiers = "w402dp-h860dp-480dpi") fun introPages() = picture("intro-pages") {
        val all = com.wateen.app.intro.IntroSet.entries.takeLast(6).flatMap { s -> s.cards.map { s to it } }
        androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color(0xFF12171A))) {
            for (row in all.chunked(3)) androidx.compose.foundation.layout.Row { for ((s, c) in row) com.wateen.app.intro.IntroArt(c, s.colors, 134.dp) }
        }
    }

    @Test fun question() = picture("question") { Question("Forget this band?", "Your data stays on this phone. To pair again, also unpair it in the phone's Bluetooth settings.", "Forget", true, {}) {} }

    // Setup, as the iPhone's "onboarding" and "pairing" pictures: the starting profile, nothing chosen yet.
    private fun setup(name: String, step: SetupStep, page: Int = 0, profile: Profile = Profile(), band: BandState = BandState()) = picture(name) { Setup(profile, band, SetupActions(), step, page) }
    @Test fun setupWelcome() = setup("setup-0", SetupStep.WELCOME)
    @Test fun setupAbout() = setup("setup-1", SetupStep.SEX)
    @Test fun setupAboutChosen() = setup("setup-1-chosen", SetupStep.SEX, profile = Profile("Sara", "woman"))
    @Test fun setupFeatures() = setup("setup-2", SetupStep.FEATURES)
    @Test fun setupBody() = setup("setup-4", SetupStep.BODY)
    @Test fun setupGoals() = setup("setup-5", SetupStep.GOALS, profile = Profile().withTarget(Moment.now()).copy(waterGoal = 2750.0))
    @Test fun setupDone() = setup("setup-9", SetupStep.DONE)
    @Test fun setupBand0() = setup("setup-band-0", SetupStep.BAND, 0)
    @Test fun setupBand1() = setup("setup-band-1", SetupStep.BAND, 1)
    @Test fun setupBand2() = setup("setup-band-2", SetupStep.BAND, 2)
    @Test fun setupBand3() = setup("setup-band-3", SetupStep.BAND, 3)
    @Test fun setupBand4() = setup("setup-band-4", SetupStep.BAND, 4)
    @Test fun setupBandFound() = setup("setup-band-found", SetupStep.BAND, 4, band = BandState(Phase.Scanning, listOf(Found("a", "WHOOP 5AG0012345", -50), Found("b", "WHOOP 5AG0067890", -70))))

    companion object {
        @JvmStatic @ParameterizedRobolectricTestRunner.Parameters(name = "arabic {0}, dark {1}")
        fun looks() = listOf(arrayOf(false, true), arrayOf(false, false), arrayOf(true, true), arrayOf(true, false))
    }

    private val choices = Choices(RuntimeEnvironment.getApplication().getSharedPreferences("test", 0))
    private fun inner(name: String, page: @Composable () -> Unit) = picture(name) { CompositionLocalProvider(LocalChoices provides choices, LocalActivities provides activities, LocalTrends provides Samples.trends) { page() } }

    private val sleep get() = Samples.nights.last().let { n -> SleepReading(Samples.now + 40_000.0, null, n, SleepScore(n, Samples.nights.dropLast(1).takeLast(4), Samples.need.total, cal = Samples.cal), Samples.need.total, Samples.need,
        Samples.nights.dropLast(1), Samples.sleep, true, 0, 34.5, Nap(Samples.day + 54_000.0, Samples.day + 58_600.0)) }
    @Test @Config(qualifiers = "w402dp-h6900dp-320dpi") fun sleepBefore() = inner("sleep-before") { choices.newDesign = false; SleepPage(sleep, {}) }
    @Test @Config(qualifiers = "w402dp-h4600dp-320dpi") fun sleepPage() = inner("sleep") { choices.newDesign = true; SleepPage(sleep, {}) }
    @Test @Config(qualifiers = "w402dp-h1900dp-320dpi") fun sleepHeart() = inner("sleep-heart") { NewSleep(sleep, {}, NightView.HEART) }
    @Test @Config(qualifiers = "w402dp-h2100dp-320dpi") fun sleepStress() = inner("sleep-stress") { NewSleep(sleep, {}, NightView.STRESS) }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun sleepNew() = inner("sleep-new") { SleepPage(SleepReading(Samples.now, nightsLeft = 3), {}) }
    @Test @Config(qualifiers = "w402dp-h2500dp-320dpi") fun sleepGuide() = inner("sleep-guide") { SleepGuide() }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun sleepGoal() = inner("sleep-goal") { SleepGoalPage() }
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun metricRecovery() = inner("metric-recovery") { MetricSheet("recovery", "Sample") {} }

    private val activities = java.nio.file.Files.createTempDirectory("activities").toFile().let { f -> Activities(f, { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") }, { error(it) }) }

    private val recovery get() = RecoveryReading(null, Samples.nights.last(), Samples.recovery?.score, 53, Samples.week(RecoveryReading.metrics), listOf("Late meal", "Caffeine"), 12.0, Samples.recovery, Samples.baseline)
    @Test @Config(qualifiers = "w402dp-h4600dp-320dpi") fun recoveryBefore() = inner("recovery-before") { choices.newDesign = false; RecoveryPage(recovery) }
    @Test @Config(qualifiers = "w402dp-h2900dp-320dpi") fun recoveryPage() = inner("recovery") { choices.newDesign = true; RecoveryPage(recovery) }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun recoveryNew() = inner("recovery-new") { RecoveryPage(RecoveryReading(week = Week(Samples.week(emptyList()).days, emptyMap(), emptyMap()), nightsLeft = 3)) }
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun recoveryGuide() = inner("recovery-guide") { RecoveryGuide() }

    private val strain get() = StrainReading(Samples.evening, null, 11.8, Samples.score, 45, 8421, 2300.0, 640.0, Samples.workouts, Samples.history, Samples.week(StrainReading.metrics), Samples.zones, Samples.baseline, Samples.person)
    @Test @Config(qualifiers = "w402dp-h5600dp-320dpi") fun strainBefore() = inner("strain-before") { choices.newDesign = false; StrainPage(strain) }
    @Test @Config(qualifiers = "w402dp-h3600dp-320dpi") fun strainPage() = inner("strain") { choices.newDesign = true; StrainPage(strain) }
    @Test @Config(qualifiers = "w402dp-h3200dp-320dpi") fun strainPast() = inner("strain-past") { StrainPage(strain.copy(label = Samples.day - 86400.0, score = Samples.score, workouts = Samples.workouts.take(2))) }
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun strainGuide() = inner("strain-guide") { StrainGuide() }
    @Test @Config(qualifiers = "w402dp-h2900dp-320dpi") fun togetherGuide() = inner("together-guide") { TogetherGuide(45, 11.8, Samples.days) }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun heartZones() = inner("heart-zones") { choices.maxHR = 0.0; choices.zoneBounds = null; HeartZonesPage(56.0, 31, 191.0) }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun heartZonesOwn() = inner("heart-zones-own") { choices.maxHR = 188.0; choices.zoneBounds = listOf(110.0, 130.0, 145.0, 160.0, 172.0); HeartZonesPage(56.0, 31, null) }

    private val stats get() = Samples.workouts[1].let { w -> ActivityStats.of(w, Samples.epochs, Samples.zones, BurnModel.of(56.0, 186.0, 31, false, 75.0, 175.0), (1..5).map { LoggedActivity(w.start - it * 86400.0 * 3, 40.0, 8.0 + it, 380.0, 128.0, 165.0, listOf(0.1, 0.1 + it * 0.03, 0.2, 0.3 - it * 0.02, 0.2, 0.05)) }) }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun activityPage() = inner("activity") { ActivityPage(Samples.workouts[1], Samples.zones, stats, Samples.evening) }
    private val manual get() = ManualActivity("Padel", Samples.day + 60_000.0, 74.0, "padel", "wrist", 129.0, 171.0, 12.6, 612.0, listOf(12.0, 20.0, 24.0, 14.0, 3.0), Samples.epochs.map { it.bpm!! }, (0..60).map { listOf(24.7 + kotlin.math.sin(it / 9.0) * 0.004, 46.7 + it * 0.0002) }, 5.42)
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun workoutPage() = inner("workout") { WorkoutPage(manual, null) }
    @Test fun typePicker() = inner("type-picker") { TypePicker("padel", {}) {} }
    @Test fun liveSetup() = inner("live-setup") { LivePage(LiveWorkout(RuntimeEnvironment.getApplication()) { null }, null, { error("") }, {}) {} }

    private fun trend(name: String, m: TrendMetric, open: Boolean = false, month: Boolean = false, new: Boolean = true) = inner(name) { choices.newDesign = new; TrendPage(m, open, month) }
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun trendBefore() = trend("trend-before", TrendMetric.RECOVERY, new = false)
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun trendListBefore() = trend("trend-list-before", TrendMetric.STEPS, true, new = false)
    @Test @Config(qualifiers = "w402dp-h2900dp-320dpi") fun zonesBefore() = inner("zones-before") { choices.newDesign = false; ZoneTrendPage(ZoneKind.LOW) }
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun trendRecovery() = trend("trend-recovery", TrendMetric.RECOVERY)
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun trendHRV() = trend("trend-hrv", TrendMetric.HRV)
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun trendConsistency() = trend("trend-consistency", TrendMetric.CONSISTENCY, month = true)
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun trendSleepStress() = trend("trend-sleep-stress", TrendMetric.SLEEP_STRESS, month = true)
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun trendSteps() = trend("trend-steps", TrendMetric.STEPS)
    @Test @Config(qualifiers = "w402dp-h2900dp-320dpi") fun zonesLow() = inner("zones-low") { ZoneTrendPage(ZoneKind.LOW) }
    @Test @Config(qualifiers = "w402dp-h2600dp-320dpi") fun zonesStrength() = inner("zones-strength") { ZoneTrendPage(ZoneKind.STRENGTH) }

    /** Every state of the orb: older, younger, on track, locked, before the reveal. */
    @Test @Config(qualifiers = "w402dp-h1900dp-320dpi") fun ageOrbs() = inner("age-orbs") { Page {
        fun age(gap: Double) = com.wateen.shared.age.WateenAgeResult(31, 31 + gap, 1.7, emptyList(), 180, 2.0)
        androidx.compose.foundation.layout.Column {
            for ((gap, pace) in listOf(1.6 to 3.0, -2.5 to 1.0, 0.1 to 0.2)) com.wateen.app.age.AgeOrb(330.dp, com.wateen.app.age.OrbLook.of(gap), pace) { com.wateen.app.age.AgeWords(age(gap)) }
            com.wateen.app.age.AgeOrb(330.dp, com.wateen.app.age.OrbLook.locked)
            com.wateen.app.age.AgeOrb(330.dp, com.wateen.app.age.OrbLook.hidden, 1.5)
        }
    } }

    // MARK: Alarm. The iPhone's pictures show 11:57 PM to 7:00 AM.
    private val tools = com.wateen.app.alarm.AlarmTools(nights = 5, listenOnly = true)
    private fun alarm(name: String, set: (Choices) -> Unit = {}, page: @Composable () -> Unit) = inner(name) { choices.apply { alarmOn = false; phoneAlarmOn = false; sinkCode = ""; set(this) }; CompositionLocalProvider(com.wateen.app.alarm.LocalAlarm provides tools) { page() } }
    @Test @Config(qualifiers = "w402dp-h2200dp-480dpi") fun planner() = alarm("planner") { com.wateen.app.alarm.PlannerPage(Samples.evening, emptyList(), emptyList()) }
    @Test @Config(qualifiers = "w402dp-h2200dp-480dpi") fun plannerOn() = alarm("planner-on", { it.alarmOn = true; it.wakeSchedule = mapOf(5 to 330); it.alarmMode = AlarmMode.GREEN }) { com.wateen.app.alarm.PlannerPage(Samples.evening, emptyList(), emptyList()) }
    private val need = com.wateen.shared.health.NightNeed(8.0, 0.3, 0.9, 0.5, 8.7)
    @Test @Config(qualifiers = "w402dp-h2200dp-480dpi") fun plannerNeed() = alarm("planner-need", { it.alarmOn = true; it.sleepGoal = com.wateen.app.settings.SleepGoal.PEAK; it.note(need, Samples.evening) }) { com.wateen.app.alarm.PlannerPage(Samples.evening, emptyList(), emptyList()) }
    @Test fun plannerLate() = alarm("planner-late", { it.sleepGoal = com.wateen.app.settings.SleepGoal.PEAK }) { com.wateen.app.alarm.PlannerPage(Samples.cal.startOfDay(Samples.evening, 1) + 1700.0, emptyList(), emptyList()) }
    @Test fun alarmTop() = alarm("alarm") { com.wateen.app.alarm.AlarmPage(Samples.evening) }
    @Test @Config(qualifiers = "w402dp-h1500dp-480dpi") fun alarmWhole() = alarm("alarm-whole", { it.alarmOn = true; it.phoneAlarmOn = true; it.alarmDays = setOf(1, 3) }) { com.wateen.app.alarm.AlarmPage(Samples.evening) }
    private fun check(name: String, step: com.wateen.app.alarm.CheckStep, sink: String = "") = alarm(name, { it.sinkCode = sink }) { com.wateen.app.alarm.WakeCheck(true, { choices.plan(Samples.evening, emptyList(), emptyList()) }, {}, {}, {}, {}, step) }
    @Test fun checkBreath() = check("check", com.wateen.app.alarm.CheckStep.READY)
    @Test fun checkSink() = check("check-sink", com.wateen.app.alarm.CheckStep.READY, "123")
    @Test fun checkMorning() = check("check-morning", com.wateen.app.alarm.CheckStep.DONE)
    @Test fun ringing() = alarm("ringing") { com.wateen.app.alarm.RingingPage(Samples.evening) {} }
    @Test fun sinkScan() = alarm("sink-scan") { com.wateen.app.alarm.SinkScan(null, {}) {} }
    @Test fun schedule() = alarm("schedule", { it.wakeSchedule = mapOf(6 to 540) }) { Page {}; com.wateen.app.alarm.ScheduleSheet {} }

    @Test @Config(qualifiers = "w402dp-h3000dp-320dpi") fun stressBefore() = inner("stress-before") { choices.newDesign = false; StressPage(Samples.stress) }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun stressTrendBefore() = inner("stress-trend-before") { choices.newDesign = false; StressTrendPage(StressPart.TOTAL, Samples.stress) }
    @Test @Config(qualifiers = "w402dp-h2400dp-320dpi") fun stressPage() = inner("stress") { choices.newDesign = true; StressPage(Samples.stress) }
    @Test @Config(qualifiers = "w402dp-h2200dp-320dpi") fun stressNew() = inner("stress-new") { StressPage(object : StressSource by Samples.stress { override val today = null; override val nightsLeft = 3; override val ready = false }) }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun stressTrend() = inner("stress-trend") { StressTrendPage(StressPart.TOTAL, Samples.stress) }
    @Test fun breathCalm() = inner("breath-calm") { BreathPage(BreathKind.CALM, 72) }
    @Test fun breathSigh() = inner("breath-sigh") { BreathPage(BreathKind.SIGH, 72) }
    @Test fun breathEnergise() = inner("breath-energise") { BreathPage(BreathKind.ENERGISE, null) }
    @Test fun breathDone() = inner("breath-done") { BreathPage(BreathKind.CALM, 66, BreathResult(76, 66, 300.0)) }
    @Test fun breathLive() = inner("breath-live") { black { BreathLive(BreathKind.CALM, 68, 12.0) {} } }
    @Test fun breathSafety() = inner("breath-safety") { black { BreathSafety(BreathKind.ENERGISE, {}) {} } }
    @Composable private fun black(page: @Composable () -> Unit) = CompositionLocalProvider(com.wateen.app.design.LocalDark provides true) { androidx.compose.foundation.layout.Box(androidx.compose.ui.Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color.Black)) { page() } }

    private val vitals get() = VitalsReading.of(Samples.today, Samples.evening, Samples.cal)
    @Test @Config(qualifiers = "w402dp-h1300dp-320dpi") fun vitalsBefore() = inner("vitals-before") { choices.newDesign = false; VitalsPage(vitals, 72, List(60) { 70 + 6 * kotlin.math.sin(it / 5.0) }) {} }
    @Test @Config(qualifiers = "w402dp-h2100dp-320dpi") fun calibrationBefore() = inner("calibration-before") { choices.newDesign = false; CalibrationPage(9) }
    @Test @Config(qualifiers = "w402dp-h1300dp-320dpi") fun vitalsPage() = inner("vitals") { choices.newDesign = true; VitalsPage(vitals, 72, List(60) { 70 + 6 * kotlin.math.sin(it / 5.0) }) {} }
    @Test @Config(qualifiers = "w402dp-h874dp-320dpi") fun vitalsNear() = inner("vitals-near") { VitalsPage(VitalsReading(listOf(
        Vital(Vital.Kind.BREATHING, 15.3, 14.6, 15.2, 13.9, 15.9, 14.4, 15.4), Vital(Vital.Kind.RESTING_HR, 55.0, 52.0, 56.0, 46.0, 62.0, 50.0, 58.0),
        Vital(Vital.Kind.HRV, 60.0, 61.0, 72.0, 44.0, 88.0, 55.0, 77.0), Vital(Vital.Kind.SKIN_TEMP, 0.4, -0.3, 0.3, -0.9, 0.9, -0.5, 0.5)), 7, Samples.zones, 98.0 to Samples.evening), 81, listOf(80.0, 83.0, 81.0)) {} }
    @Test @Config(qualifiers = "w402dp-h1300dp-320dpi") fun vitalsNew() = inner("vitals-new") { VitalsPage(VitalsReading(Vital.Kind.entries.map { Vital.of(it, emptyList(), Samples.evening, Samples.cal) }, 2, Samples.zones), null) {} }
    @Test @Config(qualifiers = "w402dp-h2100dp-320dpi") fun calibrationPage() = inner("calibration") { choices.newDesign = true; CalibrationPage(9) }

    private val connected = BandState(Phase.Connected, savedId = "x", band = com.wateen.shared.band.BandStatus(battery = 71.0, bpm = 72, lastSync = Samples.evening - 300.0))
    private fun health(name: String, h: com.wateen.shared.age.Healthspan?, open: Boolean, t: Today? = Samples.today, band: BandState = connected) = inner(name) { choices.ageRevealed = open
        CompositionLocalProvider(com.wateen.app.age.LocalAge provides h, com.wateen.app.home.LocalTab provides com.wateen.app.home.Tab(2)) { HealthTab(t, band, Samples.evening, if (t == null) null else Samples.stress) } }
    @Test @Config(qualifiers = "w402dp-h2500dp-320dpi") fun healthBefore() { choices.newDesign = false; try { health("health-before", Samples.healthspan(true, 40), true) } finally { choices.newDesign = true } }
    @Test fun healthLong() = health("health-long", Samples.healthspan(false, 180), true)
    @Test @Config(qualifiers = "w402dp-h2500dp-320dpi") fun healthTab() = health("health", Samples.healthspan(true, 40), true)
    @Test @Config(qualifiers = "w402dp-h2700dp-320dpi") fun healthNew() = health("health-new", null, false, null, BandState())
    @Test fun healthReveal() = health("health-reveal", Samples.healthspan(true, 40), false)
    private fun age(name: String, h: com.wateen.shared.age.Healthspan?, open: Boolean = true) = inner(name) { choices.ageRevealed = open; com.wateen.app.age.AgePage(h) {} }
    @Test @Config(qualifiers = "w402dp-h4000dp-320dpi") fun agePage() = age("age", Samples.healthspan(true, 40))
    @Test @Config(qualifiers = "w402dp-h4000dp-320dpi") fun ageLong() = age("age-long", Samples.healthspan(false, 180))
    @Test fun ageReveal() = age("age-reveal", Samples.healthspan(true, 40), false)
    @Test fun ageRevealed() = inner("age-revealed") { com.wateen.app.age.AgeReveal(Samples.healthspan(true, 40).age, start = true) {} }
    @Test @Config(qualifiers = "w402dp-h2900dp-320dpi") fun ageInfo() = inner("age-info") { com.wateen.app.age.AgeInfo {} }
    // MARK: Profile, levels, streak, achievements
    private val medals by lazy { val cal = Samples.cal; val nights = (0 until 34).map { i -> Samples.nights.last().let { n -> n.copy(inBed = n.inBed - i * 86400.0, outOfBed = n.outOfBed - i * 86400.0) } }.reversed()
        val types = com.wateen.app.pages.Learn.of(RuntimeEnvironment.getApplication()).types.associateBy { it.id }
        val done = listOf("padel" to 12, "run" to 6, "gym" to 3).flatMap { (id, n) -> (1..n).map { com.wateen.shared.health.LoggedType(id, types.getValue(id).name, types.getValue(id).symbol, Samples.day - it * 2 * 86400.0) } }
        com.wateen.shared.health.Achievements.of(nights, (0 until 34).map { i -> com.wateen.shared.health.DaySummary(cal.startOfDay(Samples.day, -i), 9.0 + (i * 7 % 9), 50 + (i * 13 % 48), steps = 7000 + i * 977 % 6000) }, 8.0, done, emptyList(), 7, Samples.healthspan(true, 40).age, Samples.evening, cal) }
    private fun mine(name: String, a: com.wateen.shared.health.Achievements = medals, page: @Composable () -> Unit) = inner(name) { choices.ageRevealed = true; CompositionLocalProvider(com.wateen.app.profile.LocalMedals provides a, com.wateen.app.age.LocalAge provides Samples.healthspan(true, 40), com.wateen.app.settings.LocalProfile provides Profile("Sara", "woman")) { page() } }
    @Test @Config(qualifiers = "w402dp-h2900dp-320dpi") fun profilePage() = mine("profile") { com.wateen.app.profile.ProfilePage(Samples.evening) }
    @Test @Config(qualifiers = "w402dp-h2500dp-320dpi") fun levels() = mine("levels") { com.wateen.app.profile.LevelsPage() }
    @Test @Config(qualifiers = "w402dp-h1200dp-320dpi") fun streak() = mine("streak") { com.wateen.app.profile.StreakPage(Samples.evening) }
    @Test fun streakPopup() = mine("streak-popup") { com.wateen.app.profile.StreakPopup(5, Samples.evening) {} }
    @Test @Config(qualifiers = "w402dp-h2300dp-320dpi") fun achievementsPage() = mine("achievements") { com.wateen.app.profile.AchievementsPage() }
    @Test fun achievementNew() = mine("achievement") { com.wateen.app.profile.AchievementPage(medals.badges.first { it.id == "sleep-specialist" }.copy(count = 0, dates = emptyList())) }
    private val steps get() = com.wateen.shared.health.Badge("steady-stepper", "Steady Stepper", "Total days with 10,000+ steps", com.wateen.shared.health.Badge.Category.STRAIN, com.wateen.shared.health.Badge.Outline.DIAMOND, dates = (0..6).map { Samples.day - (12 - it) * 86400.0 }, count = 7)
    @Test @Config(qualifiers = "w402dp-h1000dp-480dpi") fun achievementEarned() = mine("achievement-earned") { com.wateen.app.profile.AchievementPage(steps) }
    @Test fun achievementCard() = mine("achievement-card") { com.wateen.app.profile.BadgeCard(steps) }
    @Test fun unlocked() = mine("achievement-unlocked") { com.wateen.app.profile.Celebration(listOf(com.wateen.shared.health.Badge("green-monster", "Green Monster", "Total green Recoveries", com.wateen.shared.health.Badge.Category.RECOVERY, com.wateen.shared.health.Badge.Outline.SHIELD, count = 100), steps), null, {}) {} }

    private fun set(name: String, c: (Choices) -> Unit = {}, p: Profile = Profile(name = "Sara", sex = "woman", cycle = true), page: @Composable () -> Unit) = inner(name) { c(choices); CompositionLocalProvider(LocalProfile provides p, LocalSettings provides SettingsTools(version = "1.0", build = "390")) { page() } }
    @Test fun settings() = set("settings") { SettingsHome() }
    @Test @Config(qualifiers = "w402dp-h1300dp-320dpi") fun settingsApp() = set("settings-app") { SettingsOf("app") }
    @Test fun settingsJournal() = set("settings-journal") { CompositionLocalProvider(com.wateen.app.journal.LocalJournal provides journal) { SettingsOf("journal") } }
    @Test fun settingsPrivacy() = set("settings-privacy") { SettingsOf("privacy") }
    @Test @Config(qualifiers = "w402dp-h3900dp-320dpi") fun settingsTutorials() = set("settings-tutorials") { SettingsOf("tutorials") }
    @Test fun settingsExport() = set("settings-export") { SettingsOf("export") }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun settingsAccount() = set("settings-account") { SettingsOf("account") }
    @Test fun settingsLanguage() = set("settings-language") { SettingsOf("language") }
    @Test fun settingsLook() = set("settings-look", { it.appIcon = "light" }) { SettingsOf("look") }
    @Test fun settingsToday() = set("settings-today") { SettingsOf("today") }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun settingsNutrition() = set("settings-nutrition") { SettingsOf("nutrition") }
    @Test fun settingsRamadan() = set("settings-ramadan", p = Profile(iftar = 1062)) { SettingsOf("ramadan") }
    @Test fun settingsAbout() = set("settings-about") { SettingsOf("about") }
    @Test @Config(qualifiers = "w402dp-h1600dp-320dpi") fun settingsNotifications() = set("settings-notifications") { SettingsOf("notifications") }
    @Test fun settingsHide() = set("settings-hide") { SettingsOf("hide") }
    @Test @Config(qualifiers = "w402dp-h2300dp-320dpi") fun settingsAlerts() = set("settings-alerts", { it.turn("bandAlerts.on.bedtime", true) }) { CompositionLocalProvider(LocalListening provides Listening(true, false) {}) { SettingsOf("alerts") } }
    @Test @Config(qualifiers = "w402dp-h1900dp-320dpi") fun customize() = set("customize") { com.wateen.app.home.CustomizeDashboard {} }
    @Test @Config(qualifiers = "w402dp-h3200dp-320dpi") fun homeAll() = picture("home-all") { w -> HomeScreen(homeState(Samples.today, Person(31), Samples.evening, w, rows = DashMetric.entries, bpm = 62).copy(hidden = true)) }

    @Test fun report() = inner("health-report") {
        val r by androidx.compose.runtime.produceState<ReportNumbers?>(null) { value = ReportNumbers.of(Samples.today, Samples.trends, Samples.evening) }
        val w = LocalWords.current
        androidx.compose.foundation.Canvas(androidx.compose.ui.Modifier.fillMaxSize()) { r?.let { n -> drawContext.canvas.nativeCanvas.let { c -> c.save(); c.scale(size.width / 595, size.width / 595); drawReport(c, RuntimeEnvironment.getApplication(), w, n); c.restore() } } }
    }

    // Food (NutritionView, AddFoodSheet).
    private val food by lazy { com.wateen.app.food.FoodLog(java.nio.file.Files.createTempDirectory("food").toFile(), { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") }, { error(it) }) }
    private val ai by lazy { com.wateen.app.ai.AIStore(java.nio.file.Files.createTempDirectory("ai").toFile(), choices, { error(it) }) { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") } }
    private fun fed(name: String, logged: Boolean = false, page: @Composable () -> Unit) = inner(name) {
        val now = Samples.now
        if (logged && food.entries.all.isEmpty()) {
            fun put(kind: String, amount: Double, hours: Double, label: String, p: Double? = null, c: Double? = null, f: Double? = null) = food.entries.change { it + com.wateen.shared.intake.IntakeEntry(kind, amount, now - hours * 3600, label, p, c, f, "$label$hours") }
            put("meal", 420.0, 5.0, "Omelette", 28.0, 30.0, 18.0); put("caffeine", 95.0, 4.5, "Coffee"); put("water", 500.0, 4.0, "Water"); put("meal", 650.0, 2.0, "Chicken kabsa", 38.0, 80.0, 19.0); put("caffeine", 125.0, 1.0, "Caffeine"); put("water", 750.0, 0.5, "Water")
            for ((d, k) in listOf(1 to 2210.0, 2 to 2540.0, 3 to 1890.0, 5 to 2300.0, 6 to 2050.0)) { put("meal", k * 0.55, d * 24.0 - 5, "Chicken kabsa", 52.0, 90.0, 24.0); put("meal", k * 0.45, d * 24.0 + 1, "Omelette", 44.0, 30.0, 18.0) }
            food.foods.change { it + com.wateen.shared.intake.SavedFood(com.wateen.shared.intake.FoodItem("Greek yogurt", null, "100 g", 97.0, 9.0, 4.0, 5.0, "6281", "Almarai"), now, 1) }
        }
        CompositionLocalProvider(LocalProfile provides Profile(name = "Sara", kcalGoal = 2370.0, proteinGoal = 120.0, carbsGoal = 313.0, fatGoal = 71.0), com.wateen.app.food.LocalFood provides food, com.wateen.app.ai.LocalAI provides ai, com.wateen.app.journal.LocalJournal provides journal, com.wateen.app.strength.LocalStrength provides lifting, com.wateen.app.labs.LocalLabs provides labs, com.wateen.app.lab.LocalLab provides room, com.wateen.app.cycle.LocalCycle provides cycle, LocalTab provides Tab(1)) { page() }
    }
    @Test @Config(qualifiers = "w402dp-h2100dp-320dpi") fun nutrition() = fed("nutrition", true) { com.wateen.app.food.NutritionPage(Samples.now) }
    @Test fun nutritionNew() = fed("nutrition-new") { com.wateen.app.food.NutritionPage(Samples.now) }
    @Test fun addFood() = fed("add-food", true) { com.wateen.app.food.AddFood({}) { _, _ -> } }
    private fun draft(serving: String) = com.wateen.shared.intake.Draft.of(com.wateen.shared.intake.FoodItem("Latte", "لاتيه", serving, 190.0, 12.0, 18.0, 7.0, arabicServing = null, caffeine = 75.0), arabic, Samples.now, true)
    @Test fun foodReview() = fed("food-review", true) { com.wateen.app.food.AddFood({}, draft("1 cup (240 ml)")) { _, _ -> } }
    @Test fun foodReview100() = fed("food-review100", true) { com.wateen.app.food.AddFood({}, draft("100 ml")) { _, _ -> } }
    @Test fun foodCaffeine() = fed("food-caffeine") { com.wateen.app.food.CustomCaffeineSample() }
    @Test fun foodScan() = fed("food-scan") { com.wateen.app.food.FoodWay("scan") }
    @Test fun foodDescribe() = fed("food-describe") { com.wateen.app.food.FoodWay("describe") }
    @Test fun foodPhoto() = fed("food-photo") { com.wateen.app.food.FoodWay("photo") }

    private val journal by lazy { com.wateen.app.journal.JournalLog(java.nio.file.Files.createTempDirectory("journal").toFile(), { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") }, { error(it) }, choices) }
    @Test fun journal() = fed("journal") { com.wateen.app.journal.JournalPage(Samples.now) }
    @Test @Config(qualifiers = "w402dp-h1900dp-320dpi") fun journalWhole() = fed("journal-whole") {
        fun a(yes: Boolean, h: Double? = null, n: Int? = null) = com.wateen.shared.journal.Answer(yes, h?.let { Samples.now + it * 3600 }, n)
        if (journal.days.all.isEmpty()) { val d = Samples.cal.startOfDay(Samples.now)
            journal.save(com.wateen.shared.journal.JournalEntry(d, mapOf("caffeine" to a(true, n = 2), "late-meal" to a(true, 10.0), "nap" to a(false)), "Long day"))
            journal.save(com.wateen.shared.journal.JournalEntry(Samples.cal.startOfDay(d, -2), com.wateen.shared.journal.Habit.defaults.associateWith { a(false) })) }
        com.wateen.app.journal.JournalPage(Samples.now)
    }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun journalStart() = fed("journal-start") { com.wateen.app.journal.JournalStart(Samples.now, {}, com.wateen.shared.journal.JournalPicks.of(com.wateen.shared.journal.About(27, region = "SA", month = 12, active = true))) {} }
    @Test fun journalMorning() = fed("journal-morning") { choices.turn("journal.picked", true); com.wateen.app.journal.JournalPage(Samples.now, morning = true) }
    @Test fun journalHabits() = fed("journal-habits") { com.wateen.app.journal.HabitPicker {} }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun insightLinks() = picture("home-links") { w ->
        val s = homeState(w)
        androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.padding(16.dp), androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
            CompositionLocalProvider(LocalChoices provides choices) { for (c in listOf(card("age-update", "Wateen Age update", "Your Wateen Age is ready to view. See which habits are moving it."), card("water-5", "Well hydrated", "You hit your water goal five days this week."), card("protein", "Protein target reached", "You reached %@ g of protein today, right on your goal.", "128"),
                card("journal", "Fill in your Journal", "A few taps a day show which habits move your recovery."), card("article", "Worth a read", "%@", "Sleep and health"))) InsightStack(s.copy(insights = listOf(c)), false, {}, androidx.compose.ui.Modifier) }
        }
    }

    private val lifting by lazy { com.wateen.app.strength.StrengthLog(java.nio.file.Files.createTempDirectory("lifting").toFile(), { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") }, { error(it) }, activities) }
    private fun lifted(name: String, w: Int, reps: Int, days: Int) = com.wateen.shared.strength.Session(name, Samples.now - days * 86400.0, listOf("Bench press", "Back squat", "Pull-up").mapIndexed { i, e -> com.wateen.shared.strength.Exercise(e, List(3) { com.wateen.shared.strength.LiftSet(if (i == 2) null else (w + i * 20).toDouble(), reps, true) }) }, 52.0)
    private fun trained() { if (lifting.sessions.all.isEmpty()) { for ((d, w) in listOf(47 to 50, 40 to 55, 26 to 55, 19 to 60, 12 to 65, 5 to 67, 1 to 70)) lifting.finish(lifted("Full body", w, 8, d)); lifting.save(com.wateen.shared.strength.Strength.workouts[0]) } }
    private fun strength(name: String, tab: Int, full: Boolean) = fed(name) { choices.turn(com.wateen.app.intro.IntroSet.ST.seen, true); if (full) trained(); com.wateen.app.strength.StrengthPage(Samples.now, null, tab) }
    @Test fun strengthNew() = strength("strength-new", 1, false)
    @Test fun strengthMine() = strength("strength-mine", 1, true)
    @Test @Config(qualifiers = "w402dp-h1300dp-320dpi") fun strengthProgress() = strength("strength-progress", 0, true)
    @Test fun strengthPlans() = strength("strength-plans", 2, false)
    @Test fun strengthPicker() = fed("strength-picker") { com.wateen.app.strength.ExercisePicker({}, listOf("Back squat", "Chest fly")) {} }
    @Test fun strengthBuilder() = fed("strength-builder") { com.wateen.app.strength.WorkoutBuilder(com.wateen.shared.strength.Strength.workouts[0]) {} }
    @Test fun strengthGenerate() = fed("strength-generate") { com.wateen.app.strength.GenerateSheet({}) {} }
    @Test fun strengthCount() = fed("strength-count") { com.wateen.app.strength.Countdown(true) {} }
    @Test fun strengthLive() = fed("strength-live") { val s = lifted("Workout", 60, 8, 0).let { it.copy(exercises = it.exercises.mapIndexed { i, e -> if (i == 0) e else e.copy(sets = e.sets.map { x -> x.copy(done = false) }) }) }; com.wateen.app.strength.SessionPage(s, 118, false, {}) {} }
    @Test fun strengthEmpty() = fed("strength-empty") { com.wateen.app.strength.SessionPage(com.wateen.shared.strength.Session("Workout", Samples.now, emptyList()), 92, false, {}) {} }
    @Test fun strengthSaved() = fed("strength-saved") { val s = lifted("Workout", 60, 8, 0); com.wateen.app.strength.WorkoutSaved(s, com.wateen.shared.strength.Strength.broken(emptyList(), s)) {} }

    private val aes = { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") }
    private val labs by lazy { com.wateen.app.pages.Kept(java.io.File(java.nio.file.Files.createTempDirectory("labs").toFile(), "labs.sealed"), com.wateen.shared.labs.LabReport.serializer(), aes, { error(it) }) }
    private val cycle by lazy { com.wateen.app.cycle.CycleLog(java.nio.file.Files.createTempDirectory("cycle").toFile(), aes) { error(it) } }
    private fun report(days: Int, d: Double) = com.wateen.shared.labs.LabReport(Samples.now - days * 86400.0, "Al Borg", listOf(com.wateen.shared.labs.LabMarker("Vitamin D (25-OH)", d, "ng/mL", 30.0, 100.0, "d$days"), com.wateen.shared.labs.LabMarker("Ferritin", 44.0, "ng/mL", 15.0, 150.0), com.wateen.shared.labs.LabMarker("LDL cholesterol", 138.0, "mg/dL", null, 130.0), com.wateen.shared.labs.LabMarker("TSH", 2.1, "mIU/L")))
    private fun lab(name: String, full: Boolean, page: @Composable () -> Unit) = fed(name) { if (full && labs.all.isEmpty()) labs.change { listOf(report(0, 34.5), report(120, 24.0), report(300, 18.2)) }; page() }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun labsNew() = lab("labs-new", false) { com.wateen.app.labs.LabResultsPage() }
    @Test @Config(qualifiers = "w402dp-h1700dp-320dpi") fun labsMine() = lab("labs-mine", true) { com.wateen.app.labs.LabResultsPage() }
    @Test fun labsMarkers() = lab("labs-markers", true) { com.wateen.app.labs.BiomarkersPage() }
    @Test fun labsMarkersNew() = lab("labs-markers-new", false) { com.wateen.app.labs.BiomarkersPage() }
    @Test fun labsMarkersFilter() = lab("labs-markers-filter", true) { com.wateen.app.labs.LabsSummary("vitamin", true) }
    @Test fun labsMarkersNone() = lab("labs-markers-none", true) { com.wateen.app.labs.LabsSummary("zzz") }
    @Test fun labsUntested() = lab("labs-untested", false) { com.wateen.app.labs.UntestedMarker("Cortisol") }
    @Test fun labsBefore() = lab("labs-before", true) { choices.newDesign = false; com.wateen.app.labs.LabResultsPage() }
    @Test fun labsMarker() = lab("labs-marker", true) { com.wateen.app.labs.MarkerPage("d0") }
    @Test fun labsAdd() = lab("labs-add", false) { com.wateen.app.labs.AddLab({}) }
    @Test fun labsReview() = lab("labs-review", false) { com.wateen.app.labs.AddLab({}, report(0, 18.2)) }
    private fun hers(name: String, full: Boolean, page: @Composable () -> Unit) = fed(name) {
        choices.turn(com.wateen.app.intro.IntroSet.HC.seen, true)
        if (full && cycle.starts.all.isEmpty()) { for (d in listOf(66, 38, 9)) cycle.add(Samples.now - d * 86400.0); for (d in listOf(9, 37)) for (s in listOf(com.wateen.app.cycle.Symptom.CRAMPS, com.wateen.app.cycle.Symptom.FATIGUE)) cycle.toggle(s, Samples.now - d * 86400.0); cycle.toggle(com.wateen.app.cycle.Symptom.CRAVINGS, Samples.now) }
        CompositionLocalProvider(LocalProfile provides Profile(name = "Sara", sex = "woman", cycle = true, cycleSetUp = full, cycleGoals = "symptoms,training", cycleSymptoms = "fatigue,cramps")) { page() }
    }
    @Test @Config(qualifiers = "w402dp-h1700dp-320dpi") fun cycleMine() = hers("cycle-mine", true) { com.wateen.app.cycle.CyclePage(Samples.now) }
    @Test fun cycleNew() = hers("cycle-new", false) { com.wateen.app.cycle.CyclePage(Samples.now) }
    @Test fun cycleLog() = hers("cycle-log", true) { com.wateen.app.cycle.PeriodSheet(Samples.now) {} }
    @Test fun cycleSettings() = hers("cycle-settings", true) { com.wateen.app.settings.HormonalPage() }
    private fun setup(step: com.wateen.app.cycle.CycleStep) = hers("cycle-setup-${step.ordinal}", step != com.wateen.app.cycle.CycleStep.SYMPTOMS) { com.wateen.app.cycle.HormonalPages(Samples.now, step) {} }
    @Test fun cycleSetup0() = setup(com.wateen.app.cycle.CycleStep.INTRO)
    @Test fun cycleSetup1() = setup(com.wateen.app.cycle.CycleStep.PRIVACY)
    @Test fun cycleSetup2() = setup(com.wateen.app.cycle.CycleStep.PREGNANT)
    @Test fun cycleSetup3() = setup(com.wateen.app.cycle.CycleStep.GOALS)
    @Test fun cycleSetup4() = setup(com.wateen.app.cycle.CycleStep.STORY)
    @Test fun cycleSetup5() = setup(com.wateen.app.cycle.CycleStep.CONTRACEPTION)
    @Test fun cycleSetup6() = setup(com.wateen.app.cycle.CycleStep.LAST_PERIOD)
    @Test fun cycleSetup7() = setup(com.wateen.app.cycle.CycleStep.LENGTH)
    @Test fun cycleSetup8() = setup(com.wateen.app.cycle.CycleStep.SYMPTOMS)

    private fun more(name: String, mode: String, full: Boolean, at: Moment = Samples.now) = fed(name, full) {
        choices.turn(com.wateen.app.intro.IntroSet.RA.seen, true); choices.turn(com.wateen.app.settings.TodaySection.TIMELINE.hide, !full); choices.turn(com.wateen.app.settings.TodaySection.RESPONSES.hide, false)
        val t = if (full) Samples.today else null; val w = LocalWords.current
        val found = if (full) food.entries.all.filter { it.kind != "water" }.mapIndexed { i, e -> e.date.t to com.wateen.shared.health.InstantResponse(e.date, 62.0, if (i % 2 == 0) 71.0 else 63.0, 48.0, 36.0, 40.0) }.toMap() else emptyMap()
        CompositionLocalProvider(LocalProfile provides Profile(name = "Sara", ramadan = mode)) { com.wateen.app.design.Page { androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.padding(16.dp)) {
            HomeMore(com.wateen.app.home.MoreData(t, at, if (full) 71 else null, full, found, com.wateen.app.home.Mine.none(w).look, choices.plan(at, emptyList(), food.doses))) } } }
    }
    @Test @Config(qualifiers = "w402dp-h1900dp-320dpi") fun moreFull() = more("more-full", "on", true)
    @Test fun moreNew() = more("more-new", "off", false)
    @Test fun moreFasting() = more("more-fasting", "on", false, Samples.cal.startOfDay(Samples.now) + 12 * 3600.0)
    @Test fun moreMenu() = fed("more-menu") { androidx.compose.foundation.layout.Box(androidx.compose.ui.Modifier.padding(start = 340.dp, top = 80.dp)) { androidx.compose.foundation.layout.Box(androidx.compose.ui.Modifier.then(androidx.compose.ui.Modifier.width(32.dp).height(32.dp))) { com.wateen.app.home.AddMenu {} } } }

    // Coach
    private val coachWeek = Samples.week(com.wateen.shared.ai.CoachNumber.entries.map { it.metric })
    /** A chat opened empty, then filled while its page is open, as when Coach has just answered. */
    private fun now(name: String, asked: String, thinking: Boolean = false) = told(name) {
        val chat = com.wateen.app.ai.LocalCoach.current.chat("now")
        com.wateen.app.ai.CoachPage(Samples.now, resume = "now")
        androidx.compose.runtime.LaunchedEffect(Unit) {
            fun set(what: String, type: Class<*>, value: Any) = chat.javaClass.getDeclaredMethod(what, type).run { isAccessible = true; invoke(chat, value) }
            set("setMessages", List::class.java, listOf(com.wateen.app.ai.Said(true, asked)) + if (thinking) emptyList() else listOf(com.wateen.app.ai.Said(false, (if (arabic) "ليلة قصيرة قليلًا. " else "A slightly short night. ") + answer)))
            if (thinking) set("setThinking", Boolean::class.javaPrimitiveType!!, true)
        }
    }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun coachAnswer() = now("coach-answer", if (arabic) "كيف كان نومي؟" else "How was my sleep?")
    @Test fun coachThinking() = now("coach-thinking", if (arabic) "كيف كان نومي؟" else "How was my sleep?", true)
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun coachStart() = told("coach-start", setup = remembered) { com.wateen.app.ai.CoachPage(Samples.now) }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun coachBefore() = told("coach-before", setup = chatted) { choices.newDesign = false; com.wateen.app.ai.CoachPage(Samples.now, resume = "one") }
    @Test fun panelBefore() = told("panel-before") {
        choices.newDesign = false; val desk = com.wateen.app.ai.LocalCoach.current
        androidx.compose.runtime.remember { desk.written(desk.openingKey(com.wateen.shared.ai.CoachOpening.PAGE, com.wateen.shared.ai.CoachPage.RECOVERY, null, Samples.today.day!!.label), answer) }
        com.wateen.app.ai.CoachPanel(com.wateen.app.ai.CoachAsk(com.wateen.shared.ai.CoachPage.RECOVERY), null, Samples.now) {}
    }
    private fun told(name: String, connected: Boolean = true, setup: (com.wateen.app.ai.CoachDesk) -> Unit = {}, page: @Composable () -> Unit) {
        if (connected) check(ai.connect(com.wateen.shared.ai.AIConfig(com.wateen.shared.ai.AIProvider.ANTHROPIC, "sk-test", "claude-sonnet-5-5")))
        val w = Words.load(RuntimeEnvironment.getApplication(), arabic)
        val desk = com.wateen.app.ai.CoachDesk(java.nio.file.Files.createTempDirectory("coach").toFile(), { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") }, { error(it) }, ai, choices, { w }, { emptyList() })
        setup(desk)
        fed(name) { CompositionLocalProvider(com.wateen.app.ai.LocalCoach provides desk, com.wateen.app.ai.LocalToday provides Samples.today, com.wateen.app.ai.LocalCoachWeek provides { coachWeek }) { page() } }
    }
    private val answer get() = if (arabic) "أمس نمت **6 ساعات و42 دقيقة** وتعافيك **45%**. هذا ضمن المعتاد لك.\n\n## ما يساعدك اليوم\n- امشِ 20 دقيقة بعد الغداء\n- آخر قهوة قبل **3:00 م**\n\nكيف تشعر الآن؟" else "You slept **6 h 42 min** and your recovery is **45%**. That is within your usual range.\n\n## What helps today\n- Walk 20 minutes after lunch\n- Last coffee before **3:00 PM**\n\nHow do you feel now?"
    private val remembered: (com.wateen.app.ai.CoachDesk) -> Unit = { d -> d.remember("Run a half marathon", "In spring, under two hours.", com.wateen.shared.ai.MemoryKind.GOAL); d.remember("Magnesium", "300 mg before bed", com.wateen.shared.ai.MemoryKind.SUPPLEMENT); d.remember("Works night shifts on Sundays") }
    private val chatted: (com.wateen.app.ai.CoachDesk) -> Unit = { d -> d.save("one", listOf(com.wateen.app.ai.Said(true, if (arabic) "كيف كان نومي؟" else "How was my sleep?"), com.wateen.app.ai.Said(false, answer))); d.save("two", listOf(com.wateen.app.ai.Said(true, if (arabic) "متى أوقف القهوة؟" else "When should I stop caffeine?"))) }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun coachNew() = told("coach-new") { com.wateen.app.ai.CoachPage(Samples.now) }
    @Test @Config(qualifiers = "w402dp-h1000dp-320dpi") fun coachOff() = told("coach-off", false) { com.wateen.app.ai.CoachPage(Samples.now) }
    @Test @Config(qualifiers = "w402dp-h1100dp-320dpi") fun coachChat() = told("coach-chat", setup = chatted) { com.wateen.app.ai.CoachPage(Samples.now, resume = "one") }
    @Test @Config(qualifiers = "w402dp-h1400dp-320dpi") fun memoryPage() = told("memory", setup = remembered) { com.wateen.app.ai.MemoryPage() }
    @Test fun memoryItem() { var id = ""; told("memory-item", setup = { remembered(it); id = it.memory.first().id }) { com.wateen.app.ai.MemoryItemPage(id) } }
    @Test fun memorySnapshot() = told("memory-snapshot", setup = remembered) { com.wateen.app.ai.SnapshotPage() }
    @Test fun chatsPage() = told("chats", setup = chatted) { com.wateen.app.ai.ChatsPage(Moment.now()) }
    private fun panel(name: String, opening: com.wateen.shared.ai.CoachOpening, connected: Boolean = true, text: String? = null) = told(name, connected) {
        val desk = com.wateen.app.ai.LocalCoach.current
        androidx.compose.runtime.remember { if (text != null) desk.written(desk.openingKey(opening, com.wateen.shared.ai.CoachPage.RECOVERY, null, Samples.today.day!!.label), text) }
        com.wateen.app.ai.CoachPanel(com.wateen.app.ai.CoachAsk(com.wateen.shared.ai.CoachPage.RECOVERY, opening = opening), null, Samples.now) {}
    }
    @Test fun panelPage() = panel("panel", com.wateen.shared.ai.CoachOpening.PAGE, text = answer + "\n[reply: ${if (arabic) "ما الذي رفعه؟" else "What moved it?"}]")
    @Test fun panelOff() = panel("panel-off", com.wateen.shared.ai.CoachOpening.PAGE, false)
    @Test fun panelOutlook() = panel("panel-outlook", com.wateen.shared.ai.CoachOpening.OUTLOOK, text = answer + "\n[commit: ${if (arabic) "النوم قبل 11:00 م" else "In bed by 11:00 PM"}]")
    @Test fun coachBar() = told("coach-bar", false) { com.wateen.app.ai.WithCoach(com.wateen.shared.ai.CoachPage.RECOVERY) { RecoveryPage(recovery) } }
    @Test fun coachKey() = told("coach-key", false) { com.wateen.app.ai.WithCoach(com.wateen.shared.ai.CoachPage.VITALS) { HeartZonesPage(56.0, 31, 191.0) } }
    @Test fun launch() = told("launch", false) { androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color.Black)) { for (t in listOf(0f, 0.4f, 0.55f, 0.75f, 1.08f, 1.4f, 1.55f, 3f)) androidx.compose.foundation.layout.Box(androidx.compose.ui.Modifier.weight(1f)) { LaunchMark { t } } } }
    @Test fun aiPage() = told("ai", false) { com.wateen.app.ai.AISettingsPage() }
    @Test fun aiConnected() = told("ai-connected") { com.wateen.app.ai.AISettingsPage() }
    @Test fun aiModels() = told("ai-models") { com.wateen.app.ai.ModelList(listOf(com.wateen.shared.ai.AIModelInfo("google/gemini-2.5-flash:free", "Gemini 2.5 Flash", true, true), com.wateen.shared.ai.AIModelInfo("acme/vision-7b:free", "Acme Vision 7B", true, true), com.wateen.shared.ai.AIModelInfo("x/paid", "Paid", false, true)), null, {}) {} }
    @Test fun setupAI() = told("setup-6", false) { com.wateen.app.setup.Setup(Profile("Sara", "woman"), BandState(), com.wateen.app.setup.SetupActions(), com.wateen.app.setup.SetupStep.AI) }

    // The Lab (LabView, PatternViews, ScoreboardView, ComparisonView, WhoopImportView).
    private val room by lazy {
        fun folder() = java.nio.file.Files.createTempDirectory("lab").toFile()
        com.wateen.app.lab.Lab(BandStore(folder(), { error(it) }, "1", aes), Kept(java.io.File(folder(), "x.sealed"), Experiment.serializer(), aes, { error(it) }))
    }
    private fun ago(d: Int) = Samples.cal.startOfDay(Samples.day, -d)
    private fun export() = com.wateen.shared.imports.WhoopImport((0 until 45).map { i -> com.wateen.shared.imports.WhoopDay(ago(i) - 3600.0, recovery = 60.0, hrv = 60.0, restingHR = 55.0, strain = 10.0, sleepOnset = ago(i) + 1800.0, wakeOnset = ago(i) + 27000.0, asleepMin = 400.0) }, emptyList(), 0)
    private fun boards(): List<com.wateen.shared.bakeoff.MetricBoard> {
        fun v(id: String, name: String, miss: Double, bias: Double) = com.wateen.shared.bakeoff.VersionScore(com.wateen.shared.bakeoff.MethodInfo(id, name, "1", "The mean of 5-minute windows over the whole night."), 12, miss, bias, null, 0.4, 4, miss + 0.6)
        return listOf(com.wateen.shared.bakeoff.BakeoffMetric.hrv, com.wateen.shared.bakeoff.BakeoffMetric.restingHR).map { m -> com.wateen.shared.bakeoff.MetricBoard(m, listOf(v("a", "Wateen", 3.2, 0.4), v("b", "Last deep sleep mean", 2.1, -1.2), v("c", "Whole night, mean", 4.4, 2.0), v("d", "Whole night, median", 5.0, 3.0)),
            (15 downTo 0).map { i -> val r = 55 + 9 * kotlin.math.sin(i * 1.1); com.wateen.shared.bakeoff.NightValues(ago(i), null, r, mapOf("a" to r + 3, "b" to r - 2, "c" to r + 4 * kotlin.math.cos(i * 1.0), "d" to r + 5)) }) }
    }
    private fun labTab(name: String, tab: Int, set: () -> Unit = {}) = fed(name) { androidx.compose.runtime.remember { choices.turn(com.wateen.app.intro.IntroSet.LB.seen, true); choices.newDesign = false; set() }
        CompositionLocalProvider(LocalTab provides Tab(3)) { com.wateen.app.lab.LabPage(com.wateen.app.lab.LabNumbers(Samples.nights, Samples.baseline, Samples.days.mapNotNull { it.recovery?.toDouble() }, "82.4 MB", "Whoop 5.0"), tab) } }
    /** The new design's Lab, with made-up numbers. */
    private fun closeOnes() = com.wateen.shared.bakeoff.CloseRule.limits.map { l -> val at = mapOf("recovery" to 62.0, "hrv" to 48.0, "restingHR" to 56.0, "respiratoryRate" to 15.4, "skinTemp" to 34.2, "sleepTime" to 402.0, "deepMin" to 84.0, "remMin" to 96.0, "lightMin" to 210.0, "strain" to 10.8, "calories" to 2380.0).getValue(l.metric.name)
        val off = mapOf("recovery" to 6.0, "hrv" to 2.0, "restingHR" to 0.6, "respiratoryRate" to 0.2, "skinTemp" to 0.1, "sleepTime" to 14.0, "deepMin" to 24.0, "remMin" to 14.0, "lightMin" to 18.0, "strain" to 0.9, "calories" to 190.0).getValue(l.metric.name)
        com.wateen.shared.bakeoff.CloseNumber(l.metric, (18 downTo 0).map { i -> val r = at + 4 * off * kotlin.math.sin(i * 1.3); com.wateen.shared.bakeoff.CloseDay(ago(i), r, r + if (i % 3 == 0) -off else off) }) }
    private fun affects() = listOf(Triple("Hard training day", "next night's HRV", 5.2), Triple("Late meal", "deep sleep", -18.0), Triple("Caffeine after 2 PM", "deep sleep", -14.0)).mapIndexed { i, (a, b, d) ->
        PatternResult("p$i", a, b, if (i == 0) "ms" else "min", listOf(PatternPoint(ago(1), 1.0, true)), 60 + d, 60.0, listOf(0.02, 0.004, 0.12)[i], 0.8, true) }
    private fun newRoom(name: String, close: List<com.wateen.shared.bakeoff.CloseNumber>?, affect: List<PatternResult>, trial: Boolean) = fed(name) {
        androidx.compose.runtime.remember { choices.newDesign = true; if (trial && room.experiments.all.isEmpty()) room.experiments.change { listOf(Experiment("e", "No caffeine after 2 PM", Experiment.Metric.HRV, Moment.now() - 6.2 * 86400.0)) } }
        CompositionLocalProvider(LocalTab provides Tab(3)) { com.wateen.app.lab.NewLab(com.wateen.app.lab.LabNumbers(Samples.nights, Samples.baseline, Samples.days.mapNotNull { it.recovery?.toDouble() }), {}, close, affect) } }
    @Test @Config(qualifiers = "w402dp-h1500dp-480dpi") fun labFresh() = newRoom("lab-fresh", closeOnes(), affects(), true)
    @Test @Config(qualifiers = "w402dp-h1300dp-320dpi") fun labFreshEmpty() = newRoom("lab-fresh-empty", null, emptyList(), false)
    @Test fun labClose() = fed("lab-close") { com.wateen.app.lab.ClosePage(closeOnes()) }
    @Test fun labCloseSleep() = fed("lab-close-sleep") { com.wateen.app.lab.ClosePage(closeOnes(), com.wateen.shared.bakeoff.BakeoffMetric.Group.SLEEP) }
    @Test fun labCloseWork() = fed("lab-close-work") { room.boards = boards(); com.wateen.app.lab.ClosePage(closeOnes(), com.wateen.shared.bakeoff.BakeoffMetric.Group.WORKOUTS) }
    @Test fun labRule() = fed("lab-rule") { com.wateen.app.lab.CloseRulePage() }
    @Test fun labMethods() = fed("lab-methods") { room.boards = boards(); com.wateen.app.lab.MethodsPage() }
    @Test fun roomTrends() = labTab("lab-trends", 0)
    @Test fun roomPatterns() = labTab("lab-patterns", 1) { if (room.experiments.all.isEmpty()) room.experiments.change { listOf(Experiment("e", "Evening walk", Experiment.Metric.RESTING_HR, Moment.now() - 4 * 86400.0)) } }
    @Test fun roomScores() = labTab("lab-scores", 3) { room.boards = boards() }
    @Test fun roomData() = labTab("lab-data", 4)
    @Test fun roomPattern() = fed("lab-pattern") { InnerPage("Behavior insights") { com.wateen.app.lab.PatternsSection(listOf(PatternResult("late-meal-deep", "Late meal", "deep sleep", "min", (0 until 22).map { PatternPoint(ago(it), 70 + 14 * kotlin.math.sin(it * 1.7) - if (it % 3 == 0) 18 else 0, it % 3 == 0) }, 55.0, 71.0, 0.004, 0.86, true))) } }
    @Test @Config(qualifiers = "w402dp-h1700dp-320dpi") fun roomBoard() = fed("lab-board") { room.boards = boards(); com.wateen.app.lab.BoardPage("hrv") }
    @Test fun roomCompare() = fed("lab-compare") { fun c(r: Double, h: Double, b: Double, s: Double, t: Double) = com.wateen.shared.imports.CompareValues(r, h, b, s, t)
        com.wateen.app.lab.ComparePage((0..8).map { com.wateen.shared.imports.CompareRow(ago(it), c(42.0 + 5 * it, 45.0 + it, 54.0 - it % 3, 6.27, 16.0 - it), c(43.0 + 4 * it, 40.0 + it, 57.0 - it % 4, 7.2, 11.4 - it % 5)) }) }
    @Test fun roomExperiment() = fed("lab-experiment") { com.wateen.app.lab.NewExperiment({}) {} }
    @Test fun roomShot() = fed("lab-shot") { val t = ago(0) + 1800.0; com.wateen.app.lab.ScreenshotImport({}, listOf(SleepStage.LIGHT, SleepStage.DEEP, SleepStage.REM).mapIndexed { i, s -> com.wateen.shared.bakeoff.StageSegment(s, t + i * 3600.0, t + (i + 1) * 3600.0) }) {} }
    @Test fun roomImport() = fed("lab-import") { choices.turn(com.wateen.app.intro.IntroSet.IX.seen, true); com.wateen.app.lab.WhoopImportPage() }
    @Test fun roomImported() = fed("lab-imported") { androidx.compose.runtime.remember { room.take(export()) }; com.wateen.app.lab.WhoopImportPage() }
    @Test fun roomSetup() = fed("setup-whoop") { Setup(Profile("Sara", "woman"), BandState(), SetupActions(), SetupStep.WHOOP) }
    @Test fun roomIntegrations() = fed("settings-integrations") { SettingsOf("integrations") }
    @Test fun roomBackup() = set("settings-backup") { com.wateen.app.settings.BackupPage(java.io.File("Wateen-backup-2026-12-23.zip")) }
    private fun link(address: String) = com.wateen.app.claude.Connector(keyed, choices, ::claude) { _, _, _, _ -> 200 }.also { it.server = address }
    private val keyed by lazy { com.wateen.app.ai.AIStore(java.nio.file.Files.createTempDirectory("ai").toFile(), choices, { error(it) }, aes).also { it.keep("claude-connector", "p3Vn0Zq7rT1xL9sW5bK2mD8fH4gJ6cY0aE3uQ7iO1zR") } }
    private fun claude() = com.wateen.app.claude.ClaudeExport(emptyList(), emptyList(), null, emptyList(), emptyList(), emptyList(), emptyList(), emptyList(), Profile("Sara", "woman"), 8.0, "1.0", arabic)
    @Test fun roomClaude() = fed("settings-claude") { CompositionLocalProvider(com.wateen.app.claude.LocalConnector provides link("")) { com.wateen.app.claude.ClaudePage(::claude) } }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun roomConnector() = fed("settings-connector") { CompositionLocalProvider(com.wateen.app.claude.LocalConnector provides link("https://wateen.sara.workers.dev")) { com.wateen.app.claude.ConnectorPage() } }
    @Test fun roomHealth() = fed("settings-health") { com.wateen.app.health.HealthPage(com.wateen.app.health.HealthLink.State.CONNECTED) }
    @Test fun roomHealthOff() = fed("settings-health-off") { com.wateen.app.health.HealthPage(com.wateen.app.health.HealthLink.State.OFF) }
    @Test fun roomHealthMissing() = fed("settings-health-missing") { com.wateen.app.health.HealthPage(com.wateen.app.health.HealthLink.State.NOT_INSTALLED) }
    @Test fun roomApple() = fed("apple-import") { com.wateen.app.lab.AppleImportPage() }
    @Test fun roomAppleDone() = fed("apple-imported") { androidx.compose.runtime.remember { room.take(com.wateen.shared.imports.HealthExport(Samples.nights, (0 until 900).map { com.wateen.shared.imports.HealthExportDay(ago(it), steps = 5000.0) }, 9)) }; com.wateen.app.lab.AppleImportPage() }
    @Test fun setupHealth() = setup("setup-3", SetupStep.HEALTH)

    // Home-screen widgets (WidgetFaces.swift), in the order of the iPhone's gallery page.
    private fun widgets(name: String, vararg rows: List<(android.content.Context, Words, Int, Int) -> android.widget.RemoteViews>) = picture(name) {
        val words = LocalWords.current; val context = androidx.compose.ui.platform.LocalContext.current
        androidx.compose.foundation.layout.Column(androidx.compose.ui.Modifier.background(androidx.compose.ui.graphics.Color(0xFF595959)).padding(horizontal = 24.dp, vertical = 20.dp), androidx.compose.foundation.layout.Arrangement.spacedBy(14.dp)) {
            for (row in rows) androidx.compose.foundation.layout.Row(horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(14.dp)) { for (v in row) { val wide = if (row.size == 1) 354 else 170
                androidx.compose.ui.viewinterop.AndroidView({ c -> android.widget.FrameLayout(c).also { f -> f.addView(v(context, words, wide, 170).apply(context, f)) } }, androidx.compose.ui.Modifier.width(wide.dp).height(170.dp)) } }
        }
    }
    private val best = com.wateen.app.widget.Scores(true, true, 87, 82, 15.6, 54.0, 2300.0, 30, 80, 15.2..17.6, 25.6, -5.5)
    private val worse = com.wateen.app.widget.Scores(true, true, 48, 64, 6.1, 41.0, 980.0, 4, 15, 9.2..12.4, 34.2, 2.2)
    private val none = com.wateen.app.widget.Scores(false, false)
    private fun look(l: com.wateen.app.widget.Look, s: com.wateen.app.widget.Scores) = { c: android.content.Context, w: Words, x: Int, y: Int -> com.wateen.app.widget.Widgets.face(c, w, l, s, x, y) }
    private fun food(kcal: Double, p: Profile) = { c: android.content.Context, w: Words, x: Int, y: Int -> com.wateen.app.widget.Widgets.fuel(c, w, eaten(kcal), p, 5.0, Samples.now, x, y) }
    private fun eaten(kcal: Double) = listOf(com.wateen.shared.intake.IntakeEntry("meal", kcal, Samples.now, "Kabsa", 62.0), com.wateen.shared.intake.IntakeEntry("water", 1250.0, Samples.now, "Water"), com.wateen.shared.intake.IntakeEntry("caffeine", 95.0, Samples.now, "Coffee"))
    @Test @Config(qualifiers = "w402dp-h1700dp-320dpi") fun widgetFaces() = com.wateen.app.widget.Look.entries.let { (over, sleep, recovery, strain, rings) -> val age = com.wateen.app.widget.Look.AGE
        widgets("widgets", listOf(look(over, best), look(sleep, best)), listOf(look(recovery, best), look(strain, best)), listOf(look(over, best)), listOf(look(rings, best)), listOf(look(age, best), look(age, worse)),
            listOf(look(recovery, worse), look(over, none)), listOf(look(rings, none)), listOf(food(1240.0, Profile("Sara", "woman")), look(age, none)), listOf(food(1240.0, Profile("Sara", "woman")))) }
    @Test @Config(qualifiers = "w402dp-h500dp-320dpi") fun widgetFood() = widgets("widget-food", listOf(food(3000.0, Profile("Sara", "woman")), food(0.0, Profile("Sara", "woman"))), listOf(food(3000.0, Profile("Sara", "woman", ramadan = "on"))))
    /** Today's numbers reach the widgets; yesterday's don't. */
    @Test fun widgetScores() {
        val t = Samples.today; val s = com.wateen.app.widget.Widgets.scores(t, t.at, 61, { null }, null)
        org.junit.Assert.assertTrue(s.today); org.junit.Assert.assertEquals(t.recovery?.score, s.recovery); org.junit.Assert.assertEquals(t.sleepPercent, s.sleep); org.junit.Assert.assertEquals(61, s.battery)
        org.junit.Assert.assertEquals(com.wateen.app.widget.Scores(false), com.wateen.app.widget.Widgets.scores(t, t.at + 86400.0 * 2, 61, { null }, null)); org.junit.Assert.assertFalse(com.wateen.app.widget.Widgets.scores(null, t.at, 61, { null }, null).ever)
    }
    @Test fun aboutDemo() = fed("settings-about-demo") { CompositionLocalProvider(com.wateen.app.demo.LocalDemo provides com.wateen.app.demo.Demo(true)) { com.wateen.app.settings.AboutPage() } }
    @Test @Config(qualifiers = "w402dp-h1500dp-320dpi") fun stressSettings() = fed("stress-settings") { androidx.compose.runtime.remember { choices.howHidden = true }; com.wateen.app.pages.StressSettings {} }
}
