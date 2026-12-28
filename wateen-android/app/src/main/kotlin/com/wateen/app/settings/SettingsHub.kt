package com.wateen.app.settings

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.*
import java.io.File
import kotlinx.coroutines.launch

// Settings (SettingsHub.swift, DataExportView.swift): "settings" and its pages, "settings/app", "settings/account" and so on.

/** What the settings pages can do beyond [Choices]. */
class SettingsTools(
    val edit: (Profile) -> Unit = {}, val setupAgain: () -> Unit = {}, val arabic: (Boolean) -> Unit = {}, val arabicDigits: (Boolean) -> Unit = {},
    /** Asks for notifications when a switch that needs them is turned on. */
    val notices: () -> Unit = {}, val icon: (String) -> Unit = {}, val export: suspend () -> List<File> = { emptyList() }, val share: (File) -> Unit = {},
    /** Makes a backup, with the raw frames if asked. */
    val backup: suspend (Boolean) -> File = { error("no backup") },
    /** Null when it worked and the app is starting again; otherwise what went wrong. */
    val restore: suspend (android.net.Uri) -> String? = { null },
    /** What "Ask Claude" and the connector send. */
    val claude: () -> com.wateen.app.claude.ClaudeExport = { error("no export") },
    val version: String = "1.0", val build: String = "1",
)
val LocalSettings = staticCompositionLocalOf { SettingsTools() }

@Composable
fun SettingsOf(page: String) = when (page) {
    "" -> SettingsHome()
    "app" -> AppSettings()
    "journal" -> JournalSettings()
    "privacy" -> PrivacySettings()
    "tutorials" -> Tutorials()
    "export" -> DataExport()
    "account" -> AccountPage()
    "language" -> LanguagePage()
    "look" -> LookPage()
    "today" -> TodayLayout()
    "nutrition" -> NutritionGoals()
    "ramadan" -> RamadanPage()
    "about" -> AboutPage()
    "notifications" -> NotificationsPage()
    "hide" -> HidePage()
    "alerts" -> BandAlertsPage()
    "hormonal" -> HormonalPage()
    "integrations" -> IntegrationsPage()
    "claude" -> LocalSettings.current.claude.let { com.wateen.app.claude.ClaudePage(it) }
    "connector" -> com.wateen.app.claude.ConnectorPage()
    "health" -> com.wateen.app.health.HealthPage()
    "backup" -> BackupPage()
    else -> InnerPage("") {}
}

@Composable
fun SettingsHeader(title: String, modifier: Modifier = Modifier) = Caps(tr(title), 11.5, Palette.text2, modifier.fillMaxWidth().padding(start = 2.dp, bottom = 14.dp).semantics { heading() })

/** WHOOP's settings row: a filled bar, a thin icon and a caps label. */
@Composable
fun SettingsRow(title: String, icon: Icon, detail: String? = null, drawing: (@Composable () -> Unit)? = null, tap: () -> Unit) =
    Row(Modifier.fillMaxWidth().tap(onClick = tap).background(settingsFill.now, RoundedCornerShape(12.dp)).heightIn(min = 56.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(19.dp), Alignment.CenterVertically) {
        Box(Modifier.width(28.dp), Alignment.Center) { drawing?.invoke() ?: Glyph(icon, 24.dp, weight = 1.2.dp) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { Caps(tr(title), 12.5); if (detail != null) W(tr(detail), 13.0, color = Palette.text2) }
    }

/** WHOOP's dark pill at the end of a page. */
@Composable
fun DarkPill(title: String, modifier: Modifier = Modifier, tap: () -> Unit) =
    Box(modifier.fillMaxWidth().tap(onClick = tap).background(Tone(0xE4E6E9, 0x2B2F34).now, CircleShape).heightIn(min = 56.dp).padding(horizontal = 16.dp), Alignment.Center) { Caps(tr(title), 14.0, align = TextAlign.Center) }

@Composable
fun SettingsHome() {
    val go = LocalGo.current; val tools = LocalSettings.current
    InnerPage("Settings", bare = true, side = 20.dp) {
        SettingsHeader("Account & settings", Modifier.padding(top = 20.dp))
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SettingsRow("My account", Icon.USER) { go("settings/account") }
            SettingsRow("Device settings", Icon.WATCH, drawing = { DeviceIcon() }) { go("device") }
            SettingsRow("App settings", Icon.CLIPBOARD) { go("settings/app") }
            SettingsRow("Privacy settings", Icon.EYE) { go("settings/privacy") }
        }
        SettingsHeader("Support", Modifier.padding(top = 36.dp))
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SettingsRow("Tutorials", Icon.GRADUATE) { go("settings/tutorials") }
            SettingsRow("About", Icon.INFO, drawing = { WateenMark(19.dp, Palette.text2, ring = false) }) { go("settings/about") }
        }
        Caps(tr("App version: %@ (build %@)", tools.version, tools.build), 12.0, modifier = Modifier.fillMaxWidth().padding(top = 44.dp), align = TextAlign.Center)
    }
}

