package com.wateen.app.health

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.health.connect.client.PermissionController
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.wateen.app.design.*
import com.wateen.app.health.HealthLink.State
import com.wateen.app.pages.*
import com.wateen.app.settings.*
import com.wateen.app.setup.*
import com.wateen.shared.time.rounded
import kotlinx.coroutines.launch

/** Asks Health Connect, then runs what comes after. */
class HealthAsk(val busy: Boolean, val ask: (then: suspend () -> Unit) -> Unit)

@Composable
fun rememberHealthAsk(): HealthAsk {
    val link = LocalHealth.current
    if (link == null || LocalStill.current) return HealthAsk(false) {}
    val scope = rememberCoroutineScope(); var busy by remember { mutableStateOf(false) }; var next by remember { mutableStateOf<(suspend () -> Unit)?>(null) }
    fun answered() { scope.launch { try { link.look(); next?.invoke() } finally { next = null; busy = false } } }
    val sheet = rememberLauncherForActivityResult(PermissionController.createRequestPermissionResultContract()) { answered() }
    return HealthAsk(busy) { then -> if (!busy) { busy = true; next = then; try { sheet.launch(HealthLink.ALL) } catch (_: android.content.ActivityNotFoundException) { answered() } } }
}

/** Settings > Apple Health (AppleHealthSection.swift). [shown] stands in for the phone's own answer in pictures. */
@Composable
fun HealthPage(shown: State? = null) = SettingsPage("Apple Health") {
    val link = LocalHealth.current; val profile = LocalProfile.current; val edit = LocalSettings.current.edit; val asking = rememberHealthAsk()
    val state = shown ?: link?.state ?: State.UNAVAILABLE
    var note by remember { mutableStateOf<String?>(null) }; val scope = rememberCoroutineScope(); val words = LocalWords.current
    if (link != null && !LocalStill.current) LifecycleResumeEffect(link) { scope.launch { link.look() }; onPauseOrDispose {} }
    val usable = state == State.CONNECTED || state == State.OFF
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.background(settingsFill.now, RoundedCornerShape(12.dp)).padding(16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Box(Modifier.size(40.dp).background(Brush.verticalGradient(listOf(Color(0xFFFF6382), Color(0xFFFF2E54))), RoundedCornerShape(10.dp)), Alignment.Center) { Glyph(Icon.HEART, 21.dp, Tone(0xFFFFFF, 0xFFFFFF)) }
            Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                W(tr("Apple Health"), 17.0, FontWeight.SemiBold)
                W(tr(when (state) { State.CONNECTED -> "Your logs are saved to Apple Health as you add them."; State.OFF -> "Nothing is sent to Apple Health."; State.NOT_INSTALLED -> "Health Connect isn't on this phone yet."; State.UNAVAILABLE -> "This phone can't use Health Connect." }), 14.0, color = Palette.text2)
            }
            val (text, color) = when (state) { State.CONNECTED -> "Connected" to Palette.recoveryHigh; State.OFF -> "Not connected" to Palette.text3; else -> "Not available" to Palette.caution }
            val ink = if (state == State.OFF) Palette.text2 else color
            Row(Modifier.background(color.now.copy(alpha = 0.15f), CircleShape).padding(horizontal = 9.dp, vertical = 5.dp), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) { Box(Modifier.size(7.dp).background(color.now, CircleShape)); W(tr(text), 12.0, FontWeight.SemiBold, ink, lines = 1) }
        }
        Box(Modifier.alpha(if (usable) 1f else 0.4f)) { ToggleRow("Sync with Apple Health", state == State.CONNECTED, "Water, caffeine and meals") { on ->
            if (!usable || asking.busy) return@ToggleRow
            note = null
            if (!on) link?.turn(false)
            else asking.ask { link!!.turn(link.allowed); if (!link.allowed) note = "Apple Health didn't allow saving. Allow it in Manage in Apple Health." }
        } }
        OutlinedPill("Use weight and height from Apple Health", enabled = usable && !asking.busy) {
            asking.ask {
                val (kg, cm) = link!!.body()
                if (kg != null || cm != null) edit(profile.copy(weightKg = kg?.rounded() ?: profile.weightKg, heightCm = cm?.rounded() ?: profile.heightCm))
                note = if (kg == null && cm == null) "No weight or height found in Apple Health." else "Updated from Apple Health."
            }
        }
        Row(Modifier.fillMaxWidth().alpha(if (state == State.UNAVAILABLE) 0.4f else 1f).tap(enabled = state != State.UNAVAILABLE) { link?.open() }.background(settingsFill.now, RoundedCornerShape(12.dp)).heightIn(min = 64.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                Caps(tr(if (state == State.NOT_INSTALLED) "Get Health Connect" else "Manage in Apple Health"), 13.0)
                W(tr(if (state == State.NOT_INSTALLED) "Free, from Google Play" else "See or remove Wateen's access"), 14.0, color = Palette.text2)
            }
            Glyph(Icon.FORWARD, 13.dp, Palette.text2, 2.dp)
        }
        SettingsNote(note ?: when (state) {
            State.CONNECTED -> "Turning sync off stops Wateen sending data. To remove access completely, use Manage in Apple Health."
            State.OFF -> "Turn it on and Health Connect will ask which data Wateen may use."
            State.NOT_INSTALLED -> "Health Connect is Google's own place for health data. Once it's on this phone, come back here to turn it on."
            State.UNAVAILABLE -> "Everything else in Wateen works without it."
        })
    }
}

/** Setup's page, before the body basics it can fill in. */
@Composable
internal fun HealthStep(profile: Profile, change: (Profile) -> Unit) = SetupPage("Apple Health", "Optional. Save what you log to Health, and fill in your weight and height from it.") {
    val link = LocalHealth.current; val asking = rememberHealthAsk(); var note by remember { mutableStateOf<String?>(null) }
    val on = link?.state == State.CONNECTED
    SetupCard(16.dp, 4.dp) {
        HealthRow(Icon.HEART_LINE, "Height and weight", "Filled in on the next page", "From Health"); Rule()
        HealthRow(Icon.DROP, "Water and caffeine", "As you log them", "To Health"); Rule()
        HealthRow(Icon.FORK, "Meals", "Calories and macros", "To Health")
    }
    SetupButton(if (asking.busy) "Asking Apple Health…" else if (on) "Connected to Apple Health" else "Connect Apple Health", Modifier.fillMaxWidth(), filled = false, enabled = !on && !asking.busy, height = 46.dp) {
        note = null
        asking.ask {
            link!!.turn(link.allowed)
            if (!link.allowed) note = "Apple Health didn't allow access. You can try again later in Settings."
            else {
                val (kg, cm) = link.body()
                if (kg != null || cm != null) change(profile.copy(weightKg = kg?.rounded() ?: profile.weightKg, heightCm = cm?.rounded() ?: profile.heightCm))
                note = if (kg == null && cm == null) "Connected. No weight or height in Health yet, so you'll enter them next." else "Connected. Weight and height filled in from Health."
            }
        }
    }
    note?.let { SetupNote(tr(it)) }
}

@Composable
private fun HealthRow(icon: Icon, title: String, detail: String, way: String) = Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(vertical = 13.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
    SetupRow(icon, title, tr(detail), Modifier.weight(1f)); W(tr(way), 13.0, color = Palette.text2, lines = 1)
}
