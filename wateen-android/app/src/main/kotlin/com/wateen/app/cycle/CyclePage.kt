package com.wateen.app.cycle

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalProfile
import com.wateen.app.settings.LocalSettings
import com.wateen.shared.cycle.CycleModel
import com.wateen.shared.cycle.CycleModel.Phase
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// Phases, calendar and symptoms (CycleDetail.swift, CycleViews.swift).

private val names = mapOf(Phase.MENSTRUAL to "Period", Phase.FOLLICULAR to "Follicular", Phase.OVULATION to "Fertile window", Phase.LUTEAL to "Luteal")
val blues = listOf(hex(0x8FB2CC), hex(0x7097B5), hex(0x5A7F9C))
val violets = listOf(hex(0xBDB3FF), hex(0xA99CFF), hex(0x8C7DF0))

@Composable
private fun Heading(text: String) = W(text, 21.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 8.dp))

@Composable
fun CyclePage(now: Moment) {
    val p = LocalProfile.current; val log = LocalCycle.current; val go = LocalGo.current; val arabic = isArabic; val cal = remember { Cal() }
    val model = remember(log.starts.all, p.periodLength, p.cycleLength) { log.model(p) }
    var day by remember { mutableStateOf(cal.startOfDay(now)) }; var setup by remember { mutableStateOf(false) }
    FeatureIntro(IntroSet.HC)
    InnerPage("Cycle") { Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(22.dp)) {
        if (!p.cycleSetUp) Card(12.dp) {
            W(tr("Set up cycle tracking"), 17.0, FontWeight.SemiBold)
            W(tr("A few quick questions so Wateen reads your heart rate, HRV and temperature in the light of your cycle."), 13.0, color = Palette.text2)
            PrimaryButton("Start") { setup = true }
        }
        CycleCard(now)
        Heading(tr("Calendar"))
        Card { CycleCalendar(model, now, day, { d -> log.on(d).isNotEmpty() }) { day = it } }
        Heading(tr("Symptoms, %@", dayMonth(day, arabic)))
        val on = remember(log.days.all, day) { log.on(day) }
        // The ones you said you usually get come first.
        val usual = Symptom.of(p.cycleSymptoms)
        Card { FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for (s in usual + Symptom.entries.filter { it !in usual }) { val picked = s in on
                Box(Modifier.tap { log.toggle(s, day) }.semantics { selected = picked }.background(if (picked) Palette.sleep.now else Palette.raised.now, CircleShape).padding(horizontal = 12.dp, vertical = 8.dp)) { W(tr(s.title), 13.0, FontWeight.SemiBold, if (picked) Palette.onInk else Palette.text, lines = 1) }
            }
        } }
        model.phase(day)?.let { phase ->
            Heading(tr("This phase"))
            Card(8.dp) {
                W(tr(names.getValue(phase)), 17.0, FontWeight.SemiBold, Palette.sleep)
                W(tr(note(phase, Contraception.of(p.contraception)?.hormonal == true)), 13.0, color = Palette.text2)
                val often = log.common(model, phase).map { tr(it.title) }
                if (often.isNotEmpty()) W(tr("You often log in this phase: %@", often.joinToString(tr(", "))), 13.0)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { ClaimChip(Claim.PATTERN); W(tr("Ranges vary a lot between people. Not for contraception or diagnosis."), 12.0, color = Palette.text3) }
            }
        }
        WideButton("Cycle settings", Icon.GEAR, wide = false) { go("settings/hormonal") }
    } }
    if (setup) HormonalSetup(now) { setup = false }
}

private fun note(p: Phase, hormonal: Boolean) = if (hormonal) "With hormonal contraception the natural phase shifts in temperature and heart rate are mostly flattened, so Wateen compares you with your own recent nights instead." else when (p) {
    Phase.MENSTRUAL -> "Hormones are at their lowest. Some people feel tired or crampy in the first days; light movement often helps."
    Phase.FOLLICULAR -> "Oestrogen rises. Resting heart rate is usually at its lowest and HRV at its highest, often a good time for harder training."
    Phase.OVULATION -> "Around ovulation skin temperature starts to rise by about 0.3 °C over the next days."
    Phase.LUTEAL -> "Progesterone raises resting heart rate a few beats and lowers HRV a little. Wateen compares you with past luteal phases, so recovery isn't marked down unfairly."
}

