package com.wateen.app.settings

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wateen.app.band.BandState
import com.wateen.app.band.Phase
import com.wateen.app.design.*
import com.wateen.shared.band.Coverage
import com.wateen.shared.band.LockDetector
import com.wateen.shared.band.SyncStatus
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt

// Device settings (BandView.swift). Not here yet: the device guide, band alerts, the membership calendar, exporting and replaying raw files.

/** What the page can do. */
class DeviceActions(
    val close: () -> Unit = {}, val search: () -> Unit = {}, val pair: (String) -> Unit = {}, val connect: () -> Unit = {}, val disconnect: () -> Unit = {},
    val sync: () -> Unit = {}, val listenOnly: (Boolean) -> Unit = {}, val forget: () -> Unit = {}, val erase: () -> Unit = {}, val rename: (String) -> Unit = {},
    val shareLog: () -> Unit = {}, val answerMembership: (listen: Boolean) -> Unit = {},
)

/** [night] is what the last 24 hours hold, for the first test. [owner] is the person's first name. */
data class DeviceInfo(val state: BandState, val name: String?, val askMembership: Boolean, val storage: String, val night: Coverage?, val owner: String? = null)

private enum class Asking { FORGET, ERASE, NAME }

@Composable
fun DeviceSettings(d: DeviceInfo, act: DeviceActions, startAdvanced: Boolean = false) = Page {
    var advanced by rememberSaveable { mutableStateOf(startAdvanced) }
    var asking by remember { mutableStateOf<Asking?>(null) }
    val s = d.state
    Column(Modifier.belowStatusBar()) {
        Box(Modifier.fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) {
            Box(Modifier.align(Alignment.CenterStart).size(44.dp).offset((-12).dp).tap(tr("Close"), onClick = act.close), Alignment.Center) { Glyph(Icon.CLOSE, 20.dp, Palette.text, 2.2.dp) }
            Caps(tr("Device settings"), 15.0, modifier = Modifier.align(Alignment.Center))
        }
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).navigationBarsPadding().padding(bottom = 40.dp), Arrangement.spacedBy(16.dp)) {
            if (s.paired) Header(d, advanced, { advanced = it }) { asking = Asking.NAME } else Unpaired()
            s.band.problem?.let { note ->
                Card { Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { Glyph(Icon.WARNING, 20.dp, Palette.caution); W(LocalWords.current.tr(note), 15.0) } }
            }
            (s.phase as? Phase.Unavailable)?.let { Card { W(LocalWords.current.tr(it.why), 15.0) } }
            when {
                !s.paired -> PairCard(s, act)
                advanced -> Advanced(d, act) { asking = it }
                else -> Status(d, act)
            }
        }
    }
    when (asking) {
        Asking.FORGET -> Question("Forget this band?", "Your data stays on this phone. To pair again, also unpair it in the phone's Bluetooth settings.", "Forget", true, { asking = null }, onConfirm = act.forget)
        Asking.ERASE -> Question("Erase all band data on this iPhone?", "Nights, baselines and raw files are deleted. This can't be undone.", "Erase", true, { asking = null }, onConfirm = act.erase)
        Asking.NAME -> {
            var draft by remember { mutableStateOf(d.name ?: "") }
            Question("Band name", null, "Save", false, { asking = null }, extra = {
                BasicTextField(draft, { draft = it }, Modifier.fillMaxWidth().background(Palette.track.now, RoundedCornerShape(10.dp)).padding(12.dp), singleLine = true,
                    textStyle = TextStyle(Palette.text.now, 16.sp), cursorBrush = SolidColor(Palette.brand.now))
            }) { act.rename(draft.trim()) }
        }
        null -> {}
    }
}

private fun batteryColor(b: Double) = if (b < 20) Palette.recoveryLow else if (b < 60) Tone(0xF5D63D, 0xF5D63D) else Palette.recoveryHigh

@Composable
private fun BandPicture(height: Int) {
    val assets = LocalContext.current.assets
    val picture = remember { assets.open("band.png").use(BitmapFactory::decodeStream).asImageBitmap() }
    Image(picture, null, Modifier.offset((-16).dp).height(height.dp), contentScale = ContentScale.FillHeight)
}

