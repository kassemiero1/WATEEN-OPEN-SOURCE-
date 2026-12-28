package com.wateen.app.cycle

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.food.WhitePill
import com.wateen.app.home.MonthGrid
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalProfile
import com.wateen.app.settings.LocalSettings
import com.wateen.app.settings.Wheel
import com.wateen.app.settings.settingsFill
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// WHOOP's hormonal insights setup, asking only what Wateen uses (HormonalSetup.swift).

private val menstrual = always(0xE5484D); private val follicular = always(0xB8AEF5); private val ovulatory = always(0x5B9DF5); private val luteal = always(0x8E5BD9)
/** What a picked answer is filled with. */
private val lavender = always(0x9C93E8)
private val black = always(0x000000)

enum class CycleStep { INTRO, PRIVACY, PREGNANT, GOALS, STORY, CONTRACEPTION, LAST_PERIOD, LENGTH, SYMPTOMS, PREGNANT_STOP }
private val steps = CycleStep.entries.subList(3, 9)

/** The four phases as a ring. */
@Composable
private fun CycleWheel(size: Dp) = LeftToRight { Box(Modifier.size(size), Alignment.Center) {
    val parts = listOf(Triple(menstrual.now, 0f, 0.18f), Triple(follicular.now, 0.19f, 0.46f), Triple(ovulatory.now, 0.47f, 0.56f), Triple(luteal.now, 0.57f, 0.99f))
    Canvas(Modifier.fillMaxSize()) { for ((c, a, b) in parts) drawArc(c, a * 360 - 90, (b - a) * 360, false, style = Stroke(size.toPx() * 0.08f, cap = StrokeCap.Round)) }
    WateenMark(size * 0.3f)
} }

@Composable
fun HormonalSetup(now: Moment, close: () -> Unit) = FullSheet { HormonalPages(now, close = close) }