/** Today's place in the cycle, on Health and the Cycle page. */
@Composable
fun CycleCard(now: Moment) {
    val p = LocalProfile.current; val log = LocalCycle.current; val arabic = isArabic; val cal = remember { Cal() }
    val model = remember(log.starts.all, p.periodLength, p.cycleLength) { log.model(p) }
    var adding by remember { mutableStateOf(false) }
    Card(12.dp) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { CardTitle("Cycle", Icon.CYCLE, Palette.sleep); ClaimChip(Claim.ESTIMATE) }
        val day = model.day(now); val phase = model.phase(now)
        if (day != null && phase != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                W(tr("Day %lld", day), 28.0, FontWeight.Bold, face = Face.NUMBER, modifier = Modifier.alignByBaseline())
                W(tr(names.getValue(phase)), 15.0, FontWeight.SemiBold, Palette.sleep, Modifier.alignByBaseline())
            }
            CycleBar(minOf(day, model.averageLength), model.averageLength, p.periodLength)
            model.nextPeriod(now)?.let { next ->
                val days = cal.daysBetween(cal.startOfDay(now), next)
                W(if (days < 0) (if (days == -1) tr("Period expected 1 day ago. Log the start when it comes.") else tr("Period expected %lld days ago. Log the start when it comes.", -days))
                    else tr("Next period around %@, in %lld days. Average cycle %lld days.", dayTitle(next, arabic), days, model.averageLength), 13.0, color = Palette.text2)
            }
        } else { W("—", 28.0, FontWeight.Bold, Palette.text3, face = Face.NUMBER); PendingNote(tr("Log the first day of your last period to see your phase and the next one.")) }
        WideButton("Log period start", Icon.PLUS) { adding = true }
    }
    if (adding) FullSheet { PeriodSheet(now) { adding = false } }
}

/** The cycle as a track: the period, the fertile days and today's dot. */
@Composable
private fun CycleBar(day: Int, length: Int, period: Int) {
    val flip = if (isArabic) -1f else 1f; val track = Palette.track.now; val ink = Palette.text.now
    LeftToRight { Canvas(Modifier.fillMaxWidth().height(12.dp).graphicsLayer { scaleX = flip }) {
        val unit = size.width / maxOf(length, 1); val round = CornerRadius(size.height / 2)
        fun pill(from: Float, wide: Float, stops: List<Color>) = drawRoundRect(Brush.horizontalGradient(stops, from, from + wide), Offset(from, 0f), Size(wide, size.height), round)
        drawRoundRect(track, cornerRadius = round)
        pill(0f, unit * period, blues); pill(unit * (length - 17), unit * 4, violets)
        drawCircle(ink, 6.dp.toPx(), Offset(minOf(size.width - 12.dp.toPx(), unit * ((day - 1) % maxOf(length, 1))) + 6.dp.toPx(), size.height / 2))
    } }
}

