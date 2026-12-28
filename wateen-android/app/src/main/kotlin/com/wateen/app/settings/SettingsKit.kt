package com.wateen.app.settings

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wateen.app.design.*
import com.wateen.app.pages.FullSheet
import com.wateen.app.pages.InnerPage
import com.wateen.app.pages.TallSheet
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

// WhoopSettingsKit.swift and TimeField.swift.

val settingsFill = Tone(0xF0F1F3, 0x2E3237)
private val shape = RoundedCornerShape(12.dp)

@Composable
fun SettingsPage(title: String, content: @Composable ColumnScope.() -> Unit) = InnerPage(tr(title), side = 20.dp) {
    Column(Modifier.padding(top = 22.dp).imePadding(), Arrangement.spacedBy(26.dp), content = content)
}

@Composable
fun SettingsGroup(title: String, note: String? = null, content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) {
    Caps(tr(title), 13.0, Palette.text2, Modifier.semantics { heading() })
    content()
    if (note != null) SettingsNote(note)
}

@Composable fun SettingsNote(text: String) = W(tr(text), 15.0, color = Palette.body)

@Composable
fun ToggleRow(title: String, on: Boolean, note: String? = null, change: (Boolean) -> Unit) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) {
    Row(Modifier.fillMaxWidth().heightIn(min = 31.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Caps(tr(title), 14.0, modifier = Modifier.weight(1f)); Switch(on, Palette.recoveryHigh, change) }
    if (note != null) SettingsNote(note)
}

@Composable
fun ValueBox(title: String, modifier: Modifier = Modifier, trailing: @Composable () -> Unit) =
    Row(modifier.fillMaxWidth().background(settingsFill.now, shape).heightIn(min = 56.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Caps(tr(title), 13.0, modifier = Modifier.weight(1f), lines = 2, shrinkTo = 0.8); trailing()
    }

@Composable fun InfoRow(title: String, value: String) = ValueBox(title, Modifier.semantics(mergeDescendants = true) {}) { W(value, 16.0, FontWeight.Medium, Palette.text2, face = Face.NUMBER, lines = 1) }

/** Opens a list of the choices. */
@Composable
fun <T> MenuRow(title: String, picked: T, options: List<Pair<T, String>>, pick: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    ValueBox(title, Modifier.tap(tr(title)) { open = true }) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { W(tr(options.firstOrNull { it.first == picked }?.second ?: ""), 16.0, FontWeight.Medium); Glyph(Icon.UP_DOWN, 13.dp, Palette.text2, 2.dp) }
    }
    if (open) FullSheet { Sheet({ open = false }) {
        Column(Modifier.fillMaxWidth().padding(bottom = 12.dp)) {
            Caps(tr(title), 12.0, Palette.text2, Modifier.padding(bottom = 6.dp))
            for ((v, name) in options) Row(Modifier.fillMaxWidth().tap { open = false; pick(v) }.heightIn(min = 50.dp), verticalAlignment = Alignment.CenterVertically) {
                W(tr(name), 17.0, if (v == picked) FontWeight.SemiBold else FontWeight.Normal, modifier = Modifier.weight(1f)); if (v == picked) Glyph(Icon.CHECK, 16.dp, Palette.recoveryHigh, 2.4.dp)
            }
        }
    } }
}

@Composable
private fun RoundKey(icon: Icon, label: String, enabled: Boolean, tap: () -> Unit) =
    Box(Modifier.size(34.dp).alpha(if (enabled) 1f else 0.4f).tap(label, enabled, onClick = tap).background(Palette.text.now.copy(alpha = 0.10f), CircleShape), Alignment.Center) { Glyph(icon, 13.dp, Palette.text, 2.4.dp) }

/** A number with − and + on either side. */
@Composable
fun StepRow(title: String, value: Double, range: ClosedFloatingPointRange<Double>, step: Double = 1.0, format: @Composable (Double) -> String, change: (Double) -> Unit) = ValueBox(title) {
    RoundKey(Icon.MINUS, tr("Less"), value > range.start) { change(maxOf(range.start, value - step)) }
    Box(Modifier.widthIn(min = 70.dp), Alignment.Center) { W(format(value), 16.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1) }
    RoundKey(Icon.PLUS, tr("More"), value < range.endInclusive) { change(minOf(range.endInclusive, value + step)) }
}

/** A text field in a filled box with its caps label above. */
@Composable
fun FieldRow(title: String, text: String, placeholder: String = "", keyboard: KeyboardType = KeyboardType.Text, change: (String) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
    if (title.isNotEmpty()) Caps(tr(title), 12.0, Palette.text2)
    Field(text, placeholder, Modifier.fillMaxWidth().background(settingsFill.now, shape).heightIn(min = 52.dp).padding(horizontal = 16.dp, vertical = 14.dp), keyboard = keyboard, change = change)
}

@Composable
fun Field(text: String, placeholder: String, modifier: Modifier = Modifier, size: Double = 17.0, lines: Int = 1, keyboard: KeyboardType = KeyboardType.Text, change: (String) -> Unit) {
    val hint = tr(placeholder)
    BasicTextField(text, change, modifier.semantics { contentDescription = hint }, singleLine = lines == 1, maxLines = lines, keyboardOptions = KeyboardOptions(keyboardType = keyboard),
        textStyle = TextStyle(Palette.text.now, size.sp, fontFamily = LocalFonts.current.text), cursorBrush = SolidColor(Palette.brand.now)) { field ->
        Box { if (text.isEmpty()) W(hint, size, color = Palette.text3, lines = lines); field() }
    }
}

@Composable
fun OutlinedPill(title: String, color: Tone = Palette.text, enabled: Boolean = true, tap: () -> Unit) =
    Box(Modifier.fillMaxWidth().alpha(if (enabled) 1f else 0.4f).tap(enabled = enabled, onClick = tap).border(1.5.dp, color.now.copy(alpha = 0.8f), CircleShape).heightIn(min = 52.dp).padding(horizontal = 16.dp), Alignment.Center) {
        Caps(tr(title), 13.0, color, align = TextAlign.Center)
    }

/** Side-by-side caps choices in filled boxes, the picked one outlined. */
@Composable
fun <T> ChoiceChips(picked: T, options: List<Pair<T, String>>, pick: (T) -> Unit) = Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    for ((v, name) in options) Box(Modifier.weight(1f).semantics { selected = v == picked }.tap { pick(v) }.background(settingsFill.now, shape).border(2.dp, if (v == picked) Palette.recoveryHigh.now else androidx.compose.ui.graphics.Color.Transparent, shape).heightIn(min = 48.dp).padding(horizontal = 4.dp), Alignment.Center) {
        Caps(tr(name), 12.0, align = TextAlign.Center)
    }
}

