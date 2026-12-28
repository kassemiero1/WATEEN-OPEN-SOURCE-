package com.wateen.app.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.wateen.app.band.BandAlertCenter
import com.wateen.app.design.*
import com.wateen.app.pages.FullSheet
import com.wateen.app.pages.InnerPage
import com.wateen.app.pages.LocalGo
import com.wateen.app.pages.Title
import com.wateen.shared.band.BandAlertKind
import com.wateen.shared.band.BuzzStyle
import com.wateen.shared.band.HapticPattern
import com.wateen.shared.band.Note
import kotlinx.coroutines.launch

// Settings > Band alerts (BandAlertsView.swift).

/** Null in picture tests. */
val LocalBandAlerts = staticCompositionLocalOf<BandAlertCenter?> { null }
/** Listen-only mode is on, and whether buzzes may still go out. */
class Listening(val on: Boolean, val buzz: Boolean, val change: (Boolean) -> Unit)
val LocalListening = staticCompositionLocalOf { Listening(false, false) {} }

private class Look(val title: String, val detail: String, val icon: Icon, val color: Tone)
private val looks = linkedMapOf(
    BandAlertKind.BEDTIME to Look("Wind-down", "30 minutes before bed, from your sleep goal and wake time.", Icon.BED, Palette.sleep),
    BandAlertKind.STRESS to Look("High stress", "When stress stays high for 10 minutes while you're still. At most once every 2 hours.", Icon.PULSE, Palette.ai),
    BandAlertKind.STRAIN_TARGET to Look("Strain target reached", "Once a day, when today's strain reaches your target.", Icon.FLAME_LINE, Palette.activity),
    BandAlertKind.WORKOUT to Look("Workout detected", "When Wateen finds a workout in your heart rate.", Icon.RUN, Palette.activity),
    BandAlertKind.LOW_BATTERY to Look("Low band battery", "When the band drops to 20%. Again only after it's charged.", Icon.BATTERY, Palette.alert),
)
private val styles = listOf(BuzzStyle.SINGLE to "One buzz", BuzzStyle.DOUBLE to "Two buzzes", BuzzStyle.TRIPLE to "Three buzzes", BuzzStyle.LONG to "Long buzz")

@Composable private fun Small(text: String, color: Tone = Palette.text2) = W(tr(text), 12.0, color = color)

@Composable
fun BandAlertsPage() = InnerPage("Band alerts") {
    val c = LocalChoices.current; val center = LocalBandAlerts.current; val listening = LocalListening.current; val tools = LocalSettings.current
    Column(verticalArrangement = Arrangement.spacedBy(22.dp)) {
        W(tr("Your band buzzes for Wateen's own alerts. Each one has its own pattern, so you know which it is without looking."), 13.0, color = Palette.text2)
        for ((kind, look) in looks) AlertCard(kind, look, center)
        W(tr("Quiet while you sleep: nothing buzzes between bedtime and your wake time. Wateen has to be connected to the band, so leave it in the background."), 12.0, color = Palette.text3)

        Title("Phone reminders")
        Card { Option("Band off your wrist", "A silent phone notification when the band is connected but hasn't felt your pulse for 10 minutes. Once, until you put it back on. Not while it charges.", c.on(Notice.OFF_WRIST, true), Icon.WATCH_OFF) { c.turn(Notice.OFF_WRIST, it); if (it) tools.notices() } }
        if (listening.on) {
            Title("Benchmark mode")
            Card { Option("Buzz during benchmark mode", "Benchmark mode keeps Wateen from writing to the band. This lets buzzes through, and nothing else. Night data and the Whoop app aren't touched.", listening.buzz, change = listening.change) }
        }
        Title("Double-tap")
        DoubleTap(center)
        Title("Try a pattern")
        PatternLab(center)
        val recent = center?.recent.orEmpty()
        if (recent.isNotEmpty()) {
            Title("Recent buzzes")
            Card(8.dp) {
                for (f in recent) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                    W(tr(looks.getValue(f.kind).title), 15.0, modifier = Modifier.weight(1f))
                    W(weekday(f.at, isArabic, true) + " " + timeText(f.at, isArabic), 13.0, color = Palette.text2, lines = 1)
                    if (!f.sent) Glyph(Icon.WARNING, 16.dp, Palette.caution)
                }
            }
        }
    }
}

@Composable
private fun Option(title: String, note: String, on: Boolean, icon: Icon? = null, change: (Boolean) -> Unit) = Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
    if (icon != null) Box(Modifier.width(26.dp), Alignment.Center) { Glyph(icon, 22.dp, Palette.alert, 1.6.dp) }
    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(tr(title), 15.0, FontWeight.SemiBold); Small(note) }
    Switch(on, Palette.brand, change)
}