@Composable
fun HormonalPages(now: Moment, start: CycleStep = CycleStep.INTRO, close: () -> Unit) {
    val p = LocalProfile.current; val edit = LocalSettings.current.edit; val log = LocalCycle.current; val cal = remember { Cal() }
    var page by remember { mutableStateOf(start) }
    var pregnant by remember { mutableStateOf<Int?>(null) }
    var goals by remember { mutableStateOf(CycleGoal.of(p.cycleGoals)) }
    var method by remember { mutableStateOf(Contraception.of(p.contraception)) }
    var last by remember { mutableStateOf(log.starts.all.maxOrNull() ?: cal.startOfDay(now)) }
    var length by remember { mutableIntStateOf(p.cycleLength) }
    var usual by remember { mutableStateOf(Symptom.of(p.cycleSymptoms)) }
    var noPeriod by remember { mutableStateOf(false) }; var noLength by remember { mutableStateOf(false) }

    fun back() { when (page) { CycleStep.INTRO -> close(); CycleStep.PREGNANT_STOP -> page = CycleStep.PREGNANT; else -> page = CycleStep.entries[page.ordinal - 1] } }
    fun on(skip: Boolean) {
        if (page == CycleStep.LAST_PERIOD) noPeriod = skip
        if (page == CycleStep.LENGTH) noLength = skip
        if (page != CycleStep.SYMPTOMS) { page = CycleStep.entries[page.ordinal + 1]; return }
        if (!noPeriod) log.add(last, cal)
        edit(p.copy(cycleGoals = CycleGoal.save(goals), contraception = method?.key ?: p.contraception, cycleSymptoms = if (skip) p.cycleSymptoms else Symptom.save(usual), cycleLength = if (noLength) p.cycleLength else length, cycleSetUp = true, cycle = true))
        close()
    }
    BackHandler(onBack = ::back)

    Page { Column(Modifier.fillMaxSize().statusBarsPadding().aboveNavigation()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Box(Modifier.size(44.dp).tap(tr(if (page == CycleStep.INTRO) "Close" else "Back")) { back() }, Alignment.Center) { Glyph(if (page == CycleStep.INTRO) Icon.CLOSE else Icon.BACK, 20.dp, Palette.text, 2.2.dp) }
            val i = steps.indexOf(page)
            if (i >= 0) Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) { Caps(tr("Menstrual cycle insights"), 11.0, Palette.text2); Caps(tr("Step %lld of %lld", i + 1, steps.size), 11.0) }
            Spacer(Modifier.size(44.dp))
        }
        key(page) { Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(start = 24.dp, end = 24.dp, top = 12.dp, bottom = 24.dp), Arrangement.spacedBy(18.dp)) {
            when (page) {
                CycleStep.INTRO -> { Wide(30.dp) { CycleWheel(220.dp) }; Big("Feel in tune with your body"); Para(tr("Insights aligned with your cycle and its hormonal changes, so you can work with your body, not against it.")) }
                CycleStep.PRIVACY -> { Wide(40.dp) { Glyph(Icon.LOCK, 76.dp, lavender, 1.3.dp) }; Big("You control your data"); Para(tr("Your cycle data stays on this iPhone and in your own backups. Coach, through the AI you connected, sees only your cycle day and phase, and only while Hormonal insights is on. You can turn it off or delete what you logged anytime.")) }
                CycleStep.PREGNANT -> { Big("Are you pregnant?"); Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(12.dp)) { for ((n, t) in listOf("Yes", "No", "I'm not sure").withIndex()) Answer(t, pregnant == n) { pregnant = n } } }
                CycleStep.PREGNANT_STOP -> { Big("Congratulations"); Para(tr("Wateen's cycle insights don't cover pregnancy, so they stay off. Sleep, Recovery and Strain carry on as usual. Ask your doctor about your training during pregnancy.")) }
                CycleStep.GOALS -> { Big("What are your goals?"); Para(tr("Pick any that fit.")); Chips(CycleGoal.entries.map { Triple(it.title, it in goals, true) }) { n -> val g = CycleGoal.entries[n]; goals = if (g in goals) goals - g else goals + g } }
                CycleStep.STORY -> {
                    Wide(24.dp) { CycleWheel(180.dp) }; Big("Your cycle tells a story")
                    Para(tr("Each phase shifts your resting heart rate, HRV and skin temperature a little. Wateen reads your nights against the same phase in past cycles, so a normal luteal rise isn't marked as poor recovery."))
                    Column(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp)) { for ((t, c) in listOf("Menstrual" to menstrual, "Follicular" to follicular, "Ovulatory" to ovulatory, "Luteal" to luteal)) Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(10.dp).background(c.now, CircleShape)); W(tr(t), 15.0) } }
                }
                CycleStep.CONTRACEPTION -> { Big("Do you use any of these?"); Para(tr("Hormonal methods flatten the natural shifts the band can see, so Wateen reads your nights differently.")); Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { for (c in Contraception.entries.filter { it != Contraception.OTHER }) Answer(c.title, method == c) { method = c } } }
                CycleStep.LAST_PERIOD -> { Big("When was your last period?"); Para(tr("The first day of bleeding.")); Box(Modifier.fillMaxWidth().background(settingsFill.now, RoundedCornerShape(16.dp)).padding(8.dp)) { MonthGrid(last, cal.addingDays(now, -7300), now, lavender) { last = it } } }
                CycleStep.LENGTH -> { Big("What's your typical cycle length?"); Para(tr("From the first day of one period to the day before the next. Wateen uses it until you've logged two periods.")); Wheel((21..45).map { tr("%lld days", it) }, length.coerceIn(21, 45) - 21, Modifier.fillMaxWidth()) { length = it + 21 } }
                CycleStep.SYMPTOMS -> { Big("Which cycle symptoms do you usually get?"); Para(tr("Pick up to %lld. Wateen puts them first when you log a day.", Symptom.MOST)); Chips(Symptom.entries.map { Triple(it.title, it in usual, it in usual || usual.size < Symptom.MOST) }) { n -> val s = Symptom.entries[n]; usual = if (s in usual) usual - s else usual + s } }
            }
        } }
        Box(Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, bottom = 12.dp)) { when (page) {
            CycleStep.INTRO -> WhitePill("Get started") { page = CycleStep.PRIVACY }
            CycleStep.PRIVACY -> WhitePill("Continue") { page = CycleStep.PREGNANT }
            CycleStep.PREGNANT -> WhitePill("Continue", enabled = pregnant != null) { page = if (pregnant == 0) CycleStep.PREGNANT_STOP else CycleStep.GOALS }
            CycleStep.PREGNANT_STOP -> WhitePill("Done") { edit(p.copy(cycle = false)); close() }
            else -> Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                if (page == CycleStep.LAST_PERIOD || page == CycleStep.LENGTH || page == CycleStep.SYMPTOMS) Box(Modifier.heightIn(min = 44.dp).tap { on(true) }, Alignment.Center) { Caps(tr("Skip this"), 13.0, Palette.text2) }
                Spacer(Modifier.weight(1f))
                val ok = page != CycleStep.CONTRACEPTION || method != null; val done = page == CycleStep.SYMPTOMS; val track = Palette.text.now.copy(alpha = 0.15f); val part = (steps.indexOf(page) + 1f) / steps.size
                Box(Modifier.size(64.dp).alpha(if (ok) 1f else 0.4f).tap(tr(if (done) "Done" else "Next"), ok) { on(false) }, Alignment.Center) {
                    Canvas(Modifier.fillMaxSize()) { drawCircle(track, style = Stroke(3.dp.toPx())); drawArc(lavender.dark, -90f, 360 * part, false, Offset.Zero, Size(size.width, size.height), style = Stroke(3.dp.toPx(), cap = StrokeCap.Round)) }
                    Glyph(if (done) Icon.CHECK else Icon.ARROW, 23.dp, Palette.text, 2.2.dp)
                }
            }
        } }
    } }
}

@Composable private fun Wide(around: Dp, content: @Composable () -> Unit) = Box(Modifier.fillMaxWidth().padding(vertical = around), Alignment.Center) { content() }
@Composable private fun Big(text: String) = W(tr(text), 28.0, FontWeight.SemiBold)
@Composable private fun Para(text: String) = W(text, 16.0, color = Palette.text2)

@Composable
private fun Answer(text: String, on: Boolean, tap: () -> Unit) =
    Box(Modifier.fillMaxWidth().tap(onClick = tap).semantics { selected = on }.background(if (on) lavender.now else settingsFill.now, RoundedCornerShape(12.dp)).heightIn(min = 54.dp), Alignment.Center) { Caps(tr(text), 13.0, if (on) black else Palette.text) }

@Composable
private fun Chips(all: List<Triple<String, Boolean, Boolean>>, tap: (Int) -> Unit) = FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
    all.forEachIndexed { i, (t, on, can) -> Box(Modifier.tap(enabled = can) { tap(i) }.semantics { selected = on }.background(if (on) lavender.now else settingsFill.now, CircleShape).padding(horizontal = 16.dp, vertical = 11.dp)) { W(tr(t), 15.0, FontWeight.Medium, if (on) black else Palette.text, lines = 1) } }
}