@Composable
private fun Header(d: DeviceInfo, advanced: Boolean, open: (Boolean) -> Unit, rename: () -> Unit) = Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(22.dp)) {
    val s = d.state
    val on = s.phase == Phase.Connected
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(6.dp)) {
            Caps(tr(if (on) "Connected to" else "Paired with"), 12.0, if (on) Palette.recoveryHigh else Palette.text2)
            Row(Modifier.tap(tr("Rename the band"), onClick = rename), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Caps(d.name ?: d.owner?.let { tr("%@'s WHOOP", it) } ?: "WHOOP", 19.0, lines = 1, shrinkTo = 0.7)
                Glyph(Icon.PENCIL, 17.dp, Palette.text)
            }
        }
        Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Caps(tr("Last sync"), 11.0, Palette.text2)
                val last = s.band.lastSync
                W(if (last == null) "—" else if (Cal().sameDay(last, Moment.now())) last.clock else last.dateAndTime, 15.0, FontWeight.Bold, face = Face.NUMBER)
            }
            Glyph(if (s.band.lastSync == null) Icon.CLOUD_OFF else Icon.CLOUD_CHECK, 30.dp, Palette.text, 1.8.dp)
        }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(34.dp)) { Tab("Status", !advanced) { open(false) }; Tab("Advanced", advanced) { open(true) } }
    if (!advanced) LeftToRight {
        val level = s.band.battery
        val described = tr("Battery") + " " + (level?.let { "${it.roundedInt()}%" } ?: "—")
        val caption = if (s.band.charging) tr("Charging") else "WHOOP 5.0"
        Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            BandPicture(300)
            Row(Modifier.clearAndSetSemantics { contentDescription = described }, Arrangement.spacedBy(18.dp), Alignment.Bottom) {
                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(1.dp)) {
                        W(level?.roundedInt()?.toString() ?: "—", 44.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER)
                        if (level != null) W("%", 20.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER)
                    }
                    Caps(caption, 13.0, Palette.text2)
                }
                Box(Modifier.size(6.dp, 150.dp).background(Palette.text3.now.copy(alpha = 0.35f), CircleShape), Alignment.BottomCenter) {
                    if (level != null) Box(Modifier.width(6.dp).fillMaxHeight((level / 100).coerceIn(0.0, 1.0).toFloat()).background(batteryColor(level).now, CircleShape))
                }
            }
        }
    }
}

@Composable
private fun Tab(title: String, on: Boolean, click: () -> Unit) =
    Box(Modifier.heightIn(min = 44.dp).tap(onClick = click), Alignment.Center) {
        Column(Modifier.width(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
            Caps(tr(title), 13.0, if (on) Palette.text else Palette.text2, lines = 1)
            Box(Modifier.fillMaxWidth().height(2.5.dp).background(if (on) Palette.text.now else Palette.text.now.copy(alpha = 0f)))
        }
    }

@Composable
private fun Unpaired() = Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(6.dp)) {
    Caps(tr("Not paired"), 12.0, Palette.text2)
    Caps("WHOOP 5.0", 19.0)
    LeftToRight { Box(Modifier.fillMaxWidth().padding(top = 10.dp)) { BandPicture(260) } }
}

@Composable
private fun PairCard(s: BandState, act: DeviceActions) = Card {
    CardTitle("Pair your Whoop 5.0", Icon.WAVES, Palette.activity)
    W(tr("Put the band in pairing mode (blinking blue light) and keep it close to this iPhone."), 13.0, color = Palette.text2)
    for (f in s.found) Row(Modifier.fillMaxWidth().tap { act.pair(f.id) }.padding(vertical = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Glyph(Icon.WAVES_RIGHT, 18.dp, Palette.activity)
        W(f.name, 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f))
        W(tr("Pair"), 13.0, FontWeight.SemiBold, Palette.activity)
    }
    val searching = s.phase == Phase.Scanning
    SecondaryButton(if (searching) "Searching…" else "Search for bands", !searching, act.search)
}

