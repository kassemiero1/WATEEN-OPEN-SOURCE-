package com.wateen.app.setup

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleStartEffect
import com.wateen.app.band.BandState
import com.wateen.app.band.Phase
import com.wateen.app.design.*
import com.wateen.app.home.Turning
import kotlinx.coroutines.delay

// "Pair your band" (PairingFlow.swift): five pages, all white in light mode and all black in dark mode. Each clip comes in both. Tapping a band pairs it.

internal enum class Help(val question: String, val title: String, val text: String) {
    FIT("Need help?", "Getting the fit right", "Wear the sensor on top of your wrist, about a finger's width above the wrist bone. It should not slide around when you move your arm, and you should still be able to fit a finger under the strap."),
    LIGHT("Not seeing the blue light?", "No blue light?", "Charge the sensor for at least 10 minutes, then slide the charger on again. If the band was paired with another phone, remove it from that phone's Bluetooth settings first, and keep it close to this iPhone."),
}

/** [shape] is the clip's width over its height. */
internal class ClipPage(val title: String, val text: String, val button: String, val help: Help?, val clip: String, val shape: Float)

internal val clipPages = listOf(
    ClipPage("Unbox your band", "Have the sensor, the strap and the charger ready. The charger wakes the sensor up the first time.", "Get started", null, "unbox", 786f / 912),
    ClipPage("Put it on", "Slide the band on so it feels snug but comfortable. Adjust it by opening the clasp and pulling the loose end.", "Next", Help.FIT, "puton", 786f / 912),
    ClipPage("Wake it up", "Slide the charger onto the sensor to wake it and start pairing.", "Next", null, "wake", 786f / 1010),
    ClipPage("Check for pairing mode", "A blinking blue light on the side of the sensor means it is ready to pair with Wateen.", "Start pairing", Help.LIGHT, "pairing", 786f / 1010),
    ClipPage("Select your band", "If more than one band shows up, match the serial number on the side of your sensor.", "Continue", Help.LIGHT, "select", 786f / 716),
)

/** The page behind the clips: the clips' own colour, so they have no edge. */
internal val stage = Tone(0xFFFFFF, 0x000000)
private val row = Tone(0xF1F3F4, 0x1B1D1F)

@Composable
internal fun BandPage(page: Int, band: BandState, shown: Boolean, act: SetupActions, ask: (Help) -> Unit, pick: (String) -> Unit) {
    val p = clipPages[page]
    val last = page == clipPages.lastIndex
    SetupPage(p.title, p.text) {
        // The last clip is cut close, so it gets a little room above.
        Box(Modifier.fillMaxWidth().padding(top = if (last) 14.dp else 0.dp).clearAndSetSemantics {}, Alignment.Center) {
            Clip(p.clip, page > 0, Modifier.widthIn(max = 420.dp).fillMaxWidth().aspectRatio(p.shape))
        }
        if (last) Bands(band, pick)
        p.help?.let { h -> Box(Modifier.align(Alignment.CenterHorizontally).heightIn(min = 44.dp).tap { ask(h) }, Alignment.Center) { W(tr(h.question), 14.0, FontWeight.Medium, Palette.activity) } }
    }
    if (last && shown && !band.paired) {
        LifecycleStartEffect(Unit) { act.search(); onStopOrDispose { act.stopSearch() } }
        // Bluetooth came back, or a search failed: look again. Android refuses more than a few searches a minute.
        LaunchedEffect(band.phase) { if (band.phase == Phase.Idle) { delay(7000); act.search() } }
    }
}

@Composable
private fun Bands(band: BandState, pick: (String) -> Unit) = Column(Modifier.fillMaxWidth().card(fill = row).padding(horizontal = 16.dp, vertical = 4.dp)) {
    val stopped = (band.phase as? Phase.Unavailable)?.let { LocalWords.current.tr(it.why) }
    @Composable fun row(title: String, detail: String, modifier: Modifier = Modifier, own: Boolean = false, end: @Composable () -> Unit) =
        Row(modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(vertical = 13.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            SetupRow(Icon.WAVES, title, detail, Modifier.weight(1f), Palette.activity, own); end()
        }
    if (band.paired) row("Already paired", tr("Your band is set up.")) { Glyph(Icon.CHECK, 16.dp, Palette.recoveryHigh, 2.4.dp) }
    else if (band.found.isEmpty()) row("Looking for your band…", stopped ?: tr("Keep it close, with the blue light blinking")) { if (stopped == null) Waiting() }
    else band.found.take(3).forEachIndexed { i, f ->
        if (i > 0) Rule()
        row(f.name, tr("Tap to choose this band"), Modifier.tap { pick(f.id) }, own = true) { Glyph(Icon.FORWARD, 15.dp, Palette.text2, 2.2.dp) }
    }
}

@Composable
internal fun RowScope.BandButtons(page: Int, band: BandState, next: () -> Unit, leave: () -> Unit) {
    val last = page == clipPages.lastIndex
    val done = last && band.paired
    if (!done) SetupButton("Pair later", if (last) Modifier.weight(1f) else Modifier.width(128.dp), filled = false, onClick = leave)
    if (!last || done) SetupButton(clipPages[page].button, Modifier.weight(1f), onClick = if (last) leave else next)
}

@Composable
internal fun HelpSheet(h: Help, close: () -> Unit) = Sheet(close) {
    Column(Modifier.padding(horizontal = 8.dp).padding(top = 24.dp, bottom = 40.dp), Arrangement.spacedBy(12.dp)) {
        W(tr(h.title), 20.0, FontWeight.Bold)
        W(tr(h.text), 17.0, color = Palette.text2)
    }
}

/** The iPhone's waiting wheel: eight spokes. */
@Composable
private fun Waiting() = Turning {
    val c = Palette.text2.now
    Canvas(Modifier.size(20.dp)) {
        for (i in 0..7) rotate(45f * i) {
            drawLine(c.copy(alpha = 0.25f + 0.75f * i / 7), Offset(size.width / 2, 1.5.dp.toPx()), Offset(size.width / 2, 6.dp.toPx()), 2.dp.toPx(), StrokeCap.Round)
        }
    }
}
