package com.wateen.app

import android.app.Application
import android.os.Handler
import android.os.Looper
import com.wateen.app.band.BandAlertCenter
import com.wateen.app.home.SmartNotices
import com.wateen.shared.band.BandAlertKind
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import com.wateen.app.alarm.Waker
import com.wateen.app.band.BandRadio
import com.wateen.app.band.BandStore
import com.wateen.app.band.ConnectionLog
import com.wateen.app.band.Memory
import com.wateen.app.design.Words
import com.wateen.app.home.Insights
import com.wateen.app.band.dataKey
import com.wateen.app.band.keystoreKey
import com.wateen.app.pages.Activities
import com.wateen.app.profile.MedalCenter
import com.wateen.app.profile.Photo
import com.wateen.app.pages.LiveWorkout
import com.wateen.app.pages.Reader
import com.wateen.app.settings.Choices
import com.wateen.app.settings.ProfileStore
import java.io.File

class WateenApp : Application() {
    /** The opening was shown since the app was started. */
    var opened = false
    private val folder by lazy { File(filesDir, "band") }
    val log by lazy { ConnectionLog(File(folder, "connection-log.txt")) }
    val backup by lazy { com.wateen.app.backup.Backup(filesDir, cacheDir, log::add) }
    /** When the backup that was just put back was made, until Home has said so. */
    var restored: com.wateen.shared.time.Moment? = null
    override fun onCreate() {
        super.onCreate()
        // A restored backup moves into place before anything else reads or saves.
        restored = backup.finish { all ->
            getSharedPreferences("choices", MODE_PRIVATE).edit().also { e -> for ((k, v) in all) when (v) { is Boolean -> e.putBoolean(k, v); is Int -> e.putInt(k, v); is Double -> e.putString(k, v.toString()); is String -> e.putString(k, v) } }.commit()
        }
        if (restored != null) { choices.turn(com.wateen.app.demo.DemoMode.KEY, false); com.wateen.app.demo.DemoMode.erase(filesDir); choices.turn("ai.connected", ai.key(ai.provider).isNotEmpty()); waker.schedule() }
    }
    val memory by lazy { Memory(getSharedPreferences("band", MODE_PRIVATE)) }
    /** Settings > Demo mode, as it was when the app started: changing it starts the app again. */
    val demo by lazy { choices.on(com.wateen.app.demo.DemoMode.KEY) }
    /** What the pages show. */
    val store: BandStore by lazy { if (demo) demoStore() else realStore }
    fun demoStore() = BandStore(File(filesDir, com.wateen.app.demo.DemoMode.BAND), log::add, "demo")
    /** Where the band saves, demo mode or not. */
    val realStore by lazy { BandStore(folder, log::add, version = packageManager.getPackageInfo(packageName, 0).let { "${androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(it)} ${it.lastUpdateTime}" }) }
    val profiles by lazy { ProfileStore(File(filesDir, "profile"), log::add) }
    val choices by lazy { Choices(getSharedPreferences("choices", MODE_PRIVATE)) }
    /** In their own folder with their own key, so erasing the band's data keeps them. */
    val activities by lazy { Activities(File(filesDir, "log"), { logKey }, log::add, found = ownLog) }
    /** What is said about made-up days stays out of the real ones. */
    private val ownLog by lazy { File(filesDir, if (demo) com.wateen.app.demo.DemoMode.LOG else "log") }
    private val logKey by lazy { File(filesDir, "log").let { it.mkdirs(); dataKey(it, ::keystoreKey) } }
    /** What you ate and drank. */
    val food by lazy { com.wateen.app.food.FoodLog(File(filesDir, "log"), { logKey }, log::add) { added, removed -> health.follow(added, removed); com.wateen.app.widget.Widgets.update(this) } }
    val health by lazy { com.wateen.app.health.HealthLink(this, choices, log::add) }
    /** For "Ask Claude" and the connector. Reads files. */
    fun claudeExport() = com.wateen.app.claude.ClaudeExport(store.nights(), store.days(), store.whoop(), store.breathing(), activities.manual.all, journal.days.all, journal.habits, food.entries.all, profiles.read(), choices.sleepNeed, packageManager.getPackageInfo(packageName, 0).versionName.orEmpty(), words.arabic)
    val connector by lazy { com.wateen.app.claude.Connector(ai, choices, ::claudeExport) }
    val journal by lazy { com.wateen.app.journal.JournalLog(ownLog, { logKey }, log::add, choices) }
    val strength by lazy { com.wateen.app.strength.StrengthLog(File(filesDir, "log"), { logKey }, log::add, activities) }
    val cycle by lazy { com.wateen.app.cycle.CycleLog(File(filesDir, "log"), { logKey }, log::add) }
    val responses by lazy { com.wateen.app.home.Responses(store) }
    val fastNotice by lazy { com.wateen.app.home.FastNotice(this) }
    val labs by lazy { com.wateen.app.pages.Kept(File(File(filesDir, "log"), "labs.sealed"), com.wateen.shared.labs.LabReport.serializer(), { logKey }, log::add) }
    val ai by lazy { File(filesDir, "ai").let { f -> val key by lazy { f.mkdirs(); dataKey(f, ::keystoreKey) }; com.wateen.app.ai.AIStore(f, choices, log::add) { key } } }
    /** Coach: its memory, chats and answers. */
    val coach by lazy {
        com.wateen.app.ai.CoachDesk(File(filesDir, "log"), { logKey }, log::add, ai, choices, { words }, { now ->
            val p = profiles.read(); com.wateen.app.ai.CoachFacts.lines(p, choices, food.entries.all, cycle.comparing(p), insights.today.value, band.current.value, now, words)
        })
    }
    val lab: com.wateen.app.lab.Lab by lazy { com.wateen.app.lab.Lab(store, com.wateen.app.pages.Kept(File(File(filesDir, "log"), "experiments.sealed"), com.wateen.shared.health.Experiment.serializer(), { logKey }, log::add), { insights.person(com.wateen.shared.time.Moment.now()) }, { reader.forget(); insights.refresh() }, log::add) }
    val insights: Insights by lazy {
        Insights(store, { memory.listenOnly }, log::add, profile = profiles::read, demo = demo, chosen = { p -> p.copy(sleepNeed = choices.sleepNeed, maxHR = choices.maxHR.takeIf { it > 0 }, zoneBounds = choices.zoneBounds) })
            .also { it.cycle = { p -> cycle.comparing(p) }; it.need = { h -> choices.sleepNeed = h }; store.onSaved = it::soon; it.worked = { t -> reader.note(t); main.post { if (choices.note(t.tonight, t.at, t.nights.maxOfOrNull { it.outOfBed })) waker.schedule(); alerts.check(force = true); notices.check(t) } }; it.written = { com.wateen.app.widget.Widgets.update(this) }
                it.watched = { listOf(BandAlertKind.STRESS, BandAlertKind.STRAIN_TARGET, BandAlertKind.WORKOUT).any { k -> choices.on(BandAlertCenter.onKey(k)) } } }
    }
    val reader: Reader by lazy { Reader(store, insights, choices, activities) { journal.moved(it) } }
    val medals by lazy { MedalCenter(if (demo) null else store, choices, activities) { journal.answered } }
    val photo by lazy { Photo(File(filesDir, "profile"), log::add) }
    val live by lazy { LiveWorkout(this) { band.current.value.band.bpm } }
    val band: BandRadio by lazy {
        insights
        BandRadio(this, memory, realStore, log).also { b ->
            b.listen({ bpm, at -> main.post { notices.beat(bpm, b.current.value.band.charging, at); alerts.check() } }, { sign -> main.post { alerts.saw(sign) } })
            CoroutineScope(SupervisorJob() + Dispatchers.Main).launch { b.current.map { it.band.battery to it.band.charging }.distinctUntilChanged().collect { (percent, charging) -> notices.battery(percent, charging); alerts.check(force = true) } }
        }
    }
    private val main by lazy { Handler(Looper.getMainLooper()) }
    val alerts by lazy { BandAlertCenter(this) }
    val notices by lazy { SmartNotices(this) }
    val waker by lazy { Waker(this) }
    fun noticesOn() = getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled()
    val words: Words get() = Words.load(this, memory.language?.let { it == "arabic" } ?: (resources.configuration.locales[0].language == "ar"), memory.arabicDigits)
}