@Composable
private fun Line(label: String, value: String?) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) {
    W(tr(label), 15.0, color = Palette.text2, modifier = Modifier.alignByBaseline())
    W(value ?: "—", 15.0, FontWeight.SemiBold, if (value == null) Palette.text3 else Palette.text, Modifier.weight(1f).alignByBaseline(), align = TextAlign.End)
}

@Composable
private fun Status(d: DeviceInfo, act: DeviceActions) {
    val s = d.state
    val b = s.band
    if (d.askMembership) Column(Modifier.fillMaxWidth().card().padding(horizontal = 20.dp, vertical = 18.dp), Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { WateenMark(22.dp); Caps(tr("Whoop membership"), 12.0, spread = 0.12) }
        W(tr("Did you activate the Whoop membership?"), 15.0, FontWeight.SemiBold)
        W(tr("While it's active, Wateen should only listen, so the Whoop app scores every night."), 13.0, color = Palette.text2)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f, fill = false)) { PrimaryButton("Yes, keep listening") { act.answerMembership(true) } }
            Box(Modifier.weight(1f, fill = false)) { SecondaryButton("No Whoop app") { act.answerMembership(false) } }
        }
    }
    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(tr("Benchmark mode"), 15.0, FontWeight.SemiBold); W(tr("For the Whoop membership month"), 12.0, color = Palette.text2) }
            Switch(b.listenOnly, change = act.listenOnly)
        }
        W(tr(if (b.listenOnly) "Wateen only listens: it records live heart rate next to the Whoop app and sends nothing to the band. It never downloads or clears history, so Whoop scores every night and you can compare. Turn on \"Broadcast Heart Rate\" in the Whoop app so the live stream is available."
            else "Wateen talks to the band itself and downloads history, which removes it from the band. Don't use this while the Whoop app is scoring your nights."), 12.0, color = Palette.text2)
    }
    Card {
        Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
            Glyph(Icon.HEART, 26.dp, Palette.heartRate)
            Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                W(b.bpm?.let { tr("%lld bpm", it) } ?: "—", 22.0, FontWeight.Bold)
                W(tr("Live heart rate"), 12.0, color = Palette.text2)
                if (b.bpm == null) W(tr(when (s.phase) {
                    is Phase.Unavailable -> "Bluetooth is off or not allowed for Wateen."
                    Phase.Idle -> "Wateen isn't connected to the band right now."
                    Phase.Scanning, Phase.Connecting -> "Connecting to the band…"
                    Phase.Connected -> "Connected, but the band isn't sending heart rate. Check the band is on your wrist, and in the Whoop app that Broadcast Heart Rate is on."
                }), 12.0, color = Palette.text3)
            }
            Box(Modifier.background(Palette.raised.now, RoundedCornerShape(6.dp)).padding(horizontal = 6.dp, vertical = 2.dp)) { W(tr("Measured"), 11.0, FontWeight.Bold) }
        }
    }
    Card {
        CardTitle("Sync", Icon.SYNC, Palette.recoveryHigh)
        Line("Status", when (val y = b.sync) {
            SyncStatus.Idle -> tr("Idle")
            is SyncStatus.Syncing -> tr("Syncing, %lld seconds saved", y.records)
            is SyncStatus.Done -> tr("Done, %lld seconds saved", y.records)
            is SyncStatus.Failed -> LocalWords.current.tr(y.why)
        })
        Line("Last sync", b.lastSync?.dateAndTime)
        SecondaryButton("Sync now", s.phase == Phase.Connected && !b.listenOnly, act.sync)
    }
    d.night?.let { n ->
        Card {
            CardTitle("Test night", Icon.MOON, Palette.sleep)
            W(tr("The last 24 hours saved on this phone. For the first test only."), 12.0, color = Palette.text2)
            Line("First", n.first?.dateAndTime)
            Line("Last", n.last?.dateAndTime)
            Line("From the band's memory", length(n.stored))
            Line("Seconds with a pulse", length(n.withPulse))
            Line("Missing in gaps", length(n.missing.toInt()))
            SecondaryButton("Connection log", onClick = act.shareLog)
        }
    }
}