@Composable
private fun AlertCard(kind: BandAlertKind, look: Look, center: BandAlertCenter?) = Card {
    val c = LocalChoices.current; val scope = rememberCoroutineScope()
    var said by remember { mutableStateOf<Note?>(null) }; var busy by remember { mutableStateOf(false) }; var open by remember { mutableStateOf(false) }
    val key = BandAlertCenter.onKey(kind); val on = c.on(key)
    Row(verticalAlignment = Alignment.CenterVertically) { CardTitle(look.title, look.icon, look.color, Modifier.weight(1f)); Switch(on, look.color) { c.turn(key, it) } }
    W(tr(look.detail), 13.0, color = Palette.text2)
    if (!on) return@Card
    val style = c.buzz(kind)
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        Row(Modifier.tap(tr("Pattern")) { open = true }.heightIn(min = 44.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { W(tr(styles.first { it.first == style }.second), 17.0); Glyph(Icon.UP_DOWN, 13.dp, Palette.text, 2.dp) }
        Box(Modifier.width(110.dp), Alignment.Center) { SecondaryButton(if (busy) "Buzzing…" else "Test", !busy && center != null) { scope.launch { busy = true; said = center?.test(kind); busy = false } } }
    }
    said?.let { W(LocalWords.current.tr(it), 12.0, color = Palette.text2) }
    if (open) FullSheet { Sheet({ open = false }) { Column(Modifier.fillMaxWidth()) {
        for ((s, name) in styles) Row(Modifier.fillMaxWidth().tap { c.buzz(kind, s); open = false }.heightIn(min = 50.dp), verticalAlignment = Alignment.CenterVertically) { W(tr(name), 17.0, modifier = Modifier.weight(1f)); if (s == style) Glyph(Icon.CHECK, 16.dp, Palette.recoveryHigh, 2.4.dp) }
    } } }
}

@Composable
private fun DoubleTap(center: BandAlertCenter?) = Card {
    val scope = rememberCoroutineScope()
    var said by remember { mutableStateOf<Note?>(null) }; var open by remember { mutableStateOf(false) }
    val learned = center?.learned != null
    CardTitle("Double-tap to stop", Icon.TAP, Palette.brand)
    W(tr(if (learned) "Learned. A double-tap stops a buzz and a ringing iPhone alarm." else "Teach Wateen your band's double-tap. Then a double-tap stops a buzz and a ringing iPhone alarm."), 13.0, color = Palette.text2)
    when (center?.phase ?: BandAlertCenter.Learning.IDLE) {
        BandAlertCenter.Learning.STILL -> W(tr("The band is buzzing. Keep still, don't tap."), 15.0, FontWeight.SemiBold)
        BandAlertCenter.Learning.TAPPING -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { Glyph(Icon.TAP, 20.dp, Palette.brand); W(tr("Now double-tap the band, 3 times."), 15.0, FontWeight.SemiBold) }
        BandAlertCenter.Learning.IDLE -> Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box { PrimaryButton(if (learned) "Learn again" else "Learn double-tap") { scope.launch { said = center?.learn() } } }
            if (learned) Box { SecondaryButton("Forget") { center?.forget(); said = null } }
        }
    }
    said?.let { W(LocalWords.current.tr(it), 12.0, color = Palette.text2) }
    center?.lastTap?.let { W(tr("Last double-tap: %@", timeText(it, isArabic)), 12.0, color = Palette.text3) }
    if (!center?.log.isNullOrEmpty()) {
        Row(Modifier.fillMaxWidth().tap { open = !open }.heightIn(min = 36.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) { W(tr("What the band sent"), 13.0); Glyph(if (open) Icon.DOWN else Icon.FORWARD, 12.dp, Palette.text2) }
        if (open) LeftToRight { Column(Modifier.fillMaxWidth()) { for (l in center!!.log) W(l, 12.0, color = Palette.text2, asTyped = true) } }
    }
}

/** Plays any effect numbers on the band, for 5 seconds at most. */
@Composable
private fun PatternLab(center: BandAlertCenter?) = Card {
    val scope = rememberCoroutineScope()
    var effects by remember { mutableStateOf("47, 152") }; var repeats by remember { mutableIntStateOf(1) }
    var said by remember { mutableStateOf<Note?>(null) }; var busy by remember { mutableStateOf(false) }
    W(tr("Effect numbers (0 to 251, up to 8). Wateen sends stop after 5 seconds."), 13.0, color = Palette.text2)
    LeftToRight { Field(effects, "47, 152", Modifier.fillMaxWidth().background(Palette.raised.now, RoundedCornerShape(10.dp)).padding(10.dp), keyboard = KeyboardType.Text) { effects = it } }
    StepLine(tr("Repeats: %lld", repeats), "", if (repeats > 0) ({ repeats-- }) else null, if (repeats < 7) ({ repeats++ }) else null)
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Box { PrimaryButton(if (busy) "Buzzing…" else "Play", !busy) {
            val typed = effects.split(',', ' ').filter { it.isNotBlank() }.map { it.toIntOrNull() }
            if (typed.isEmpty() || typed.size > 8 || typed.any { it == null || it !in 0..251 }) said = Note("Those numbers aren't valid.")
            else if (center != null) scope.launch { busy = true; said = center.said(center.play(HapticPattern(typed.filterNotNull(), repeats = repeats), 5.0), "Played."); busy = false }
        } }
        Box { SecondaryButton("Stop") { scope.launch { center?.stop() } } }
    }
    said?.let { W(LocalWords.current.tr(it), 12.0, color = Palette.text2) }
}
