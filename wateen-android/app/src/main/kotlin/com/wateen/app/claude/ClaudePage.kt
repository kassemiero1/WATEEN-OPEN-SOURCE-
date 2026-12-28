package com.wateen.app.claude

import android.content.ClipData
import android.content.Intent
import android.icu.text.RelativeDateTimeFormatter
import android.icu.text.RelativeDateTimeFormatter.Direction
import android.icu.text.RelativeDateTimeFormatter.RelativeUnit
import android.icu.util.ULocale
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wateen.app.design.*
import com.wateen.app.pages.*
import com.wateen.app.profile.LocalShareText
import com.wateen.app.settings.*
import com.wateen.shared.band.Note
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Settings > Claude (ClaudeSection.swift): a summary to share, and your own connector.

/** "5 minutes ago" in the app's language. */
fun relative(at: Moment, now: Moment, arabic: Boolean): String {
    val f = RelativeDateTimeFormatter.getInstance(ULocale(if (arabic) "ar_SA@numbers=latn" else "en")); val s = maxOf(0.0, now.since(at))
    return when { s < 60 -> f.format(Direction.PLAIN, RelativeDateTimeFormatter.AbsoluteUnit.NOW); s < 3600 -> f.format((s / 60).toInt().toDouble(), Direction.LAST, RelativeUnit.MINUTES)
        s < 86400 -> f.format((s / 3600).toInt().toDouble(), Direction.LAST, RelativeUnit.HOURS); else -> f.format((s / 86400).toInt().toDouble(), Direction.LAST, RelativeUnit.DAYS) }
}

@Composable
private fun rememberCopy(): (String, Boolean) -> Unit {
    val clip = LocalClipboard.current; val scope = rememberCoroutineScope()
    // Marked secret, so Android's own copy preview doesn't show a key.
    return { text, secret -> scope.launch { clip.setClipEntry(ClipEntry(ClipData.newPlainText("Wateen", text).apply { if (secret) description.extras = android.os.PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) } })) } }
}

@Composable
fun ClaudePage(export: () -> ClaudeExport) = SettingsPage("Claude") {
    val go = LocalGo.current; val connector = LocalConnector.current; val share = LocalShareText.current; val copy = rememberCopy(); val words = LocalWords.current
    var days by remember { mutableIntStateOf(7) }; var copied by remember { mutableStateOf(false) }
    val summary by produceState("", days) { value = withContext(Dispatchers.IO) { export().text(days, Moment.now()) }; copied = false }
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        SettingsGroup("Summary length") { ChoiceChips(days, listOf(7 to "Last 7 days", 30 to "Last 30 days")) { days = it } }
        OutlinedPill("Ask Claude about my data", Palette.recoveryHigh, summary.isNotEmpty()) { share(summary) }
        OutlinedPill(if (copied) "Copied" else "Copy summary", enabled = summary.isNotEmpty()) { copy(summary, false); copied = true }
        SettingsNote("Ask Claude opens the share sheet: pick the Claude app and your summary starts a new chat on your Claude subscription. The connector lets Claude read your data in any chat.")
        val status = if (connector.address == null) tr("Not set up") else connector.lastSync?.let { words.tr("Synced %@", relative(it, Moment.now(), words.arabic)) } ?: tr("Not synced yet")
        Box(Modifier.padding(top = 6.dp)) { SettingsRow("Claude connector", Icon.NODES, status) { go("settings/connector") } }
    }
}

