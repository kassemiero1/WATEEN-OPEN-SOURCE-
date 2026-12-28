package com.wateen.app.settings

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/** Settings > Backup and restore (BackupSection.swift). */
@Composable
fun BackupPage(given: File? = null) = SettingsPage("Backup and restore") {
    val tools = LocalSettings.current; val scope = rememberCoroutineScope(); val words = LocalWords.current
    var raw by remember { mutableStateOf(false) }; var file by remember { mutableStateOf(given) }; var working by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }; var chosen by remember { mutableStateOf<android.net.Uri?>(null) }
    val pick = if (LocalStill.current) null else rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { chosen = it }
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        ToggleRow("Include raw frame logs", raw) { raw = it }
        OutlinedPill("Make a backup", Palette.recoveryHigh, !working) {
            working = true; message = null
            scope.launch {
                try { file = tools.backup(raw) } catch (e: CancellationException) { throw e }
                catch (_: Exception) { message = "Some of your data couldn't be read, so no backup was made. Unlock your iPhone and try again." }
                working = false
            }
        }
        file?.let { f ->
            Row(Modifier.fillMaxWidth().tap(words.tr("Save %@", f.name)) { tools.share(f) }.background(settingsFill.now, RoundedCornerShape(12.dp)).heightIn(min = 52.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Glyph(Icon.DOCUMENT, 18.dp, Palette.text2); W(f.name, 15.0, FontWeight.Medium, modifier = Modifier.weight(1f), lines = 1); Glyph(Icon.SHARE, 17.dp, Palette.text2)
            }
        }
        OutlinedPill("Restore from a backup", enabled = !working) { pick?.launch(arrayOf("*/*")) }
        message?.let { SettingsNote(it) }
        SettingsNote("Your logs, saved foods, band data, imports and settings in one file. Save it to Files so a reinstall never loses anything. AI keys stay in the Keychain and aren't included.")
        SettingsNote("A backup from the iOS version of Wateen can be restored here too.")
    }
    chosen?.let { uri ->
        Question("Replace everything on this iPhone with the backup?", "Logs, foods, band data and settings are replaced. This can't be undone.", "Restore", true, { chosen = null }) {
            working = true; message = null
            scope.launch { message = tools.restore(uri); working = false }
        }
    }
}