/** A row of a list that opens something. */
@Composable
fun PickRow(title: String, detail: String, on: Boolean, color: Tone = Palette.recoveryHigh, tap: () -> Unit) =
    Row(Modifier.fillMaxWidth().semantics { selected = on }.tap(onClick = tap).background(settingsFill.now, shape).border(2.dp, if (on) color.now else androidx.compose.ui.graphics.Color.Transparent, shape).heightIn(min = 64.dp).padding(horizontal = 18.dp, vertical = 14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) { Caps(tr(title), 13.0); W(tr(detail), 14.0, color = Palette.text2) }
        if (on) Glyph(Icon.CHECK, 15.dp, color, 2.6.dp)
    }

/** 7:00 AM for minutes after midnight. */
@Composable @ReadOnlyComposable fun minuteText(minutes: Int): String = timeText(Cal().startOfDay(Moment(1_798_000_000.0)) + minutes * 60.0, isArabic)

/** A label and a time in a pill; tapping it opens wheels. */
@Composable
fun TimeField(title: String, minutes: Int, size: Double = 15.0, change: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        W(tr(title), size, modifier = Modifier.weight(1f))
        Box(Modifier.tap(tr(title)) { open = true }.background(Palette.raised.now, CircleShape).padding(horizontal = 12.dp, vertical = 7.dp)) { W(minuteText(minutes), size, lines = 1) }
    }
    if (open) FullSheet { TimeSheet(title, minutes, change) { open = false } }
}

@Composable
fun TimeSheet(title: String, minutes: Int, change: (Int) -> Unit, close: () -> Unit) = Sheet(close) {
    Column(Modifier.fillMaxWidth().padding(bottom = 12.dp), Arrangement.spacedBy(8.dp)) {
        Box(Modifier.fillMaxWidth()) {
            W(tr(title), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center))
            Box(Modifier.align(Alignment.CenterEnd).tap(onClick = close).padding(6.dp)) { W(tr("Done"), 17.0, FontWeight.SemiBold, Palette.brand) }
        }
        TimeWheels(minutes, change)
    }
}

