package com.wateen.app.lab

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.*
import com.wateen.shared.imports.WhoopExport
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.time.Cal
import java.io.IOException
import java.io.InputStream
import java.util.zip.ZipInputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// WHOOP's own data export, from a file the person chose (WhoopImportView.swift). Nothing logs in to WHOOP.

object WhoopFiles {
    private const val MOST = 200_000_000L

    /** The CSV files in the ZIP, or the CSVs themselves. A file far too big stops the reading. */
    fun read(files: List<Pair<String, () -> InputStream>>, cal: Cal = Cal()): WhoopImport {
        val found = HashMap<String, String>(); var room = MOST
        fun text(from: InputStream): String {
            val out = java.io.ByteArrayOutputStream(); val part = ByteArray(1 shl 16)
            while (true) { val n = from.read(part); if (n < 0) break; room -= n; if (room < 0) throw IOException("too big"); out.write(part, 0, n) }
            return out.toByteArray().decodeToString()
        }
        for ((name, open) in files) open().buffered().use { stream ->
            stream.mark(4); val zip = stream.read() == 'P'.code && stream.read() == 'K'.code; stream.reset()
            if (!zip) found[name] = text(stream)
            else ZipInputStream(stream).let { z -> while (true) { val e = z.nextEntry ?: break; val short = e.name.substringAfterLast('/'); if (!e.isDirectory && short.endsWith(".csv", true) && !short.startsWith("._")) found.putIfAbsent(short, text(z)) } }
        }
        return WhoopExport.parse(found, cal)
    }

    fun read(context: Context, uris: List<Uri>): WhoopImport = read(uris.map { u ->
        val name = context.contentResolver.query(u, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null } ?: u.lastPathSegment.orEmpty()
        name to { context.contentResolver.openInputStream(u) ?: throw IOException("can't open") }
    })
}

/** What the import is doing, shared by setup and Settings. */
class Importing(val busy: Boolean, val error: String?, val choose: () -> Unit)

@Composable
fun rememberWhoopImport(): Importing {
    if (LocalStill.current) return Importing(false, null) {}
    val lab = LocalLab.current; val context = LocalContext.current; val scope = rememberCoroutineScope(); val words = LocalWords.current
    var busy by remember { mutableStateOf(false) }; var error by remember { mutableStateOf<String?>(null) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        busy = true
        scope.launch {
            error = try { withContext(Dispatchers.IO) { if (lab.take(WhoopFiles.read(context.applicationContext, uris))) null else words.tr("Couldn't read it: %@", words.tr("not saved")) } }
                catch (e: WhoopExport.NoWhoopFiles) { NOT_WHOOP } catch (e: java.util.zip.ZipException) { NOT_WHOOP }
                catch (e: Exception) { if (e is kotlinx.coroutines.CancellationException) throw e; words.tr("Couldn't read it: %@", e.message ?: e.javaClass.simpleName) }
            busy = false
        }
    }
    // Phones name a ZIP or CSV in many ways, so any file can be chosen; what isn't WHOOP's says so.
    return Importing(busy, error) { error = null; pick.launch(arrayOf("*/*")) }
}
private const val NOT_WHOOP = "That doesn't look like a Whoop export. Choose the ZIP Whoop emailed you, or the CSV files inside it."

internal fun importWord(busy: Boolean, has: Boolean) = if (busy) "Reading your export…" else if (has) "Import a newer export" else "Choose the Whoop export"
internal fun baselineNote(r: WhoopImport) = if (r.nights.count { it.rmssd != null && it.restingHR != null } >= 3) "Your recent nights set your starting baseline, so recovery works from your first night with the band." else "Not enough nights with HRV and resting heart rate to set a baseline yet."

@Composable
internal fun ImportSteps() = Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
    listOf("In the Whoop app, find Data Export in the app settings and request your data.", "Whoop emails you a ZIP file. Save it to Files.", "Choose that ZIP here. Wateen reads it on this iPhone; nothing is sent anywhere.").forEachIndexed { i, text ->
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.size(22.dp).background(Palette.ink.now, CircleShape), Alignment.Center) { W("${i + 1}", 13.0, FontWeight.Bold, Palette.onInk) }
            W(tr(text), 15.0, modifier = Modifier.weight(1f))
        }
    }
}

@Composable
internal fun ImportError(text: String) = Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp)) { Glyph(Icon.WARNING, 17.dp, Palette.alert); W(tr(text), 13.0, FontWeight.SemiBold, Palette.alert, Modifier.weight(1f)) }

/** Settings > Import from Whoop. */
@Composable
fun WhoopImportPage() = InnerPage("Import from Whoop") {
    val lab = LocalLab.current; val r = lab.imported; val doing = rememberWhoopImport(); var asking by remember { mutableStateOf(false) }
    Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(16.dp)) {
        W(tr("Bring your history from the Whoop app: recovery, sleep, HRV, resting heart rate, strain and workouts. Imported data is marked as Whoop's, and Wateen uses it as your starting baseline."), 13.0, FontWeight.SemiBold, Palette.text2)
        Card(16.dp) {
            if (r == null) ImportSteps() else Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(17.dp).background(Palette.recoveryHigh.now, CircleShape), Alignment.Center) { Glyph(Icon.CHECK, 10.dp, Palette.onInk, 2.dp) }; W(tr("Whoop data imported"), 15.0, FontWeight.SemiBold, Palette.recoveryHigh)
                }
                val days = r.days.map { it.cycleStart }
                if (days.isNotEmpty()) W(tr("%lld days from %@ to %@, %lld nights and %lld workouts.", days.size, dayMonthYear(days.minBy { it.t }, isArabic), dayMonthYear(days.maxBy { it.t }, isArabic), r.nights.size, r.workouts.size), 13.0, color = Palette.text2)
                W(tr(baselineNote(r)), 13.0, color = Palette.text2)
            }
            WideButton(importWord(doing.busy, r != null), Icon.DOWNLOAD, enabled = !doing.busy && !com.wateen.app.demo.LocalDemo.current.on, onClick = doing.choose)
            if (com.wateen.app.demo.LocalDemo.current.on) com.wateen.app.settings.SettingsNote("Turn off Demo mode in Settings to import your own.")
            doing.error?.let { ImportError(it) }
            if (r != null) Box(Modifier.tap { asking = true }) { W(tr("Remove imported data"), 13.0, FontWeight.SemiBold, Palette.alert) }
        }
    }
    if (asking) FullSheet { Question(tr("Remove the imported Whoop data?"), tr("Nights measured by your band stay."), tr("Remove"), true, { asking = false }) { asking = false; lab.removeImport() } }
}
