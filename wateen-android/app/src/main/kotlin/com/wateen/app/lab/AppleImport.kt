package com.wateen.app.lab

import android.content.Context
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.demo.LocalDemo
import com.wateen.app.design.*
import com.wateen.app.pages.*
import com.wateen.app.settings.*
import com.wateen.shared.imports.HealthExport
import com.wateen.shared.time.Cal
import java.io.IOException
import java.io.InputStream
import java.util.zip.ZipInputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// The iPhone Health app's own export, from a file the person chose (AppleHealthImportView.swift).

object AppleFiles {
    /** The ZIP, or the export.xml inside it. */
    fun read(from: InputStream, cal: Cal = Cal()): HealthExport = from.buffered(1 shl 16).use { stream ->
        stream.mark(4); val zip = stream.read() == 'P'.code && stream.read() == 'K'.code; stream.reset()
        val xml = if (!zip) stream else ZipInputStream(stream).also { z -> while (true) { val e = z.nextEntry ?: throw HealthExport.NotHealthExport(); if (e.name.endsWith("export.xml") && "cda" !in e.name) break } }
        val reader = xml.reader()
        HealthExport.read(cal) { reader.read(it) }
    }
    fun read(context: Context, uri: Uri) = read(context.contentResolver.openInputStream(uri) ?: throw IOException("can't open"))
}

/** Settings > Import from Apple Health. */
@Composable
fun AppleImportPage() = SettingsPage("Import from Apple Health") {
    val lab = LocalLab.current; val r = lab.apple; val context = LocalContext.current; val scope = rememberCoroutineScope(); val words = LocalWords.current
    var busy by remember { mutableStateOf(false) }; var error by remember { mutableStateOf<String?>(null) }; var asking by remember { mutableStateOf(false) }
    val pick = if (LocalStill.current) null else rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) { busy = true; scope.launch {
            error = try { withContext(Dispatchers.IO) { if (lab.take(AppleFiles.read(context.applicationContext, uri))) null else words.tr("Couldn't read it: %@", words.tr("not saved")) } }
                catch (e: HealthExport.NotHealthExport) { NOT_APPLE } catch (e: java.util.zip.ZipException) { NOT_APPLE }
                catch (e: Exception) { if (e is kotlinx.coroutines.CancellationException) throw e; words.tr("Couldn't read it: %@", e.message ?: e.javaClass.simpleName) }
            busy = false
        } }
    }
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        listOf("In Apple's Health app, tap your picture, then Export All Health Data.", "Send the ZIP to this phone, for example with Google Drive or by email.", "Choose it here. Wateen reads it on this iPhone; nothing is sent anywhere.").forEachIndexed { i, text ->
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { W("${i + 1}", 15.0, FontWeight.Bold, Palette.recoveryHigh); W(tr(text), 15.0, modifier = Modifier.weight(1f)) }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        OutlinedPill(if (busy) "Reading your export… this can take a minute" else if (r == null) "Choose the Health export" else "Import a newer export", Palette.recoveryHigh, !busy && !LocalDemo.current.on) { error = null; pick?.launch(arrayOf("*/*")) }
        error?.let { ImportError(it) }
        if (LocalDemo.current.on) SettingsNote("Turn off Demo mode in Settings to import your own.")
    }
    if (r != null) SettingsGroup("Imported") {
        val a = r.first; val b = r.last
        if (a != null && b != null) W(tr("%lld days from %@ to %@, %lld nights of sleep.", r.days.size, dayMonthYear(a, isArabic), dayMonthYear(b, isArabic), r.nights.size), 16.0, FontWeight.Medium)
        SettingsNote("Sleep nights fill your history where the band and Whoop have none. Apple's HRV is a different measure (SDNN), so it's kept apart and doesn't set your recovery baseline.")
        Box(Modifier.padding(top = 6.dp)) { OutlinedPill("Remove imported Health data", Palette.alert) { asking = true } }
    }
    if (asking) FullSheet { Question(tr("Remove the imported Health data?"), tr("Nights measured by your band, and Whoop's, stay."), tr("Remove"), true, { asking = false }) { asking = false; lab.removeApple() } }
}
private const val NOT_APPLE = "That doesn't look like an Apple Health export. Choose export.zip, or export.xml inside it."