private fun length(seconds: Int) = "%d:%02d:%02d".format(java.util.Locale.ROOT, seconds / 3600, seconds / 60 % 60, seconds % 60)

private val actionFill = Tone(0xF0F1F3, 0x2E3237)

@Composable
private fun Action(title: String, icon: Icon, helper: String, danger: Boolean = false, enabled: Boolean = true, click: () -> Unit) = Column(Modifier.alpha(if (enabled) 1f else 0.4f), Arrangement.spacedBy(8.dp)) {
    val color = if (danger) Palette.recoveryLow else Palette.text
    Row(Modifier.fillMaxWidth().heightIn(min = 54.dp).tap(enabled = enabled, onClick = click).background(actionFill.now, RoundedCornerShape(6.dp)).padding(horizontal = 18.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        Box(Modifier.width(26.dp), Alignment.Center) { Glyph(icon, 21.dp, color, 1.7.dp) }
        Caps(tr(title), 13.5, color)
    }
    W(tr(helper), 14.0, color = Palette.body)
}

@Composable
private fun Advanced(d: DeviceInfo, act: DeviceActions, ask: (Asking) -> Unit) {
    val s = d.state
    val b = s.band
    val on = s.phase == Phase.Connected
    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            CardTitle("Whoop 5.0", Icon.WATCH, Palette.activity, Modifier.weight(1f))
            val dot = when (s.phase) { Phase.Connected -> Palette.recoveryHigh; Phase.Connecting, Phase.Scanning -> Palette.caution; else -> Palette.text3 }
            Box(Modifier.size(8.dp).background(dot.now, CircleShape))
        }
        Line("Connection", tr(when (s.phase) {
            Phase.Connected -> "Connected"; Phase.Connecting -> "Waiting for the band"; Phase.Scanning -> "Searching"; Phase.Idle -> "Not connected"; is Phase.Unavailable -> "Bluetooth unavailable"
        }))
        val comma = if (isArabic) "، " else ", "
        Line("Battery", b.battery?.let { "${it.roundedInt()}%" + if (b.charging) comma + tr("charging") else "" })
        Line("Firmware", b.firmware)
        Line("Serial", b.serialSuffix?.let { tr("ending %@", it) })
        Line("Data", tr(when (b.lock) { LockDetector.State.Unknown -> "Checking"; LockDetector.State.Unlocked -> "History available"; is LockDetector.State.Locked -> "Live heart rate only" }))
        if (com.wateen.shared.band.FirmwareVersion.parse(b.firmware)?.mayNeedToken == true)
            W(tr("Firmware 50.43 and later may hold back history until the official app has set the band up. Wateen never forges or copies that token. Live heart rate keeps working either way."), 12.0, color = Palette.text3)
    }
    Action(if (on) "Disconnect" else "Connect", Icon.WAVES, if (on) "Stop talking to the band until you connect again. Nothing is deleted." else "Connect to your band again.") { if (on) act.disconnect() else act.connect() }
    Action("Sync now", Icon.SYNC, if (b.listenOnly) "Off in Benchmark mode: Wateen only listens." else "Download what the band has stored since the last sync.", enabled = on && !b.listenOnly, click = act.sync)
    Card {
        CardTitle("Raw data", Icon.DOCUMENT, Palette.ai)
        W(tr("Every frame from the band is kept on this iPhone so the algorithms can be checked and improved. Hello replies and console text are never saved, because they hold the serial and session token. %@", d.storage), 13.0, color = Palette.text2)
    }
    Action("Unpair device", Icon.MINUS_CIRCLE, "Forget the band on this phone. Your data stays. To pair again, also unpair it in the phone's Bluetooth settings.", danger = true) { ask(Asking.FORGET) }
    Action("Erase band data", Icon.TRASH, "Delete the nights, baselines and raw files on this iPhone. This can't be undone.", danger = true) { ask(Asking.ERASE) }
}