/** The band from the side with a gear, on a 24-unit box. */
@Composable
private fun DeviceIcon() {
    val c = Palette.text2.now
    val band = "M5.3 19.4 C3.6 13.5 3.9 6.5 5.3 4.2 C7 4.1 10 4.1 11.8 4.3 C13.4 4.6 14.2 8 13.9 12.4 M10.6 4.6 C9.2 7.5 8.6 13 10.4 19.4 L5.3 19.4 M4.3 13.6 L9 13.6 M4.5 16 L9.4 16 M5.6 14.8 L8 14.8"
    LeftToRight {
        Canvas(Modifier.size(28.dp)) {
            scale(size.width / 24, size.width / 24, androidx.compose.ui.geometry.Offset.Zero) {
                drawPath(PathParser().parsePathString(band).toPath(), c, style = Stroke(1.25f, cap = StrokeCap.Round, join = StrokeJoin.Round))
                val gear = androidx.compose.ui.graphics.Path().apply {
                    fillType = PathFillType.EvenOdd
                    for (i in 0 until 6) for ((d, r) in listOf(-22.0 to 3.1, -12.0 to 4.3, 12.0 to 4.3, 22.0 to 3.1)) {
                        val a = Math.toRadians(i * 60 - 90 + d); val x = (16.3 + r * kotlin.math.cos(a)).toFloat(); val y = (17.4 + r * kotlin.math.sin(a)).toFloat()
                        if (i == 0 && d == -22.0) moveTo(x, y) else lineTo(x, y)
                    }
                    close(); addOval(androidx.compose.ui.geometry.Rect(15.05f, 16.15f, 17.55f, 18.65f))
                }
                drawPath(gear, c)
            }
        }
    }
}

@Composable
private fun AppSettings() {
    val go = LocalGo.current
    InnerPage("App settings", side = 20.dp) {
        Column(Modifier.padding(top = 20.dp), Arrangement.spacedBy(12.dp)) {
            val c = LocalChoices.current
            Box(Modifier.padding(bottom = 14.dp)) { ToggleRow("New design", c.newDesign, "Most of the main pages have it now. Turn it off to go back to the earlier look. Your data stays the same.") { c.newDesign = it } }
            SettingsRow("Activity settings", Icon.RUN, "Heart rate zones") { go("heartZones") }
            SettingsRow("AI settings", Icon.SPARKLES, com.wateen.app.settings.LocalAIName.current ?: "Not connected") { go("ai") }
            SettingsRow("Data export", Icon.SHARE) { go("settings/export") }
            SettingsRow("Integrations", Icon.SYNC, "WHOOP, Apple Health, Claude") { go("settings/integrations") }
            SettingsRow("Journal", Icon.BOOK_CLOSED) { go("settings/journal") }
            SettingsRow("Notifications", Icon.BELL) { go("settings/notifications") }
            SettingsRow("Language preferences", Icon.GLOBE) { go("settings/language") }
            SettingsRow("Hormonal insights", Icon.CALENDAR) { go("settings/hormonal") }
            SettingsRow("Hide metrics", Icon.EYE_OFF) { go("settings/hide") }
            SettingsRow("Band alerts", Icon.WAVEFORM) { go("settings/alerts") }
            SettingsHeader("More from Wateen", Modifier.padding(top = 24.dp))
            SettingsRow("Appearance and Today", Icon.BRUSH) { go("settings/look") }
            SettingsRow("Sleep goal and wake times", Icon.BED) { go("sleepGoal") }
            SettingsRow("Nutrition goals", Icon.FORK) { go("settings/nutrition") }
            SettingsRow("Ramadan and Hijri", Icon.MOON_STARS) { go("settings/ramadan") }
        }
    }
}
/** The connected AI's name. */
val LocalAIName = staticCompositionLocalOf<String?> { null }

@Composable
private fun JournalSettings() {
    val c = LocalChoices.current; val go = LocalGo.current
    InnerPage("Journal", side = 20.dp) {
        Column(Modifier.padding(top = 20.dp), Arrangement.spacedBy(16.dp)) {
            ToggleRow("Journal", !c.hideJournal, null) { c.turn("today.hide.journal", !it) }
            W(tr("Track how your habits and choices affect your sleep, recovery and stress. Off hides My Journal from Today; your answers stay."), 15.0, color = Palette.body)
            val log = com.wateen.app.journal.LocalJournal.current
            ToggleRow("Open in the morning", log.morning, "Asks about yesterday the first time you open Wateen after you wake up.") { log.morning = it }
            var pick by remember { mutableStateOf(false) }
            DarkPill("Customize journal", Modifier.padding(top = 12.dp)) { pick = true }
            if (pick) FullSheet { com.wateen.app.journal.HabitPicker { pick = false } }
        }
    }
}