@Composable
private fun CycleCalendar(model: CycleModel, now: Moment, picked: Moment, marked: (Moment) -> Boolean, pick: (Moment) -> Unit) {
    val cal = remember { Cal() }; val arabic = isArabic
    fun first(m: Moment) = cal.addingDays(cal.startOfDay(m), 1 - dayNumber(m).toInt())
    var month by remember { mutableStateOf(first(now)) }
    val lead = cal.weekday(month) - 1; val next = first(cal.addingDays(month, 32)); val count = cal.daysBetween(month, next)
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Box(Modifier.size(28.dp).tap(tr("Previous month")) { month = first(cal.addingDays(month, -1)) }, Alignment.CenterStart) { Glyph(Icon.BACK, 18.dp, Palette.sleep, 2.dp) }
            W(monthYear(month, arabic), 17.0, FontWeight.SemiBold, Palette.sleep)
            Box(Modifier.size(28.dp).tap(tr("Next month")) { month = next }, Alignment.CenterEnd) { Glyph(Icon.FORWARD, 18.dp, Palette.sleep, 2.dp) }
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row { for (d in 0..6) Box(Modifier.weight(1f), Alignment.Center) { W(letter(cal.addingDays(month, d - lead), arabic), 11.0, color = Palette.text3, lines = 1) } }
            val ink = Palette.text.now
            for (week in 0..(lead + count - 1) / 7) Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { for (d in 0..6) {
                val n = week * 7 + d - lead
                if (n !in 0 until count) Spacer(Modifier.weight(1f).height(36.dp)) else {
                    val at = cal.addingDays(month, n); val phase = model.phase(at); val later = at > now
                    val color = when (phase) { Phase.MENSTRUAL -> Palette.sleep; Phase.OVULATION -> Palette.hrv; else -> null }?.now
                    val chosen = cal.sameDay(at, picked)
                    Box(Modifier.weight(1f).height(36.dp).tap(dayTitle(at, arabic) + (phase?.let { "، " + tr(names.getValue(it)) } ?: "")) { pick(at) }, Alignment.Center) {
                        Canvas(Modifier.size(36.dp)) {
                            if (color != null) { drawCircle(color.copy(alpha = if (later) 0.18f else 0.85f)); if (later) drawCircle(color, size.minDimension / 2 - 0.6.dp.toPx(), style = Stroke(1.2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))) }
                            if (chosen) drawCircle(ink, size.minDimension / 2 - 1.dp.toPx(), style = Stroke(2.dp.toPx()))
                        }
                        W("${n + 1}", 13.0, if (cal.sameDay(at, now)) FontWeight.Bold else FontWeight.Normal, if (color != null && !later) Palette.onInk else Palette.text, lines = 1)
                        if (marked(at)) Box(Modifier.offset(y = 13.dp).size(4.dp).background(Palette.text2.now, CircleShape))
                    }
                }
            } }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp), modifier = Modifier.align(Alignment.CenterHorizontally)) {
            for ((c, t) in listOf(Palette.sleep to "Period", Palette.hrv to "Fertile window", Palette.text3 to "Predicted")) Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(8.dp).background(c.now, CircleShape)); W(tr(t), 11.0, color = Palette.text2, lines = 1) }
        }
    }
}
private fun letter(m: Moment, arabic: Boolean) = android.icu.text.SimpleDateFormat("ccccc", if (arabic) java.util.Locale("ar") else java.util.Locale.ENGLISH).format(java.util.Date((m.t * 1000).toLong()))

@Composable
fun PeriodSheet(now: Moment, close: () -> Unit) {
    val log = LocalCycle.current; val p = LocalProfile.current; val edit = LocalSettings.current.edit; val arabic = isArabic
    var date by remember { mutableStateOf(now) }
    FormSheet("Period", close, leave = "", action = "Done", share = 0.5f, onAction = close) {
        FormSection(footer = "Add past periods too: a few months gives a better average.", rows = arrayOf(
            { FormDate("First day", date, timed = false) { date = it } }, { FormRow(Modifier.tap { log.add(date) }) { W(tr("Add"), 17.0, color = Palette.brand) } }))
        FormSection(rows = arrayOf({ FormStep("Period length", tr(if (p.periodLength == 1) "%lld day" else "%lld days", p.periodLength), { edit(p.copy(periodLength = p.periodLength - 1)) }.takeIf { p.periodLength > 2 }, { edit(p.copy(periodLength = p.periodLength + 1)) }.takeIf { p.periodLength < 10 }) }))
        val all = log.starts.all.sortedDescending()
        if (all.isNotEmpty()) FormSection("Logged", rows = all.map<Moment, @Composable () -> Unit> { d -> { key(d) { SwipeAway({ log.remove(d) }) { Box(Modifier.fillMaxWidth().background(formCell.now)) { FormRow { W(weekday(d, arabic, true) + (if (arabic) "، " else ", ") + dayMonthYear(d, arabic), 17.0) } } } } } }.toTypedArray())
    }
}
