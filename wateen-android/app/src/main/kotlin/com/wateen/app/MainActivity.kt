package com.wateen.app

import com.wateen.shared.intake.on
import com.wateen.shared.intake.water
import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import com.wateen.app.age.LocalAge
import com.wateen.app.alarm.AlarmTools
import com.wateen.app.alarm.LocalAlarm
import com.wateen.app.alarm.WakeActivity
import com.wateen.shared.band.Note
import com.wateen.shared.age.Healthspan
import androidx.compose.runtime.setValue
import com.wateen.app.ai.*
import com.wateen.shared.ai.CoachOpening
import com.wateen.shared.ai.CoachPage
import com.wateen.app.band.BandRadio
import com.wateen.app.band.BandService
import com.wateen.app.band.BandState
import com.wateen.app.band.Phase
import com.wateen.app.design.WateenTheme
import com.wateen.app.design.Words
import com.wateen.app.profile.*
import com.wateen.app.home.seenThrough
import com.wateen.app.home.*
import com.wateen.app.settings.*
import com.wateen.app.setup.Setup
import com.wateen.app.design.Icon
import com.wateen.app.design.shortTime
import com.wateen.app.design.bothDates
import com.wateen.app.lab.LabPageOf
import com.wateen.app.lab.labPages
import com.wateen.app.pages.*
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.drop
import com.wateen.app.setup.SetupActions
import com.wateen.shared.band.Coverage
import com.wateen.shared.band.SyncStatus
import com.wateen.app.design.timeText
import com.wateen.shared.health.InsightCard
import com.wateen.shared.health.PastDay
import com.wateen.shared.health.Streak
import com.wateen.shared.health.Today
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : ComponentActivity() {
    private val wateen get() = application as WateenApp
    private var allowed: (() -> Unit)? = null
    private val pickPhoto = registerForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> if (uri != null) saving.launch { wateen.photo.set(this@MainActivity, uri) } }
    private val permission = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { allowed?.invoke(); allowed = null }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        wateen.restored?.let { wateen.restored = null; android.widget.Toast.makeText(this, wateen.words.let { w -> w.tr("Restored the backup from %@.", com.wateen.app.design.dayMonthYear(it, w.arabic) + ", " + com.wateen.app.design.timeText(it, w.arabic)) }, android.widget.Toast.LENGTH_LONG).show() }
        setContent {
            var words by remember { mutableStateOf(wateen.words) }
            LaunchedEffect(words) { withContext(Dispatchers.Default) { com.wateen.app.widget.Widgets.iconMenu(this@MainActivity, words); com.wateen.app.widget.Widgets.update(wateen) } }
            val dark = when (wateen.choices.appearance) { "light" -> false; "dark" -> true; else -> isSystemInDarkTheme() }
            // The clock and battery at the top follow the app's own look, not the phone's.
            LaunchedEffect(dark) { val bar = if (dark) SystemBarStyle.dark(android.graphics.Color.TRANSPARENT) else SystemBarStyle.light(android.graphics.Color.TRANSPARENT, android.graphics.Color.TRANSPARENT); enableEdgeToEdge(bar, bar) }
            WateenTheme(words, dark) { App(words) { words = wateen.words } }
        }
        if (savedInstanceState == null) { wateen.band.resume(); turnTo(intent) }
    }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); turnTo(intent) }
    /** The page a notification opens. */
    private var wanted by mutableStateOf<String?>(null)
    private fun turnTo(i: Intent?) { i?.action?.takeIf { it.startsWith("page/") }?.let { wanted = it.removePrefix("page/") }
        // Health Connect's "privacy policy" link.
        if (i?.action == "androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE" || i?.action == Intent.ACTION_VIEW_PERMISSION_USAGE) wanted = "settings/privacy" }

    override fun onStart() {
        super.onStart(); wateen.band.check(); wateen.insights.active = true
        phoneAlarm = wateen.waker.schedule()
        wateen.connector.syncIfDue()
        // An alarm still ringing comes back on top.
        if (wateen.waker.ring.value?.practice == false) { wateen.waker.carryOn(); startActivity(Intent(this, WakeActivity::class.java)) }
    }
    override fun onStop() { super.onStop(); wateen.insights.active = false; keepProfile(); wateen.connector.syncIfDue(); com.wateen.app.widget.Widgets.update(wateen); wateen.waker.schedule() }

    private var phoneAlarm by mutableStateOf<Note?>(null)
    private var bandAlarm by mutableStateOf<Note?>(null)
    /** Follows every choice the alarm depends on, once the taps settle. */
    @Composable
    private fun alarmTools(nights: Int, listenOnly: Boolean): AlarmTools {
        val c = wateen.choices; val waker = wateen.waker
        LaunchedEffect(Unit) {
            snapshotFlow { listOf(c.alarmOn, c.alarmMinutes, c.alarmDays, c.alarmStrength, c.alarmMode, c.phoneAlarmOn, c.breathCheck, c.wakeSchedule, c.sleepGoal, c.sleepNeed, c.usualWake, c.windDown, c.on(Notice.STRESS_EVENING)) }
                .drop(1).collectLatest { delay(400); phoneAlarm = waker.schedule(); bandAlarm = waker.setBand() }
        }
        val blocked = c.phoneAlarmOn && phoneAlarm?.key?.startsWith("Allow") == true
        return AlarmTools(bandAlarm, phoneAlarm.takeIf { c.phoneAlarmOn }, waker::test, waker::stopBuzz, waker::practise, nights, listenOnly, wateen.memory.buzzWhileListening, ::askNotices, if (blocked) ::openAlarmSettings else null)
    }
    private fun askNotices(then: () -> Unit = {}) {
        val word = "android.permission.POST_NOTIFICATIONS"
        if (android.os.Build.VERSION.SDK_INT < 33 || checkSelfPermission(word) == android.content.pm.PackageManager.PERMISSION_GRANTED) return then()
        allowed = { phoneAlarm = wateen.waker.schedule(); then() }
        permission.launch(arrayOf(word))
    }
    private fun openAlarmSettings() {
        val mine = Uri.parse("package:$packageName"); val sdk = android.os.Build.VERSION.SDK_INT
        val notices = getSystemService(android.app.NotificationManager::class.java)
        val page = when {
            sdk in 31..32 && !getSystemService(android.app.AlarmManager::class.java).canScheduleExactAlarms() -> Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, mine)
            sdk >= 34 && notices.areNotificationsEnabled() -> Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, mine)
            else -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        }
        runCatching { startActivity(page) }
    }

    /** Setup's answers while it is open; saved at each step and when the app is left. */
    private var draft by mutableStateOf<Profile?>(null)
    private val saving = CoroutineScope(SupervisorJob() + Dispatchers.IO.limitedParallelism(1))
    private fun keepProfile(then: (Boolean) -> Unit = {}) { draft?.let { p -> saving.launch { val saved = wateen.profiles.save(p); withContext(Dispatchers.Main) { then(saved) } } } }

    @Composable
    private fun SetupPages(state: BandState, reword: () -> Unit, done: () -> Unit) {
        val memory = wateen.memory
        LaunchedEffect(Unit) { if (draft == null) draft = withContext(Dispatchers.IO) { wateen.profiles.read() } }
        CompositionLocalProvider(LocalAI provides wateen.ai, com.wateen.app.lab.LocalLab provides wateen.lab, com.wateen.app.health.LocalHealth provides wateen.health) { Setup(draft ?: return@CompositionLocalProvider, state, SetupActions(
            change = { draft = it },
            keep = { keepProfile() },
            // If the answers couldn't be saved, setup comes back at the next start.
            finish = { keepProfile { saved -> if (saved) memory.onboarded = true; wateen.insights.refresh() }; done() },
            arabic = { memory.language = if (it) "arabic" else "english"; reword() },
            arabicDigits = { memory.arabicDigits = it; reword() },
            search = { withPermission(wateen.band::search) }, stopSearch = wateen.band::stopSearch, pair = wateen.band::pair,
        )) }
    }

    @Composable
    private fun App(words: Words, reword: () -> Unit) {
        val band = wateen.band
        val state by band.current.collectAsState()
        var setup by rememberSaveable { mutableStateOf(!wateen.memory.onboarded) }
        LaunchedEffect(state.savedId, setup) {
            BandService.update(this@MainActivity)
            if (state.savedId != null && !setup) askToKeepRunning()
        }
        if (setup) return SetupPages(state, reword) { wateen.opened = true; setup = false }
        val now = everyMinute()
        val today by wateen.insights.today.collectAsState()
        // Left open: worked out again at least every 10 minutes.
        LaunchedEffect(now) { if (today.let { it == null || now.since(it.at) > 600 }) wateen.insights.refresh() }
        // The last numbers, while today is worked out again.
        LaunchedEffect(Unit) { withContext(Dispatchers.IO) { wateen.insights.open(Moment.now()) } }
        // Once each time the app is started, and never over a page a notification opens.
        if (wanted != null) wateen.opened = true
        var covered by remember { mutableStateOf(!wateen.opened) }
        androidx.compose.foundation.layout.Box { Tabs(words, state, today, now, reword, covered && !wateen.opened) { p -> draft = p; wateen.memory.onboarded = false; setup = true }
            if (covered) LaunchCover(today != null) { wateen.opened = true; covered = false } }
    }

    @Composable
    private fun DevicePage(words: Words, state: BandState, leave: () -> Unit) {
        val band = wateen.band
        var name by remember { mutableStateOf(wateen.memory.bandName) }
        var asked by remember { mutableStateOf(wateen.memory.membershipAsked) }
        var changes by remember { mutableIntStateOf(0) }
        var night by remember { mutableStateOf<Coverage?>(null) }
        var bytes by remember { mutableStateOf(0L) }
        var owner by remember { mutableStateOf<String?>(null) }
        LaunchedEffect(state.band.lastSync, state.band.sync is SyncStatus.Syncing, changes) {
            withContext(Dispatchers.IO) {
                val now = Moment.now()
                night = Coverage(wateen.store.records(now - 86400.0, now), now - 86400.0, now)
                bytes = wateen.store.bytes
                owner = wateen.profiles.read().name.substringBefore(' ').ifEmpty { null }
            }
        }
        androidx.compose.runtime.DisposableEffect(Unit) { onDispose { band.stopSearch() } }
        DeviceSettings(DeviceInfo(state, name, !asked, if (bytes == 0L) "" else words.tr("Using %@.", size(bytes, words.arabic)), night, owner), DeviceActions(
            close = leave,
            search = { withPermission(band::search) },
            pair = band::pair,
            connect = { withPermission(band::resume) },
            disconnect = band::disconnect,
            sync = band::sync,
            listenOnly = band::listenOnly,
            forget = band::forget,
            erase = { Thread { wateen.insights.eraseAll(); runOnUiThread { changes++ } }.start() },
            rename = { name = it.ifEmpty { null }; wateen.memory.bandName = name },
            shareLog = { startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, wateen.log.text().takeLast(60_000)), null)) },
            answerMembership = { band.listenOnly(it); wateen.memory.membershipAsked = true; asked = true },
        ))
    }

    /** Home with the pages that open over it. */
    @Composable
    private fun Tabs(words: Words, state: BandState, today: Today?, now: Moment, reword: () -> Unit, covered: Boolean, setupAgain: (Profile) -> Unit) {
        val stack = rememberStack()
        var profile by remember { mutableStateOf(draft ?: Profile()) }
        val openBand = { stack.go("device") }
        fun edit(p: Profile) {
            profile = p
            // Setup's answers are saved again when the app is left: they must be the same.
            if (draft != null) draft = p
            saving.launch { wateen.profiles.save(p) }
        }
        LaunchedEffect(Unit) { snapshotFlow { profile }.drop(1).collectLatest { delay(700); wateen.insights.refresh() } }
        var customizing by remember { mutableStateOf(false) }
        var buzzes by remember { mutableStateOf(wateen.memory.buzzWhileListening) }
        val version = remember { packageManager.getPackageInfo(packageName, 0).let { it.versionName.orEmpty() to "${androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(it)}" } }
        val tools = remember(words, profile) { SettingsTools(::edit, { setupAgain(profile) }, { wateen.memory.language = if (it) "arabic" else "english"; reword() }, { wateen.memory.arabicDigits = it; reword() }, { askNotices() }, ::setIcon,
            { withContext(Dispatchers.IO) { exportFiles(this@MainActivity, wateen) } }, { shareFile(this@MainActivity, it, if (it.extension == "zip") "application/zip" else "text/csv") },
            { raw -> withContext(Dispatchers.IO) { wateen.realStore.flushRaw(); val now = Moment.now(); wateen.backup.export(java.time.LocalDate.now().toString(), version.first, now, raw, wateen.choices.saved) } }, ::restore, wateen::claudeExport, version.first, version.second) }
        var eating by rememberSaveable { mutableStateOf<String?>(null) }
        var adding by remember { mutableStateOf(false) }
        val choices = wateen.choices
        LaunchedEffect(Unit) { withContext(Dispatchers.IO) { if (draft == null) profile = wateen.profiles.read(); wateen.activities.manual.load(); wateen.activities.names.load(); wateen.photo.load(); wateen.food.entries.load(); wateen.food.foods.load(); wateen.journal.days.load(); wateen.journal.custom.load(); wateen.strength.templates.load(); wateen.strength.sessions.load(); wateen.labs.load(); wateen.cycle.load(); wateen.coach.load(); com.wateen.app.food.library(this@MainActivity) } }
        // A new sleep need or heart-rate setting changes today's numbers.
        LaunchedEffect(Unit) { snapshotFlow { Triple(choices.sleepNeed, choices.maxHR, choices.zoneBounds) }.drop(1).collectLatest { delay(500); wateen.insights.refresh() } }
        LaunchedEffect(state.band.lastSync) { wateen.reader.forget() }
        // A workout still being recorded comes back when the app is opened again.
        LaunchedEffect(Unit) { wateen.health.look(); if (wateen.live.started != null) stack.go("live") }
        var tab by rememberSaveable { mutableIntStateOf(0) }
        // A widget opens a tab ("tab1"), a notification a page.
        LaunchedEffect(wanted) { wanted?.let { w -> if (w.startsWith("tab")) { stack.close(); tab = w.drop(3).toIntOrNull() ?: 0 } else if (w.isNotEmpty()) stack.go(w); wanted = null } }
        val tabs = rememberSaveableStateHolder()
        // Wateen Age is only worked out when something shows it.
        var age by remember { mutableStateOf<Healthspan?>(null) }
        var ageChanges by remember { mutableIntStateOf(0) }
        LaunchedEffect(tab == 2 || stack.pages.any { it in agePages }, today?.at, ageChanges, choices.leanMass, profile) { if (today != null && (tab == 2 || agePages.any { it in stack.pages })) age = wateen.reader.healthspan(profile, Moment.now()) }
        // Once more for the achievements, after the first numbers are on screen.
        LaunchedEffect(today != null) { if (today != null && age == null) { delay(3000); if (age == null) age = wateen.reader.healthspan(profile, Moment.now()) } }
        val types = activityTypes()
        LaunchedEffect(today?.at, age, choices.breathSessions, choices.sleepNeed, wateen.activities.manual.all, wateen.activities.names.all, wateen.journal.days.all) { if (today != null) wateen.medals.refresh(age?.age, types, Moment.now()) }
        var sharing by remember { mutableStateOf<com.wateen.shared.health.Badge?>(null) }
        BadgeShare(sharing) { sharing = null }
        val receiving = state.band.bpm != null || state.band.sync is SyncStatus.Syncing
        BackHandler(tab != 0 && stack.pages.isEmpty()) { tab = 0 }
        var asked by remember { mutableStateOf<Pair<CoachAsk, PastDay?>?>(null) }
        val asking = rememberCoroutineScope()
        val ask: (CoachAsk) -> Unit = { a -> asking.launch { asked = a to a.day?.let { d -> withContext(Dispatchers.Default) { wateen.insights.past(d, Moment.now()) } } } }
        val coachPage = when (tab) { 1 -> CoachPage.NUTRITION; 2 -> CoachPage.HEALTH; else -> CoachPage.TODAY }
        val ai = wateen.ai
        CompositionLocalProvider(com.wateen.app.intro.LocalIntros provides !covered, LocalChoices provides choices, LocalSettings provides tools, LocalBandAlerts provides wateen.alerts, LocalListening provides Listening(state.band.listenOnly, buzzes) { buzzes = it; wateen.memory.buzzWhileListening = it }, LocalProfile provides profile, LocalActivities provides wateen.activities, LocalPastStrain provides wateen.reader::strainOf,
            LocalCoach provides wateen.coach, com.wateen.app.ai.LocalCoachWeek provides { wateen.reader.coachWeek(Moment.now()) }, LocalAskCoach provides ask, LocalToday provides today, com.wateen.app.settings.LocalAIName provides (if (ai.connected) words.tr(ai.provider.title) else null),
            LocalAge provides age, com.wateen.app.demo.LocalDemo provides com.wateen.app.demo.Demo(wateen.demo, ::turnDemo), LocalMedals provides wateen.medals.all, LocalShareBadge provides { sharing = it }, LocalShareText provides ::shareText, LocalPhoto provides wateen.photo, com.wateen.app.food.LocalFood provides wateen.food, com.wateen.app.health.LocalHealth provides wateen.health, com.wateen.app.claude.LocalConnector provides wateen.connector, com.wateen.app.home.LocalFast provides wateen.fastNotice, com.wateen.app.labs.LocalLabs provides wateen.labs, com.wateen.app.lab.LocalLab provides wateen.lab, com.wateen.app.cycle.LocalCycle provides wateen.cycle, com.wateen.app.strength.LocalStrength provides wateen.strength, com.wateen.app.journal.LocalJournal provides wateen.journal, com.wateen.app.ai.LocalAI provides wateen.ai, LocalPickPhoto provides { pickPhoto.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }, LocalReceiving provides receiving, LocalAlarm provides alarmTools(today?.nights?.size ?: 0, state.band.listenOnly), LocalRemind provides { on -> if (on) askNotices { choices.windDown = wateen.noticesOn() } else choices.windDown = false }, LocalTab provides Tab(tab, { ask(CoachAsk(coachPage)) }) { if (it in 0..3) tab = it }) {
            androidx.compose.foundation.layout.Box { Paged(stack, { tabs.SaveableStateProvider(tab) { when (tab) {
                1 -> { com.wateen.app.food.NutritionPage(now) }
                2 -> { HealthTab(today, state, now, remember(today) { today?.let { wateen.reader.stress(it) } }); com.wateen.app.intro.FeatureIntro(com.wateen.app.intro.IntroSet.HE) }
                3 -> { com.wateen.app.lab.LabPage(labNumbers(words, state, today)); com.wateen.app.intro.FeatureIntro(com.wateen.app.intro.IntroSet.LB) }
                else -> HomeTab(words, state, today, now, covered, age != null && stack.pages.isEmpty() && !adding && !customizing && eating == null && asked == null, asked == null, openBand) { if (it == "add" || it == "addActivity") adding = true else if (it == "meal" || it == "caffeine") eating = it else if (it == "dashboard") customizing = true else stack.go(it) }
            } } }) { route ->
                val t = today
                if (route == "device") DevicePage(words, state) { stack.go("") }
                else if (route.substringBefore('/') in coachPages && t == null) CoachPageOf(route, now)
                else if (route == "labData") com.wateen.app.lab.LabDataPage(labNumbers(words, state, today))
                else if (route.substringBefore('/') in labPages) LabPageOf(route)
                else if (route.substringBefore('/') == "settings") SettingsOf(route.substringAfter('/', ""))
                else if (t == null) InnerPage("") {}
                else PageOf(route, wateen.reader, t, now, remember(t, now) { wateen.insights.person(now) }, wateen.live, state.band.bpm, ::askPlace, report = { saving.launch { shareReport(this@MainActivity, words, t, wateen.reader.trends(t)) } }, ageAgain = { ageChanges++ }, share = {
                    saving.launch { shareSleep(this@MainActivity, words, t, wateen.store) }
                })
            }
            asked?.let { (a, past) -> CompositionLocalProvider(com.wateen.app.ai.LocalLeave provides { asked = null; stack.go(it) }) { CoachPanel(a, past, now) { asked = null } } } }
            when (eating) {
                "meal" -> com.wateen.app.pages.FullSheet { com.wateen.app.food.AddFood({ eating = null }) { d, save -> eating = null; wateen.food.log(d, save) } }
                "caffeine" -> com.wateen.app.pages.FullSheet { com.wateen.app.food.CustomCaffeine({ eating = null }) { mg, at -> eating = null; wateen.food.caffeine(mg, "Caffeine", at) } }
            }
            if (customizing) CustomizeDashboard { customizing = false }
            if (adding) AddActivity({ wateen.activities.manual.change { all -> all + it } }) { adding = false }
        }
    }

    /** Gets a backup ready, then starts the app again so it takes the old data's place. */
    private suspend fun restore(from: android.net.Uri): String? {
        try { withContext(Dispatchers.IO) { wateen.backup.prepare(contentResolver.openInputStream(from) ?: throw java.io.IOException("can't open"), wateen.choices.types) } }
        catch (e: kotlinx.coroutines.CancellationException) { throw e }
        catch (_: com.wateen.app.backup.Backup.NotBackup) { return "That isn't a Wateen backup." }
        catch (_: com.wateen.app.backup.Backup.Newer) { return "This backup is from a newer Wateen. Install the latest build first." }
        catch (e: Exception) { wateen.log.add("the backup couldn't be read: ${e.javaClass.simpleName}"); return "The backup couldn't be read, or there isn't enough space. Nothing was changed." }
        startAgain()
        return null
    }
    private fun startAgain() {
        startActivity(android.content.Intent.makeRestartActivityTask(android.content.ComponentName(this, MainActivity::class.java)))
        Runtime.getRuntime().exit(0)
    }

    /** Demo mode on or off. The switch is saved only once the made-up days are complete. */
    private suspend fun turnDemo(on: Boolean) {
        val key = com.wateen.app.demo.DemoMode.KEY; val now = Moment.now()
        val done = withContext(Dispatchers.Default) {
            try {
                if (!on) wateen.choices.turn(key, false)
                com.wateen.app.demo.DemoMode.erase(filesDir)
                if (on) { com.wateen.app.demo.DemoMode.fill(wateen.demoStore(), wateen.profiles.read().person(now, null).copy(sleepNeed = wateen.choices.sleepNeed), now); wateen.choices.turn(key, true) }
                wateen.realStore.flushRaw(); true
            } catch (e: kotlinx.coroutines.CancellationException) { throw e }
            catch (e: Exception) { wateen.log.add("demo mode couldn't be turned ${if (on) "on" else "off"}: ${e.javaClass.simpleName}"); com.wateen.app.demo.DemoMode.erase(filesDir); false }
        }
        if (done) startAgain()
    }

    /** The last 30 days for the Lab. */
    @Composable
    private fun labNumbers(words: Words, state: BandState, t: Today?): com.wateen.app.lab.LabNumbers {
        val recoveries by androidx.compose.runtime.produceState(emptyList<Double>(), t) { if (t != null) value = wateen.reader.trends(t).series(com.wateen.shared.health.TrendMetric.RECOVERY, 30, Moment.now()).map { it.value } }
        val bytes by androidx.compose.runtime.produceState(0L, t) { value = withContext(Dispatchers.IO) { wateen.store.bytes } }
        val band = if (state.savedId == null) "" else "Whoop 5.0" + (state.band.firmware?.let { words.tr(", firmware %@", it) } ?: "") + if (state.phase == Phase.Connected) words.tr(", connected") else ""
        return com.wateen.app.lab.LabNumbers(t?.nights.orEmpty().filter { it.outOfBed >= t!!.at - 30 * 86400.0 }, t?.baseline, recoveries, if (bytes == 0L) null else size(bytes, words.arabic), band)
    }

    private fun shareText(text: String) = startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))

    /** For a workout's route, only when it is asked for. */
    private fun askPlace(then: (Boolean) -> Unit) {
        val fine = android.Manifest.permission.ACCESS_FINE_LOCATION
        fun has() = checkSelfPermission(fine) == android.content.pm.PackageManager.PERMISSION_GRANTED
        if (has()) return then(true)
        allowed = { then(has()) }
        permission.launch(arrayOf(fine, android.Manifest.permission.ACCESS_COARSE_LOCATION))
    }

    @Composable
    private fun HomeTab(words: Words, state: BandState, today: Today?, now: Moment, covered: Boolean, free: Boolean, unasked: Boolean, openBand: () -> Unit, open: (String) -> Unit) {
        val insights = wateen.insights; val settled by insights.settled.collectAsState()
        var offset by rememberSaveable { mutableIntStateOf(0) }
        var calendar by rememberSaveable { mutableStateOf(false) }
        var hidden by remember { mutableStateOf(wateen.memory.getStartedHidden) }
        var cards by remember { mutableStateOf(emptyList<InsightCard>()) }
        var past by remember { mutableStateOf<PastDay?>(null) }
        var first by remember { mutableStateOf<Moment?>(null) }
        val name = LocalProfile.current.name; val choices = wateen.choices
        val cal = remember(now) { Cal() }
        val label = today?.day?.label ?: cal.startOfDay(now)
        val shown = cal.startOfDay(label, offset)
        // Until something is saved the arrows go a week back, as on the iPhone.
        val back = first?.let { minOf(0, cal.daysBetween(label, it)) } ?: -6
        val goals = LocalProfile.current; val hasAge = LocalAge.current?.age != null; val learn = Learn.of(this); val drunk = wateen.food.entries.all; val answeredDays = wateen.journal.days.all
        LaunchedEffect(today, hasAge, drunk, answeredDays) {
            withContext(Dispatchers.IO) { first = wateen.store.firstDay(Cal()); cards = today?.let { insights.cards(it, now, words.arabic, state.band.battery?.roundedInt(), state.band.charging == true) { c -> c.copy(waterDays = (0..10).count { b -> drunk.on(cal.startOfDay(now, -b), cal).water().let { it > 0 && it >= goals.waterGoal } }, protein = wateen.food.eaten(now, cal).protein, proteinGoal = goals.proteinGoal,
                ageReady = hasAge, journalMissing = !wateen.journal.has(cal.startOfDay(now, -1), cal), article = learn.today(now)?.let { words.tr(it.title) }) } }.orEmpty() }
        }
        LaunchedEffect(shown, offset < 0, today?.at) {
            if (offset >= 0) { past = null; return@LaunchedEffect }
            if (past?.let { cal.sameDay(it.span.label, shown) } != true) past = null
            past = withContext(Dispatchers.Default) { insights.past(shown, now) }
        }
        BackHandler(offset < 0) { offset = 0 }
        val names = wateen.activities.names.all; val manual = wateen.activities.manual.all; val types = activityTypes()
        val plan = wateen.choices.plan(now, today?.nights.orEmpty().takeLast(7).map { it.asleepMinutes / 60 }, wateen.food.doses)
        val alarmed = wateen.choices.alarmOn || wateen.choices.phoneAlarmOn; val mode = wateen.choices.alarmMode
        val rows = choices.board.filter { !(choices.hideRecovery && it.sleepy) && !(choices.hideWeight && it == DashMetric.WEIGHT) }
        val bpm = if (DashMetric.AVG_HR in rows) state.band.bpm else null; val vo2 = LocalAge.current?.vo2?.value
        val answered = wateen.journal.answered
        val eaten = wateen.food.eaten(now)
        LaunchedEffect(drunk, now) { withContext(Dispatchers.Default) { wateen.responses.check(drunk.on(now, Cal()).filter { it.kind != com.wateen.shared.intake.IntakeEntry.WATER }.map { it.date }, now) } }
        val look = { w: com.wateen.shared.health.DetectedWorkout ->
            val n = wateen.activities.nameOf(w); val id = n?.type ?: Activities.guess(w); val type = types.firstOrNull { it.id == id }
            Mine.Look(iconOf(type?.symbol), n?.name ?: words.tr(if (id == "other" && n?.type == null) "Activity" else type?.name ?: "Activity"), n?.type != null)
        }
        val home = remember(eaten, answered, rows, bpm, vo2, alarmed, mode, today, now, words.arabic, past, shown, offset < 0, name, names, manual, plan) {
            val span = if (offset < 0) past?.span else today?.day
            val from = span?.start ?: shown; val to = if (offset < 0) span?.end ?: cal.addingDays(shown, 1) else Moment(Double.MAX_VALUE)
            fun icon(id: String?) = iconOf(types.firstOrNull { it.id == id }?.symbol)
            val mine = Mine(look, manual.filter { it.start >= from && it.start < to }.map { Mine.Added(if (it.type == null) Icon.MIXED else icon(it.type), words.tr(it.name), it.start, it.start + it.minutes * 60, it.strain, "workout/${it.id}") }, wateen.activities.strengthWeek(now, types), vo2)
            if (offset < 0) pastState(past?.takeIf { cal.sameDay(it.span.label, shown) }, shown, now, words, name = name, mine = mine, answered = answered).let { it.copy(past = it.past?.copy(date = bothDates(shown, words.arabic, goals.hijriShift, goals.hijri))) }
            else homeState(today, insights.person(now), now, words, name = name, mine = mine, tonight = Tonight(shortTime(plan.bedtime), shortTime(plan.wake), if (alarmed) words.tr(wateen.choices.alarmMode.title) else null, timeText(plan.wake, words.arabic), now >= plan.bedtime && now < plan.wake), rows = rows, bpm = bpm, eaten = eaten, answered = answered).let { it.copy(target = choices.strainTarget(it.recovery), night = com.wateen.app.home.NightHome.isNight(now, cal)) }
        }
        // The new design's tiles: seven days each, read once per refresh and away from the screen.
        val seven by androidx.compose.runtime.produceState(emptyMap<DashMetric, List<com.wateen.app.home.WeekPoint>>(), today?.at, rows, choices.newDesign) {
            val t = today
            if (choices.newDesign && t != null) value = withContext(Dispatchers.Default) {
                val source = wateen.reader.trends(t); val start = cal.startOfDay(Moment.now())
                rows.mapNotNull { m -> m.trend?.let { k -> m to source.series(k, 7, Moment.now()).map { p -> com.wateen.app.home.WeekPoint((start.since(cal.startOfDay(p.day)) / 86400).roundedInt(), p.value) }.filter { it.back in 0..6 } } }.toMap()
            }
        }
        val scope = rememberCoroutineScope()
        // An earlier day opens that day's pages, once it has loaded.
        val layer = androidx.compose.ui.graphics.rememberGraphicsLayer()
        val coach = LocalAskCoach.current
        CompositionLocalProvider(LocalGo provides { r -> if (r == "outlook") coach(if (offset < 0) CoachAsk(CoachPage.TODAY, shown, CoachOpening.REVIEW) else CoachAsk(CoachPage.TODAY, opening = if (home.night) CoachOpening.REVIEW else CoachOpening.OUTLOOK)) else if (offset < 0 && r in setOf("sleep", "recovery", "strain")) { if (past != null) open("$r/${shown.t}") } else open(r) }) { androidx.compose.foundation.layout.Box(androidx.compose.ui.Modifier.seenThrough(layer)) { HomeScreen(
            home.copy(newDesign = choices.newDesign, weeks = seven, yesterdayLogged = answered.any { cal.sameDay(it, cal.startOfDay(now, -1)) }, outlookSeen = remember(unasked, label) { choices.number("outlook.seenDay") == label.t }, hidden = choices.hideRecovery, updating = !settled, week = if (choices.hideJournal) emptyList() else home.week, battery = state.band.battery?.roundedInt(), connected = state.phase == Phase.Connected, paired = state.savedId != null, canGoBack = offset > back,
                streak = today?.let { Streak.of(Streak.wornDays(it, cal), now, cal) } ?: 0, insights = if (offset < 0) emptyList() else cards, getStarted = home.nightsLeft > 0 && !hidden && offset == 0),
            actions = HomeActions(openBand, { offset = (offset + it).coerceIn(back, 0) }, { calendar = true },
                { id -> cards = cards.filter { it.id != id }; scope.launch(Dispatchers.IO) { insights.dismiss(id, Moment.now()) } },
                { hidden = true; wateen.memory.getStartedHidden = true },
                {
                    wateen.band.check()
                    if (offset < 0) { past = withContext(Dispatchers.Default) { insights.past(shown, Moment.now()) }; null }
                    else { insights.refreshNow(); timeText(wateen.band.current.value.band.lastSync ?: Moment.now(), words.arabic) }
                }),
        ) { com.wateen.app.home.HomeMore(com.wateen.app.home.MoreData(today, now, state.band.bpm, state.savedId != null, wateen.responses.found, look, plan)) } } }
        com.wateen.app.intro.FeatureIntro(com.wateen.app.intro.IntroSet.TD)
        // A new streak milestone or achievement, when nothing else is open.
        val medals = wateen.medals
        var milestone by remember { mutableStateOf<Int?>(null) }
        var earned by remember { mutableStateOf(emptyList<com.wateen.shared.health.Badge>()) }
        val quiet = free && !covered && choices.on(com.wateen.app.intro.IntroSet.TD.seen) && offset == 0 && !calendar
        LaunchedEffect(quiet, settled, today?.night?.outOfBed, cal.minuteOfDay(now) / 60, medals.all, milestone, earned) {
            if (!quiet || milestone != null || earned.isNotEmpty()) return@LaunchedEffect
            delay(600)
            // The journal comes first, like WHOOP's; the rest waits until it is closed.
            if (settled && wateen.journal.due(now, today?.night?.outOfBed)) { wateen.journal.asked(now); return@LaunchedEffect open("journal/morning") }
            milestone = medals.milestone()
            if (milestone == null) earned = medals.news()
        }
        milestone?.let { m -> StreakPopup(m, now) { medals.shown(m); milestone = null } }
        if (earned.isNotEmpty()) Celebration(earned, layer, medals::shown) { earned = emptyList() }
        if (calendar) DayCalendar(shown, cal.startOfDay(label, back), label, { offset = cal.daysBetween(label, it).coerceIn(back, 0); calendar = false }) { calendar = false }
    }

    /** The icon on the home screen: one of three names for the same app. */
    private fun setIcon(pick: String) {
        for ((key, name) in listOf("automatic" to "IconAutomatic", "light" to "IconLight", "dark" to "IconDark").sortedBy { it.first != pick })
            packageManager.setComponentEnabledSetting(android.content.ComponentName(packageName, "com.wateen.app.$name"),
                if (key == pick) android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED else android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED, android.content.pm.PackageManager.DONT_KILL_APP)
    }

    private fun withPermission(then: () -> Unit) {
        if (BandRadio.allowed(this)) return then()
        allowed = then
        // A refusal still runs it: the page then says why Bluetooth can't be used.
        permission.launch(BandRadio.permissions)
    }

    /** Without this, Samsung and others put the app to sleep at night. Asked once, by Android's own question. */
    @SuppressLint("BatteryLife")
    private fun askToKeepRunning() {
        if (wateen.memory.batteryAsked || getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)) return
        wateen.memory.batteryAsked = true
        runCatching { startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))) }
    }
}

private val agePages = setOf("age", "profile", "achievements")

/** Fmt.bytes on the iPhone. */
private fun size(bytes: Long, arabic: Boolean): String {
    val units = if (arabic) listOf("بايت", "كيلوبايت", "ميجابايت", "جيجابايت") else listOf("bytes", "KB", "MB", "GB")
    var v = bytes.toDouble(); var i = 0
    while (v >= 1000 && i < 3) { v /= 1000; i++ }
    return (if (i > 0 && v < 10) "%.1f" else "%.0f").format(java.util.Locale.ROOT, v) + " " + units[i]
}
