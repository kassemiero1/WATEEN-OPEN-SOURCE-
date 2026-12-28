package com.wateen.app.alarm

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.TimeWheels
import com.wateen.shared.band.AlarmStrength
import com.wateen.shared.band.HapticPattern
import com.wateen.shared.band.Note
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.launch

/** What the alarm pages ask of the band and the phone. */
class AlarmTools(
    val band: Note? = null, val phone: Note? = null, val test: suspend (HapticPattern) -> Note = { Note("") }, val stop: suspend () -> Note = { Note("") }, val practise: () -> Unit = {},
    /** Nights saved, for the smart modes. */
    val nights: Int = 0, val listenOnly: Boolean = false, val buzzAllowed: Boolean = false,
    /** Asks for notifications before the phone's alarm or a reminder needs them. */
    val allow: () -> Unit = {}, /** Opens Android's page when it stands in the alarm's way. */ val fix: (() -> Unit)? = null,
)
val LocalAlarm = staticCompositionLocalOf { AlarmTools() }

@Composable @ReadOnlyComposable fun tr(n: Note): String = LocalWords.current.tr(n)

/** Strength, repeat and the phone's alarm (AlarmView.swift). */
@Composable
fun AlarmPage(now: Moment) = InnerPage("Alarm") {
    val c = LocalChoices.current
    val tools = LocalAlarm.current
    val scope = rememberCoroutineScope()
    val feel = LocalHapticFeedback.current
    var testing by remember { mutableStateOf(false) }
    var tried by remember(tools.band) { mutableStateOf<Note?>(null) }
    var pick by remember { mutableStateOf(false) }
    val cal = remember { Cal() }
    Column(Modifier.padding(top = 14.dp), Arrangement.spacedBy(16.dp)) {
        W(tr("A silent alarm on your wrist. Only you feel it."), 13.0, FontWeight.SemiBold, Palette.text2)
        Card {
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { CardTitle("Wake up", Icon.ALARM, Palette.sleep); Switch(c.alarmOn, Palette.sleep) { c.alarmOn = it } }
            Box(Modifier.graphicsAlpha(if (c.alarmOn || c.phoneAlarmOn) 1f else 0.45f)) { TimeWheels(c.alarmMinutes) { c.alarmMinutes = it } }
            val next = c.alarmTimes.next(now, cal)
            W(if (!c.alarmOn && !c.phoneAlarmOn) tr("Off") else if (next == null) "—" else tr("Rings %@, in %@", weekday(next, isArabic, false) + " " + next.clock, duration(next.since(now) / 60, isArabic)), 13.0, color = Palette.text2)
        }

        Title("Repeat", Modifier.padding(top = 10.dp))
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
            for (d in weekdays()) {
                val on = d in c.alarmDays
                val day = cal.addingDays(sunday, d - 1); val name = weekday(day, isArabic, false)
                Box(Modifier.weight(1f).height(40.dp).semantics { contentDescription = name; selected = on }.tap { c.alarmDays = if (on) c.alarmDays - d else c.alarmDays + d; feel.performHapticFeedback(HapticFeedbackType.SegmentTick) }, Alignment.Center) {
                    Box(Modifier.size(40.dp).background((if (on) Palette.sleep else Palette.raised).now, CircleShape), Alignment.Center) { W(letter(d), 15.0, FontWeight.SemiBold, if (on) Palette.onInk else Palette.text) }
                }
            }
        }
        W(tr(if (c.alarmDays.isEmpty()) "No days picked: it rings once." else "Wateen re-arms the band for each picked day."), 12.0, color = Palette.text3)

        Title("Vibration", Modifier.padding(top = 10.dp))
        Card {
            Segments(AlarmStrength.entries.map { it to it.title }, c.alarmStrength) { c.alarmStrength = it }
            WideButton(Icon.WAVEFORM, if (testing) "Buzzing…" else "Test on band", enabled = !testing) { scope.launch { testing = true; tried = tools.test(c.alarmStrength.pattern); testing = false } }
            (tried ?: tools.band)?.let { W(tr(it), 13.0, color = Palette.text2) }
        }

        Title("iPhone alarm", Modifier.padding(top = 10.dp))
        Card {
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Glyph(Icon.PHONE_RING, 26.dp, Palette.text); W(tr("Also ring the iPhone"), 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f))
                Switch(c.phoneAlarmOn, Palette.sleep) { if (it) tools.allow(); c.phoneAlarmOn = it }
            }
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                    W(tr("Don't stop until I'm up"), 15.0, FontWeight.SemiBold)
                    W(tr("Do three slow breaths in Wateen to end it. Until then the phone keeps ringing, and the band keeps buzzing while it's connected."), 12.0, color = Palette.text2)
                }
                Box(Modifier.graphicsAlpha(if (c.phoneAlarmOn) 1f else 0.5f)) { Switch(c.breathCheck, Palette.sleep) { if (c.phoneAlarmOn) c.breathCheck = it } }
            }
            if (c.phoneAlarmOn && c.breathCheck) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                    W(tr("Or wash your face"), 15.0, FontWeight.SemiBold)
                    W(tr(if (c.sinkCode.isEmpty()) "Pick something with a barcode by your sink. Scanning it also ends the alarm." else "Scanning your sink item also ends the alarm."), 12.0, color = Palette.text2)
                }
                Link(if (c.sinkCode.isEmpty()) "Set up" else "Remove") { if (c.sinkCode.isEmpty()) pick = true else c.sinkCode = "" }
            }
            W(tr("It follows the phone's alarm volume. Turn it up before bed."), 12.0, color = Palette.text3)
            tools.phone?.let { W(tr(it), 13.0, color = Palette.text2) }
            tools.fix?.let { Link("Open Settings", it) }
            Link("Try the breathing check", tools.practise)
        }

        if (tools.listenOnly && c.alarmOn) PendingNote(tr(if (tools.buzzAllowed) "Benchmark mode is on, so the band can't hold this alarm itself. Wateen buzzes it at wake-up time instead, if the band is connected to this iPhone."
            else "Benchmark mode is on, so Wateen won't buzz the band. Turn on \"Buzz during benchmark mode\" in Band alerts."))
        PendingNote(tr("The band holds the alarm itself, so it goes off even if your phone is in another room. It needs the band paired, which comes with the Bluetooth layer."))
    }
    if (pick) FullSheet { SinkScan(null, { pick = false }) { c.sinkCode = it; pick = false } }
}

@Composable
private fun Link(title: String, tap: () -> Unit) = Box(Modifier.tap(onClick = tap).padding(vertical = 4.dp)) { W(tr(title), 13.0, FontWeight.SemiBold, Palette.brand) }

private val sunday = Moment(1_798_000_000.0).let { m -> Cal().let { it.addingDays(m, 1 - it.weekday(m)) } }
/** One letter for a weekday, 1 is Sunday: S, ح. */
@Composable @ReadOnlyComposable private fun letter(day: Int) = (if (isArabic) "حنثرخجس" else "SMTWTFS")[day - 1].toString()
