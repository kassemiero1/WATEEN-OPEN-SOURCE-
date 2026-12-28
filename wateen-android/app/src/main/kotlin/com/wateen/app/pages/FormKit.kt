package com.wateen.app.pages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wateen.app.design.*
import com.wateen.app.settings.Field
import com.wateen.app.settings.Wheel
import com.wateen.shared.intake.typedNumber
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// The iPhone's own grouped forms: rounded white groups on grey, with Cancel and the action in the bar.

val formGround = Tone(0xF2F2F7, 0x1C1C1E)
val formCell = Tone(0xFFFFFF, 0x2C2C2E)
private val pill = Tone(0x767680, 0x767680, 0.12f, 0.24f)

/** The word keys of a sheet's bar, each in its own pill. */
@Composable
fun BarWord(word: String, modifier: Modifier = Modifier, bold: Boolean = false, enabled: Boolean = true, tap: () -> Unit) =
    Box(modifier.height(44.dp).shadow(if (LocalDark.current) 0.dp else 6.dp, CircleShape, ambientColor = hex(0x000000).copy(alpha = 0.2f), spotColor = hex(0x000000).copy(alpha = 0.2f)).tap(enabled = enabled, onClick = tap).background(formCell.now, CircleShape).padding(horizontal = 16.dp), Alignment.Center) {
        W(tr(word), 17.0, if (bold) FontWeight.SemiBold else FontWeight.Normal, if (enabled) Palette.brand else Palette.text3, lines = 1)
    }

/** [leave]: the word on the start side. With [back] it is an arrow instead. [below] stays under the bar. */
@Composable
fun FormSheet(title: String, close: () -> Unit, leave: String = "Cancel", action: String? = null, enabled: Boolean = true, share: Float = 0.94f, back: (() -> Unit)? = null, busy: Boolean = false, gap: Dp = 22.dp,
              below: @Composable ColumnScope.() -> Unit = {}, onAction: () -> Unit = {}, content: @Composable ColumnScope.() -> Unit) = FixedSheet(close, share, page = false) {
    Column(Modifier.fillMaxSize().background(formGround.now).imePadding()) { FormBody(title, back ?: close, leave, back != null, action, enabled, busy, gap, below, onAction, content) }
}

@Composable
fun ColumnScope.FormBody(title: String, close: () -> Unit, leave: String, arrow: Boolean, action: String?, enabled: Boolean, busy: Boolean, gap: Dp, below: @Composable ColumnScope.() -> Unit, onAction: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    Box(Modifier.fillMaxWidth().padding(top = 16.dp).height(44.dp).padding(horizontal = 16.dp)) {
        if (arrow) BarButton(Icon.BACK, tr("Back"), tap = close) else if (leave.isNotEmpty()) BarWord(leave, tap = close)
        Box(Modifier.align(Alignment.Center).padding(horizontal = 90.dp).semantics { heading() }) { W(tr(title), 17.0, FontWeight.SemiBold, lines = 1, shrinkTo = 0.7) }
        if (action != null) { if (busy) Box(Modifier.align(Alignment.CenterEnd).size(44.dp), Alignment.Center) { com.wateen.app.home.Turning { Glyph(Icon.SYNC, 19.dp, Palette.text2) } } else BarWord(action, Modifier.align(Alignment.CenterEnd), true, enabled, onAction) }
    }
    below()
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(top = 22.dp), Arrangement.spacedBy(gap)) { content(); Spacer(Modifier.aboveNavigation().height(24.dp)) }
}

@Composable
fun FormHeader(text: String) = W(tr(text), 17.0, FontWeight.SemiBold, Palette.text2, Modifier.padding(start = 16.dp, bottom = 8.dp).semantics { heading() })
@Composable
fun FormNote(text: String, color: Tone = Palette.text2) = W(tr(text), 13.0, color = color, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp))