@Composable
fun ConnectorPage() = SettingsPage("Claude connector") {
    val c = LocalConnector.current; val scope = rememberCoroutineScope(); val copy = rememberCopy(); val context = LocalContext.current; val words = LocalWords.current
    var changed by remember { mutableIntStateOf(0) }
    val key by produceState("", changed) { value = withContext(Dispatchers.IO) { runCatching(c::key).getOrDefault("") } }
    var working by remember { mutableStateOf(false) }; var message by remember { mutableStateOf<String?>(null) }; var failed by remember { mutableStateOf(false) }
    var keyCopied by remember { mutableStateOf(false) }; var linkCopied by remember { mutableStateOf(false) }
    var asking by remember { mutableStateOf<String?>(null) }
    fun run(done: Note, work: suspend () -> Unit) {
        working = true; message = null
        scope.launch {
            try { work(); message = words.tr(done); failed = false } catch (e: CancellationException) { throw e } catch (e: Exception) { message = words.tr((e as? Connector.Failed)?.note ?: Note("Couldn't reach the server: %@", e.javaClass.simpleName)); failed = true }
            working = false
        }
    }
    SettingsGroup("How it works") {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            listOf("Make a free Cloudflare account and create the Wateen worker. The guide walks you through it on your iPhone.", "Copy your private key below into the worker as WATEEN_KEY, then paste the worker's address here.", "Tap Sync now, then add the connector link in Claude.").forEachIndexed { i, t -> Step(i + 1, t) }
        }
        Spacer(Modifier.height(4.dp))
        OutlinedPill("Open the setup guide") { runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(Connector.GUIDE))) } }
    }
    SettingsGroup("Your private key", "Anyone with this key can read your data, so keep it to yourself. It stays in this iPhone's Keychain and isn't in backups.") {
        Code(key)
        OutlinedPill(if (keyCopied) "Copied" else "Copy key", enabled = key.isNotEmpty()) { copy(key, true); keyCopied = true }
        OutlinedPill("Make a new key", Palette.alert) { asking = "key" }
    }
    SettingsGroup("Your server", "Wateen sends the last 90 days of sleep, recovery, strain, food, workouts and journal when you open or leave the app, at most every 30 minutes.") {
        LeftToRight { Field(c.server, "https://wateen.yourname.workers.dev", Modifier.fillMaxWidth().background(settingsFill.now, RoundedCornerShape(12.dp)).heightIn(min = 52.dp).padding(horizontal = 16.dp, vertical = 14.dp), 16.0, keyboard = KeyboardType.Uri) { c.server = it } }
        ToggleRow("Sync automatically", c.auto) { c.auto = it }
        OutlinedPill(if (working) "Syncing…" else "Sync now", Palette.recoveryHigh, !working && c.server.isNotEmpty()) { run(Note("Synced the last %lld days.", Connector.DAYS)) { c.sync() } }
        val last = c.lastSync
        message?.let { W(it, 15.0, color = if (failed) Palette.alert else Palette.text2) } ?: last?.let { SettingsNote(words.tr("Last synced %@", relative(it, Moment.now(), words.arabic))) }
    }
    val link = c.link(key)
    if (link != null && key.isNotEmpty()) {
        SettingsGroup("Add to Claude", "In Claude, open Settings, then Connectors, then Add custom connector. Name it Wateen and paste this link. The key is part of the link, so keep it private.") {
            Code(link)
            OutlinedPill(if (linkCopied) "Copied" else "Copy connector link") { copy(link, true); linkCopied = true }
        }
        OutlinedPill("Delete my data from the server", Palette.alert, !working) { asking = "delete" }
    }
    if (asking != null) FullSheet { when (asking) {
        "key" -> Question("Make a new key?", "The old key and connector link stop working.", "Make a new key", true, { asking = null }) {
            asking = null
            scope.launch {
                val ok = withContext(Dispatchers.IO) { runCatching(c::newKey).isSuccess }; changed++; keyCopied = false; linkCopied = false; failed = !ok
                message = words.tr(if (ok) "New key made. Put it in WATEEN_KEY on Cloudflare, sync again and update the link in Claude." else "It couldn't be saved. Free some space and try again.")
            }
        }
        "delete" -> Question("Delete your data from the server?", "Claude can't read your Wateen data until you sync again. Your data on this iPhone stays.", "Delete", true, { asking = null }) {
            c.auto = false; run(Note("Deleted. Automatic sync is off until you turn it back on.")) { c.delete() }; asking = null
        }
    } }
}

@Composable
private fun Step(n: Int, text: String) = Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { W("$n", 15.0, FontWeight.Bold, Palette.recoveryHigh); W(tr(text), 15.0, modifier = Modifier.weight(1f)) }

/** A key or link: left to right, and it can be selected. */
@Composable
private fun Code(text: String) = LeftToRight { SelectionContainer(Modifier.fillMaxWidth().background(settingsFill.now, RoundedCornerShape(12.dp)).padding(16.dp)) { BasicText(text, style = TextStyle(Palette.text.now, 13.sp, fontFamily = FontFamily.Monospace)) } }