/** Hour, minute and AM/PM wheels, left to right in both languages like a clock. */
@Composable
fun TimeWheels(minutes: Int, change: (Int) -> Unit) = LeftToRight {
    val now by rememberUpdatedState(minutes)
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(18.dp, Alignment.CenterHorizontally)) {
        Wheel((1..12).map { "$it" }, (minutes / 60 + 11) % 12, Modifier.width(95.dp)) { change(((it + 1) % 12 + if (now >= 720) 12 else 0) * 60 + now % 60) }
        Wheel((0..59).map { it.toString().padStart(2, '0') }, minutes % 60, Modifier.width(95.dp)) { change(now / 60 * 60 + it) }
        Wheel(listOf(tr("AM"), tr("PM")), if (minutes >= 720) 1 else 0, Modifier.width(95.dp)) { change(now % 720 + it * 720) }
    }
}

/** A drum like the iPhone's: the middle row is picked, and the others turn away above and below it. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun Wheel(options: List<String>, at: Int, modifier: Modifier = Modifier, pick: (Int) -> Unit) {
    val state = rememberLazyListState(at.coerceIn(options.indices))
    val row = 31.dp; val radius = 91.dp; val high = 216.dp
    val px = with(LocalDensity.current) { row.toPx() }
    LaunchedEffect(state.isScrollInProgress) { if (!state.isScrollInProgress) { val i = state.firstVisibleItemIndex + if (state.firstVisibleItemScrollOffset > px / 2) 1 else 0; if (i != at && i in options.indices) pick(i) } }
    LaunchedEffect(at) { if (!state.isScrollInProgress && state.firstVisibleItemIndex != at) state.scrollToItem(at.coerceIn(options.indices)) }
    Box(modifier.height(high), Alignment.Center) {
        Box(Modifier.fillMaxWidth().height(row).background(Palette.text.now.copy(alpha = 0.07f), CircleShape))
        LazyColumn(Modifier.fillMaxSize().semantics { stateDescription = options[at.coerceIn(options.indices)] }, state, PaddingValues(vertical = (high - row) / 2), flingBehavior = rememberSnapFlingBehavior(state)) {
            itemsIndexed(options) { i, name ->
                Box(Modifier.fillMaxWidth().height(row).graphicsLayer {
                    val away = i - state.firstVisibleItemIndex - state.firstVisibleItemScrollOffset / px
                    val turn = (away * 0.34f).coerceIn(-1.57f, 1.57f)
                    translationY = radius.toPx() * sin(turn) - away * px
                    scaleY = cos(turn); alpha = if (abs(away) < 1) 1f - 0.5f * abs(away) else 0.5f * cos(turn)
                }, Alignment.Center) { W(name, 21.0, face = Face.NUMBER, lines = 1, shrinkTo = 0.6) }
            }
        }
    }
}

/** − value + inside a card, as the iPhone's own stepper. */
@Composable
fun StepLine(title: String, value: String, down: (() -> Unit)?, up: (() -> Unit)?) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
    W(tr(title), 15.0, modifier = Modifier.weight(1f)); W(value, 15.0, color = Palette.text2, lines = 1)
    Row(Modifier.size(94.dp, 32.dp).background(Tone(0x787880, 0x787880, 0.12f, 0.24f).now, CircleShape), verticalAlignment = Alignment.CenterVertically) {
        for ((icon, act) in listOf(Icon.MINUS to down, Icon.PLUS to up)) {
            if (icon == Icon.PLUS) Box(Modifier.size(1.dp, 18.dp).background(Palette.separator.now))
            Box(Modifier.weight(1f).fillMaxHeight().alpha(if (act == null) 0.3f else 1f).tap(tr(if (icon == Icon.PLUS) "More" else "Less"), act != null) { act?.invoke() }, Alignment.Center) { Glyph(icon, 14.dp, Palette.text, 2.2.dp) }
        }
    }
}

/** 7.5 → "7h 30m". */
@Composable @ReadOnlyComposable fun hoursText(h: Double) = duration((h * 60).roundedInt().toDouble(), isArabic)