/** One rounded group; a thin line between its rows. */
@Composable
fun FormSection(header: String? = null, footer: String? = null, alert: Boolean = false, vararg rows: (@Composable () -> Unit)?) = Column {
    if (header != null) FormHeader(header)
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(formCell.now)) {
        rows.filterNotNull().forEachIndexed { i, row -> Box { row(); if (i > 0) Rule(Modifier.padding(horizontal = 16.dp)) } }
    }
    if (footer != null) FormNote(footer, if (alert) Palette.alert else Palette.text2)
}

@Composable
fun FormRow(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) = Row(modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 16.dp, vertical = 8.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically, content)

@Composable
fun FormText(text: String, placeholder: String, lines: Int = 1, keyboard: KeyboardType = KeyboardType.Text, change: (String) -> Unit) = FormRow { Field(text, placeholder, Modifier.weight(1f), lines = lines, keyboard = keyboard, change = change) }

@Composable
fun FormValue(title: String, value: String) = FormRow { W(tr(title), 17.0, modifier = Modifier.weight(1f)); W(value, 17.0, color = Palette.text2) }

/** A number typed at the row's end. Shows what was typed until the value changes from outside. */
@Composable
fun FormNumber(title: String, value: Double?, unit: String, change: (Double?) -> Unit) = FormRow {
    var text by remember { mutableStateOf(numberText(value)) }
    LaunchedEffect(value) { if (typedNumber(text) != value) text = numberText(value) }
    val hint = tr(title)
    W(tr(title), 17.0, modifier = Modifier.weight(1f))
    BasicTextField(text, { text = it; change(typedNumber(it)) }, Modifier.width(100.dp).semantics { contentDescription = hint }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
        textStyle = TextStyle(Palette.text.now, 17.sp, fontFamily = LocalFonts.current.text, textAlign = TextAlign.End), cursorBrush = SolidColor(Palette.brand.now)) { field ->
        Box(contentAlignment = Alignment.CenterEnd) { if (text.isEmpty()) W("0", 17.0, color = Palette.text3); field() }
    }
    W(tr(unit), 17.0, color = Palette.text2, lines = 1)
}
fun numberText(v: Double?): String = when { v == null -> ""; v == Math.rint(v) && Math.abs(v) < 1e9 -> v.toLong().toString(); else -> decimal(v, 2).trimEnd('0').trimEnd('.') }

/** − value + */
@Composable
fun FormStep(title: String, value: String, down: (() -> Unit)?, up: (() -> Unit)?) = FormRow {
    W(tr(title), 17.0, lines = 1); Box(Modifier.weight(1f), Alignment.CenterEnd) { W(value, 17.0, color = Palette.text2, lines = 1, shrinkTo = 0.6) }
    Box(Modifier.padding(start = 4.dp)) { StepPill(down, up) }
}

/** The iPhone's − | + */
@Composable
fun StepPill(down: (() -> Unit)?, up: (() -> Unit)?) =
    Row(Modifier.size(94.dp, 32.dp).background(pill.now, CircleShape), verticalAlignment = Alignment.CenterVertically) {
        for ((icon, act) in listOf(Icon.MINUS to down, Icon.PLUS to up)) {
            if (icon == Icon.PLUS) Box(Modifier.size(1.dp, 18.dp).background(Palette.separator.now))
            Box(Modifier.weight(1f).fillMaxHeight().alpha(if (act == null) 0.3f else 1f).tap(tr(if (icon == Icon.PLUS) "More" else "Less"), act != null) { act?.invoke() }, Alignment.Center) { Glyph(icon, 14.dp, Palette.text, 2.2.dp) }
        }
    }

@Composable
fun FormSwitch(title: String, on: Boolean, change: (Boolean) -> Unit) = FormRow { W(tr(title), 17.0, modifier = Modifier.weight(1f)); Switch(on, Palette.brand, change) }