@Composable
private fun PrivacySettings() {
    val go = LocalGo.current
    InnerPage("Privacy settings", side = 20.dp) {
        Column(Modifier.padding(top = 20.dp), Arrangement.spacedBy(18.dp)) {
            W(tr("Your data stays on this iPhone"), 22.0, FontWeight.SemiBold)
            W(tr("Wateen has no account and no server. Your band's data, scores, journal and workouts are worked out and stored on this iPhone. Backups and exports go only where you send them."), 15.0, color = Palette.body)
            W(tr("When you use Coach, smart log or Generate with AI, the question goes to the AI you connected with your own key, and nothing else."), 15.0, color = Palette.body)
            Box(Modifier.padding(top = 8.dp)) { SettingsRow("What Coach remembers", Icon.BRAIN) { go("memory") } }
            SettingsRow("AI settings", Icon.SPARKLES) { go("ai") }
            SettingsRow("Data export", Icon.SHARE) { go("settings/export") }
        }
    }
}

@Composable
private fun Tutorials() {
    val c = LocalChoices.current
    var reset by remember { mutableStateOf(false) }
    InnerPage("Tutorials", side = 20.dp) {
        Column(Modifier.padding(top = 20.dp), Arrangement.spacedBy(18.dp)) {
            Row(Modifier.fillMaxWidth().alpha(if (reset) 0.5f else 1f).tap(enabled = !reset) { c.introsAgain(); reset = true }.card().heightIn(min = 56.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Box(Modifier.width(28.dp), Alignment.Center) { Glyph(Icon.BULB, 23.dp, weight = 1.5.dp) }
                Caps(tr(if (reset) "Introductions will show again" else "Show introductions again"), 13.5)
            }
            LearnSection()
        }
    }
}

@Composable
private fun DataExport() {
    val tools = LocalSettings.current; val go = LocalGo.current; val scope = rememberCoroutineScope()
    var files by remember { mutableStateOf(emptyList<File>()) }
    var failed by remember { mutableStateOf(false) }
    InnerPage("Data export", side = 20.dp) {
        Column(Modifier.padding(top = 20.dp), Arrangement.spacedBy(22.dp)) {
            Caps(tr("Export Wateen data"), 17.0, modifier = Modifier.semantics { heading() })
            W(tr("Export your Sleep, Recovery, Strain, activities, journal and lab results as CSV files you can open in a spreadsheet. This is your data: it goes only where you send it."), 15.0, color = Palette.body)
            Box(Modifier.padding(top = 8.dp).fillMaxWidth().tap { scope.launch { try { files = tools.export(); failed = false } catch (e: Exception) { failed = true } } }
                .border(2.dp, Palette.recoveryHigh.now, CircleShape).heightIn(min = 56.dp), Alignment.Center) { Caps(tr("Create export"), 14.0, Palette.recoveryHigh) }
            if (failed) W(tr("The export couldn't be written. Free some space on the phone and try again."), 13.0, color = Palette.alert)
            if (files.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for (f in files) Row(Modifier.fillMaxWidth().tap { tools.share(f) }.card().heightIn(min = 52.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                    Glyph(Icon.GRID, 21.dp, weight = 1.4.dp); W(f.name, 15.0, FontWeight.Medium, modifier = Modifier.weight(1f)); Glyph(Icon.SHARE, 20.dp, weight = 1.5.dp)
                }
            }
            Column(Modifier.padding(top = 2.dp)) {
                SettingsHeader("Backup")
                SettingsRow("Backup and restore", Icon.DRIVE, "Everything in one file") { go("settings/backup") }
            }
        }
    }
}

/** Where data comes in from. */
@Composable
private fun IntegrationsPage() = SettingsPage("Integrations") {
    val go = LocalGo.current; val lab = com.wateen.app.lab.LocalLab.current; val choices = LocalChoices.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SettingsRow("Claude", Icon.SPARKLES, "Ask Claude about your data") { go("settings/claude") }
        SettingsRow("Apple Health", Icon.HEART_LINE, if (choices.on(com.wateen.app.health.HealthLink.SYNC)) "On" else "Off") { go("settings/health") }
        SettingsRow("Import from Whoop", Icon.DOWNLOAD, if (lab.imported == null) null else "Imported") { go("whoopImport") }
        SettingsRow("Import from Apple Health", Icon.CLOCK_BACK, if (lab.apple == null) null else "Imported") { go("appleImport") }
    }
    SettingsNote("Moving from the Whoop app, or have years of sleep in Apple Health? Bring your history over from their data exports.")
}