/** A day and, with [timed], a time, in their pills. Never later than now. */
@Composable
fun FormDate(title: String, at: Moment, days: Int = 60, timed: Boolean = true, change: (Moment) -> Unit) = FormRow {
    var open by remember { mutableStateOf(false) }
    W(tr(title), 17.0, modifier = Modifier.weight(1f))
    @Composable fun chip(text: String) = Box(Modifier.tap(tr(title)) { open = true }.background(pill.now, CircleShape).padding(horizontal = 11.dp, vertical = 6.dp)) { W(text, 17.0, lines = 1) }
    chip(dayMonthYear(at, isArabic)); if (timed) chip(timeText(at, isArabic))
    fun put(m: Moment) { val now = Moment.now(); change(if (m > now) now else m) }
    if (open) { if (timed) DateTimeSheet(title, at, days, ::put) { open = false } else DaySheet(title, at, ::put) { open = false } }
}

/** Any day, on three wheels. */
@Composable
fun DaySheet(title: String, at: Moment, change: (Moment) -> Unit, close: () -> Unit) = FullSheet { Sheet(close) {
    val cal = remember { Cal() }
    Column(Modifier.fillMaxWidth().padding(bottom = 12.dp)) {
        SheetTitle(title, close)
        val arabic = isArabic
        val (y, m, d) = remember(at) { java.time.Instant.ofEpochSecond(at.t.toLong()).atZone(java.time.ZoneId.of(cal.zone.id)).toLocalDate().let { Triple(it.year, it.monthValue, it.dayOfMonth) } }
        val thisYear = remember { java.time.LocalDate.now().year }
        fun put(y: Int, m: Int, d: Int) = change(Moment(java.time.LocalDate.of(y, m, minOf(d, java.time.YearMonth.of(y, m).lengthOfMonth())).atTime(12, 0).atZone(java.time.ZoneId.of(cal.zone.id)).toEpochSecond().toDouble()))
        val years = ((thisYear - 20)..thisYear).toList()
        LeftToRight { Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Wheel((1..java.time.YearMonth.of(y, m).lengthOfMonth()).map { "$it" }, d - 1, Modifier.weight(1f)) { put(y, m, it + 1) }
            Wheel((1..12).map { month(Moment(java.time.LocalDate.of(2026, it, 15).atStartOfDay(java.time.ZoneId.of(cal.zone.id)).toEpochSecond().toDouble()), arabic) }, m - 1, Modifier.weight(1.6f)) { put(y, it + 1, d) }
            Wheel(years.map { "$it" }, years.indexOf(y).coerceAtLeast(0), Modifier.weight(1.2f)) { put(years[it], m, d) }
        } }
    }
} }

private val listGround = Tone(0xF2F2F7, 0x000000)

/** A pushed page of rounded groups, like the iPhone's lists. */
@Composable
fun GroupPage(title: String, content: @Composable ColumnScope.() -> Unit) = InnerPage(title, titleView = { W(tr(title), 17.0, FontWeight.SemiBold, lines = 1, shrinkTo = 0.7) }, behind = { Box(Modifier.fillMaxSize().background(listGround.now)) }) {
    Column(Modifier.padding(top = 22.dp), Arrangement.spacedBy(28.dp), content = content)
}

/** A value at the row's end; tapping it opens the choices. */
@Composable
fun <T> FormPick(title: String, picked: T, options: List<Pair<T, String>>, pick: (T) -> Unit) = FormRow {
    var open by remember { mutableStateOf(false) }
    W(tr(title), 17.0)
    Row(Modifier.weight(1f).tap(tr(title)) { open = true }, Arrangement.spacedBy(4.dp, Alignment.End), Alignment.CenterVertically) {
        W(tr(options.firstOrNull { it.first == picked }?.second ?: ""), 17.0, color = Palette.brand, modifier = Modifier.weight(1f, fill = false), align = TextAlign.End, lines = 2)
        Glyph(Icon.UP_DOWN, 14.dp, Palette.brand, 1.9.dp)
        if (open) DropMenu({ open = false }, options.map { (v, name) -> Line(tr(name), on = v == picked) { pick(v) } })
    }
}
