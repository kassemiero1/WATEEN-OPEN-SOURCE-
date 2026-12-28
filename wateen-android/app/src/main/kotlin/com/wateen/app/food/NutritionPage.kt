package com.wateen.app.food

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.hourTicks
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.LocalProfile
import com.wateen.shared.intake.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlin.math.floor

// NutritionView.swift: calories ring and macros, quick actions, caffeine, water and the day's log.

val wellFill = Tone(0xE4E6E9, 0x2B2F34)
private val yellows = listOf(hex(0xFFE680), hex(0xFFD84A), hex(0xF2C200))
private val waters = listOf(hex(0x8ADAF7), hex(0x5EC8F2))

/** The solid white pill (whitePill on the iPhone). */
@Composable
fun WhitePill(title: String, modifier: Modifier = Modifier.fillMaxWidth(), enabled: Boolean = true, tap: () -> Unit) =
    Box(modifier.heightIn(min = 56.dp).tap(enabled = enabled, onClick = tap).background(Color.White.copy(alpha = if (enabled) 1f else 0.4f), CircleShape).padding(horizontal = 12.dp), Alignment.Center) { Caps(tr(title), 14.0, always(0x000000), lines = 1, shrinkTo = 0.7) }

@Composable
fun NutritionPage(clock: Moment) {
    FeatureIntro(IntroSet.NU)
    val food = LocalFood.current; val goals = LocalProfile.current; val arabic = isArabic
    val feel = LocalHapticFeedback.current
    fun done() = feel.performHapticFeedback(HapticFeedbackType.Confirm)
    val all = food.entries.all
    // The minute's clock is behind something logged just now.
    val now = remember(clock, all) { maxOf(clock.t, all.lastOrNull()?.date?.t?.takeIf { it <= Moment.now().t } ?: 0.0).let(::Moment) }
    val cal = remember { Cal() }
    val first = remember(all, now) { cal.startOfDay(all.firstOrNull()?.date ?: now) }
    // The day shown, as days back from today.
    var back by rememberSaveable { mutableIntStateOf(0) }
    val day = cal.startOfDay(now, -back); val past = back > 0
    val today = remember(all, day) { all.on(day, cal) }
    val again = remember(all, now) { all.again(now) }; val week = remember(all, day) { all.week(day, cal) }
    val fasting = goals.fasting(day)
    /** When something logged on the day shown was eaten: now, or the same time that day. */
    fun stamp(minute: Int? = null): Moment { val real = Moment.now(); return if (!past && minute == null) real else minOf(cal.startOfDay(real, -back) + (minute ?: cal.minuteOfDay(real)) * 60.0, real) }
    var at by remember { mutableStateOf<Moment?>(null) }
    var editing by remember { mutableStateOf<IntakeEntry?>(null) }
    val meals = today.filter { it.kind == IntakeEntry.MEAL }
    val kcal = meals.sumOf { it.amount }; val water = today.water()
    var adding by remember { mutableStateOf(false) }
    var custom by remember { mutableStateOf(false) }
    var info by remember { mutableStateOf(false) }
    if (info) com.wateen.app.pages.FullSheet { com.wateen.app.pages.MetricSheet("nutrition") { info = false } }
    TabPage("Nutrition", trailing = { com.wateen.app.pages.BarButton(Icon.INFO, tr("About %@", tr("Nutrition"))) { info = true } }, gap = 0.dp) { Column(Modifier.padding(horizontal = 4.dp)) {
        DayStrip(now, back, all, goals.kcalGoal, cal.daysBetween(first, now), cal) { back = it }
        val over = kcal.rounded() > goals.kcalGoal.rounded()
        Box(Modifier.align(Alignment.CenterHorizontally).padding(top = 26.dp).semantics(mergeDescendants = true) {}) {
            Dial(if (kcal > 0) minOf(1.0, kcal / maxOf(goals.kcalGoal, 1.0)) else null, if (over) Palette.recoveryLow else Palette.nutrition, 220.dp, 14.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    DialNumber((if (over) "+" else "") + grouped(abs(goals.kcalGoal - kcal)), size = 54.0)
                    Caps(tr(if (over) "kcal over" else "kcal left"), 12.0, lines = 1)
                    W(tr("%@ of %@ kcal", grouped(kcal), grouped(goals.kcalGoal)), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 4.dp), lines = 1)
                }
            }
        }
        Row(Modifier.padding(top = 26.dp), Arrangement.spacedBy(12.dp)) {
            Macro("Protein", meals.sumOf { it.protein ?: 0.0 }, goals.proteinGoal); Macro("Carbs", meals.sumOf { it.carbs ?: 0.0 }, goals.carbsGoal); Macro("Fat", meals.sumOf { it.fat ?: 0.0 }, goals.fatGoal)
        }
        Row(Modifier.padding(top = 24.dp), Arrangement.spacedBy(10.dp)) {
            WhitePill("Log a meal", Modifier.weight(1f)) { at = if (past) stamp() else null; adding = true }
            Row(Modifier.height(56.dp).tap(tr("Log 250 millilitres of water")) { food.water(250.0, stamp()); done() }.background(wellFill.now, CircleShape).padding(horizontal = 18.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) { Glyph(Icon.DROP_FILL, 17.dp, Palette.text); Caps(tr("250 ml"), 13.0, lines = 1) }
            if (goals.caffeine) Box {
                var menu by remember { mutableStateOf(false) }
                Box(Modifier.size(56.dp).tap(tr("Log caffeine")) { menu = true }.background(wellFill.now, CircleShape), Alignment.Center) { Glyph(Icon.CUP_FILL, 23.dp, Palette.text) }
                val words = LocalWords.current
                if (menu) DropMenu({ menu = false }, CaffeinePreset.all.map { p -> Line(words.tr("%@, %lld mg", words.tr(p.name), p.milligrams.roundedInt())) { food.caffeine(p.milligrams, p.name, stamp()); done() } } + listOf(null, Line(words.tr("Custom amount or time…")) { custom = true }))
            }
        }
        if (again.isNotEmpty()) {
            Title("Eat again", Modifier.padding(top = 30.dp, bottom = 8.dp))
            Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(10.dp)) { for (a in again) key(a.meal.label) {
                val name = foodName(a.meal.label)
                Row(Modifier.tap(tr("Log %@ again", name)) { food.again(a, stamp()); done() }.card(18.dp).padding(start = 16.dp, end = 12.dp, top = 12.dp, bottom = 12.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                    Column(Modifier.widthIn(max = 170.dp), Arrangement.spacedBy(2.dp)) { W(name, 15.0, FontWeight.SemiBold, lines = 1); W(tr("%lld kcal", a.meal.amount.roundedInt()), 12.0, color = Palette.text2, lines = 1) }
                    Box(Modifier.size(30.dp).background(Palette.nutrition.now.copy(alpha = 0.18f), CircleShape), Alignment.Center) { Glyph(Icon.PLUS, 13.dp, Palette.nutrition, 2.4.dp) }
                }
            } }
        }

        Title("Meals", Modifier.padding(top = 30.dp, bottom = 8.dp))
        val log = today.filter { it.kind != IntakeEntry.WATER }.groupBy { MealTime.of(cal.minuteOfDay(it.date), fasting) }
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { for (m in MealTime.entries.filter { it in MealTime.usual(fasting) || it in log }) key(m) {
            MealCard(m, log[m].orEmpty(), { at = if (!past && MealTime.of(cal.minuteOfDay(now), fasting) == m) null else stamp(m.minute); adding = true }, { editing = it }) { food.delete(it) }
        } }

        Title("Water", Modifier.padding(top = 30.dp, bottom = 8.dp))
        Box {
            val last = today.lastOrNull { it.kind == IntakeEntry.WATER }
            var undo by remember { mutableStateOf(false) }
            Row(Modifier.fillMaxWidth().then(if (last != null) Modifier.tap(hold = { undo = true }) {} else Modifier).card(18.dp).padding(18.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val parts = water(water).split(' ')
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        W(parts.first(), 30.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1)
                        W(tr("%@ of %@", parts.last(), water(goals.waterGoal)), 14.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1)
                    }
                    Drops(floor(water / maxOf(goals.waterGoal, 1.0) * 10).toInt())
                }
                Row(Modifier.height(40.dp).tap(tr("Log 250 millilitres of water")) { food.water(250.0, stamp()); done() }.border(1.dp, Palette.text.now.copy(alpha = 0.4f), CircleShape).padding(horizontal = 14.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Glyph(Icon.PLUS, 13.dp, Palette.text, 2.4.dp); Caps(water(250.0), 12.0, lines = 1) }
            }
            if (undo && last != null) DropMenu({ undo = false }, listOf(Line(tr("Undo last %lld ml", last.amount.toInt()), danger = true) { food.delete(last) }))
        }

        if (goals.caffeine && !past) { Title("Caffeine", Modifier.padding(top = 30.dp, bottom = 8.dp)); CaffeineCard(now, all) }

        Title("Last 7 days", Modifier.padding(top = 30.dp, bottom = 8.dp)); WeekCard(week, goals.kcalGoal, goals.proteinGoal)
    } }
    if (adding) FullSheet { AddFood({ adding = false }, at = at) { d, save -> adding = false; food.log(d, save); done() } }
    editing?.let { e -> val shown = foodName(e.label); FullSheet { AddFood({ editing = null }, Draft(e.date, shown, kcal = e.amount, protein = e.protein, carbs = e.carbs, fat = e.fat)) { d, save -> editing = null; food.replace(e, d, shown); if (save) food.keep(d); done() } } }
    if (custom) FullSheet { CustomCaffeine({ custom = false }) { mg, at -> custom = false; food.caffeine(mg, "Caffeine", at); done() } }
}

@Composable
private fun RowScope.Macro(name: String, value: Double, goal: Double) = Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}.card(14.dp).padding(14.dp), Arrangement.spacedBy(6.dp)) {
    Caps(tr(name), 11.0, Palette.text2, lines = 1)
    W(tr("%lld / %lld g", value.roundedInt(), goal.roundedInt()), 15.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1, shrinkTo = 0.7)
    Box(Modifier.fillMaxWidth().height(4.dp).background(Palette.track.now, CircleShape)) { Box(Modifier.fillMaxWidth(minOf(1.0, value / maxOf(goal, 1.0)).toFloat()).height(4.dp).background(Palette.nutrition.now, CircleShape)) }
}

@Composable
private fun Drops(filled: Int) = Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
    for (i in 0 until 10) Box(Modifier.size(14.dp, 6.dp).background(if (i < filled) Brush.horizontalGradient(waters) else Brush.horizontalGradient(List(2) { Palette.track.now }), CircleShape))
}

/** Seven days with a small ring each, ending on the week the shown day is in; the arrows go a week at a time. */
@Composable
private fun DayStrip(now: Moment, back: Int, all: List<IntakeEntry>, goal: Double, most: Int, cal: Cal, pick: (Int) -> Unit) = Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp)) {
    val arabic = isArabic; val page = back / 7; val shown = cal.startOfDay(now, -back)
    val days = remember(all, now, page) { all.week(cal.startOfDay(now, -page * 7), cal) }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        @Composable fun arrow(icon: Icon, label: String, to: Int, on: Boolean) = Box(Modifier.size(44.dp).then(if (on) Modifier.tap(tr(label)) { pick(to) } else Modifier.clearAndSetSemantics {}), Alignment.Center) { Glyph(icon, 15.dp, if (on) Palette.text else Palette.text3, 2.2.dp) }
        arrow(Icon.BACK, "Previous day", back + 1, back < most)
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            W(when (back) { 0 -> tr("Today"); 1 -> tr("Yesterday"); else -> weekday(shown, arabic, false) }, 18.0, FontWeight.SemiBold, lines = 1)
            W(dayMonthLong(shown, arabic), 12.0, color = Palette.text2, lines = 1)
        }
        arrow(Icon.FORWARD, "Next day", back - 1, back > 0)
    }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { days.forEachIndexed { i, d ->
        val b = page * 7 + 6 - i; val on = b == back; val open = b <= most
        val name = weekday(d.day, arabic, false); val about = name + ". " + tr("%lld kcal", d.kcal.roundedInt())
        Column(Modifier.weight(1f).then(if (open) Modifier.tap(about) { pick(b) } else Modifier).semantics { selected = on }.background(if (on) Palette.card.now else Color.Transparent, androidx.compose.foundation.shape.RoundedCornerShape(16.dp)).padding(vertical = 8.dp).clearAndSetSemantics {}, Arrangement.spacedBy(7.dp), Alignment.CenterHorizontally) {
            W(if (arabic) name.removePrefix("ال").take(1) else name.take(1), 12.0, FontWeight.SemiBold, if (on) Palette.text else Palette.text2)
            Dial(minOf(1.0, d.kcal / maxOf(goal, 1.0)), if (d.kcal.rounded() > goal.rounded()) Palette.recoveryLow else Palette.nutrition, 34.dp, 3.5.dp) { W(dayNumber(d.day), 12.0, FontWeight.SemiBold, if (open) Palette.text else Palette.text3, face = Face.NUMBER, lines = 1) }
        }
    } }
}

/** One meal of the day: its calories, what was in it, and a plus. */
@Composable
private fun MealCard(meal: MealTime, entries: List<IntakeEntry>, add: () -> Unit, edit: (IntakeEntry) -> Unit, delete: (IntakeEntry) -> Unit) = Column(Modifier.fillMaxWidth().card(18.dp).padding(start = 18.dp, end = 12.dp, top = 6.dp, bottom = 6.dp)) {
    val kcal = entries.filter { it.kind == IntakeEntry.MEAL }.sumOf { it.amount }
    val protein = entries.sumOf { it.protein ?: 0.0 }
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(1.dp)) {
            W(tr(meal.title), 17.0, FontWeight.SemiBold)
            if (kcal > 0) W(listOfNotNull(tr("%lld kcal", kcal.roundedInt()), if (protein >= 1) tr("%lld g protein", protein.roundedInt()) else null).joinToString(" · "), 12.0, color = Palette.text2, lines = 1)
        }
        Box(Modifier.size(44.dp).tap(tr("Add to %@", tr(meal.title)), onClick = add), Alignment.Center) { Box(Modifier.size(32.dp).background(wellFill.now, CircleShape), Alignment.Center) { Glyph(Icon.PLUS, 14.dp, Palette.text, 2.2.dp) } }
    }
    for (e in entries) { Rule(Modifier.padding(end = 6.dp)); key(e.id) { MealRow(e, { edit(e) }) { delete(e) } } }
}

/** A logged thing: touch for its menu. */
@Composable
private fun MealRow(e: IntakeEntry, edit: () -> Unit, delete: () -> Unit) = Box {
    var menu by remember { mutableStateOf(false) }
    val w = LocalWords.current
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.tap { menu = true }.padding(top = 11.dp, bottom = 11.dp, end = 6.dp), Arrangement.spacedBy(10.dp)) {
        Column(Modifier.weight(1f).alignByBaseline(), Arrangement.spacedBy(2.dp)) {
            W(foodName(e.label), 15.0, FontWeight.Medium)
            val macros = listOfNotNull(e.protein?.let { w.tr("%lld g protein", it.toInt()) }, e.carbs?.let { w.tr("%lld g carbs", it.toInt()) }, e.fat?.let { w.tr("%lld g fat", it.toInt()) })
            W((listOf(e.date.clock) + if (e.kind == IntakeEntry.CAFFEINE) listOf(w.tr("%lld mg caffeine", e.amount.toInt())) else macros).joinToString(" · "), 12.0, color = Palette.text2)
        }
        if (e.kind == IntakeEntry.MEAL) W(tr("%lld kcal", e.amount.roundedInt()), 15.0, FontWeight.SemiBold, modifier = Modifier.alignByBaseline(), lines = 1)
    }
    if (menu) DropMenu({ menu = false }, listOfNotNull(if (e.kind == IntakeEntry.MEAL) Line(tr("Edit"), Icon.COMPOSE, tap = edit) else null, Line(tr("Delete"), Icon.TRASH, danger = true, tap = delete)))
}

/** Seven days of calories against the goal, with the averages of the days that have food logged. */
@Composable
private fun WeekCard(days: List<FoodDay>, goal: Double, protein: Double) = Column(Modifier.fillMaxWidth().card(18.dp).padding(18.dp)) {
    val logged = days.filter { it.kcal > 0 }; val arabic = isArabic
    if (logged.isEmpty()) { W(tr("Log a few meals and your week shows up here."), 15.0, color = Palette.text2); return@Column }
    val kcal = logged.sumOf { it.kcal } / logged.size; val grams = logged.sumOf { it.protein } / logged.size
    Row(Modifier.fillMaxWidth()) {
        @Composable fun part(value: String, unit: String, label: String) = Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(3.dp)) {
            Caps(tr(label), 11.0, Palette.text2, lines = 1, shrinkTo = 0.7)
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { W(value, 26.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1); W(unit, 13.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1) }
        }
        part(grouped(kcal), tr("kcal"), "Average a day"); part("${grams.roundedInt()}", tr("g of %lld", protein.roundedInt()), "Protein a day")
    }
    val top = maxOf(goal * 1.15, days.maxOf { it.kcal }); val line = Palette.text2.now
    Row(Modifier.padding(top = 18.dp).fillMaxWidth().height(110.dp).drawBehind { val y = size.height * (1 - goal / top).toFloat(); drawLine(line, Offset(0f, y), Offset(size.width, y), 1.dp.toPx(), pathEffect = dashes(3.dp.toPx(), 4.dp.toPx())) }, Arrangement.SpaceBetween, Alignment.Bottom) {
        for (d in days) { val about = weekday(d.day, arabic, false) + ". " + tr("%lld kcal", d.kcal.roundedInt()); Box(Modifier.weight(1f).fillMaxHeight().semantics { contentDescription = about }, Alignment.BottomCenter) {
            Box(Modifier.width(18.dp).fillMaxHeight(maxOf(0.02, d.kcal / top).toFloat()).background(if (d.kcal <= 0) Palette.track.now else if (d.kcal.rounded() > goal.rounded()) Palette.recoveryLow.now else Palette.nutrition.now, androidx.compose.foundation.shape.RoundedCornerShape(topStart = 5.dp, topEnd = 5.dp)))
        } }
    }
    Row(Modifier.padding(top = 8.dp).fillMaxWidth().clearAndSetSemantics {}) { for (d in days) { val n = weekday(d.day, arabic, false); W(if (arabic) n.removePrefix("ال").take(1) else n.take(1), 12.0, color = Palette.text2, align = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.weight(1f)) } }
    W(tr("The dashed line is your goal, %@ kcal. Days with nothing logged aren't counted.", grouped(goal)), 12.0, color = Palette.text2, modifier = Modifier.padding(top = 12.dp))
}

@Composable
fun CustomCaffeine(close: () -> Unit, save: (Double, Moment) -> Unit) {
    var mg by remember { mutableDoubleStateOf(80.0) }
    var at by remember { mutableStateOf(Moment.now()) }
    FormSheet("Log caffeine", close, action = "Log", share = 0.5f, onAction = { save(mg, at) }) {
        FormSection(null, null, false, { FormStep("Amount", tr("%lld mg", mg.roundedInt()), if (mg > 5) ({ mg -= 5 }) else null, if (mg < 500) ({ mg += 5 }) else null) }, { FormDate("Time", at) { at = it } })
    }
}
@Composable fun CustomCaffeineSample() = CustomCaffeine({}) { _, _ -> }

/** Six hours back and eighteen ahead, so now and the sleep-safe time are both on screen. */
@Composable
fun CaffeineCard(now: Moment, entries: List<IntakeEntry>) {
    val choices = LocalChoices.current; val arabic = isArabic; val words = LocalWords.current
    val model = CaffeineModel(choices.halfLife); val safe = choices.sleepSafe
    val cal = remember { Cal() }
    val start = now - 6 * 3600.0; val end = now + 18 * 3600.0
    val doses = remember(entries, now, choices.halfLife) { entries.doses.filter { it.time > now - model.lookback && it.time <= now } }
    val loggedToday = doses.filter { cal.sameDay(it.time, now) }.sumOf { it.milligrams }
    val level = model.amount(now, doses)
    val curve = remember(doses, start, choices.halfLife) { model.curve(start, end, 600.0, doses) }
    val past = curve.filter { it.time <= now } + CaffeinePoint(now, level); val future = listOf(CaffeinePoint(now, level)) + curve.filter { it.time > now }
    val clear = model.timeBelow(safe, now, doses)
    val top = maxOf(safe * 2, level * 1.15, (curve.maxOfOrNull { it.milligrams } ?: 0.0) * 1.1)
    val t = safe.toInt()
    val summary = when {
        doses.isEmpty() -> tr("No caffeine logged in the last day. The dashed line is the %lld mg sleep-safe level.", t)
        clear == now -> tr("Below %lld mg, the dashed line. You're clear for sleep.", t)
        clear == null || cal.daysBetween(now, clear) >= 2 -> tr("Stays above %lld mg for more than a day.", t)
        cal.sameDay(clear, now) -> tr("Halves about every %@. Drops below %lld mg, okay for sleep, around %@.", duration(choices.halfLife * 60, arabic), t, clear.clock)
        else -> tr("Halves about every %@. Drops below %lld mg, okay for sleep, around %@ tomorrow.", duration(choices.halfLife * 60, arabic), t, clear.clock)
    }
    Card {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                CardTitle("Caffeine in your body", Icon.CUP_FILL, Palette.nutrition)
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { W("${level.roundedInt()}", 28.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1); W(tr("mg now"), 12.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1) }
                if (loggedToday > 0) W(tr("%lld mg logged today", loggedToday.roundedInt()), 12.0, color = Palette.text3)
            }
            ClaimChip(Claim.ESTIMATE)
        }
        val about = tr("Caffeine in your body")
        LeftToRight { BoxWithConstraints(Modifier.padding(top = 16.dp).fillMaxWidth().height(120.dp).clearAndSetSemantics { contentDescription = "$about. $summary" }) {
            val wide = maxWidth; val tall = 102.dp
            fun x(m: Moment) = wide * (m.since(start) / end.since(start)).toFloat()
            fun y(v: Double) = tall * (1 - v / top).toFloat()
            val grey = Palette.text3.now; val shade = yellows[1].copy(alpha = if (LocalDark.current) 0.32f else 0.22f)
            val ticks = remember(start) { hourTicks(start, end, cal) }.filter { cal.minuteOfDay(it) / 60 % 6 == 0 }
            Canvas(Modifier.matchParentSize()) {
                fun at(p: CaffeinePoint) = Offset(x(p.time).toPx(), y(p.milligrams).toPx())
                fun line(ps: List<CaffeinePoint>) = Path().apply { ps.forEachIndexed { i, p -> at(p).let { if (i == 0) moveTo(it.x, it.y) else lineTo(it.x, it.y) } } }
                for (k in ticks) drawLine(grey.copy(alpha = 0.15f), Offset(x(k).toPx(), 0f), Offset(x(k).toPx(), tall.toPx()), 0.5.dp.toPx())
                drawLine(grey, Offset(0f, y(safe).toPx()), Offset(size.width, y(safe).toPx()), 1.dp.toPx(), pathEffect = dashes(3.dp.toPx(), 4.dp.toPx()))
                val peak = past.minOf { at(it).y }
                drawPath(line(past).apply { lineTo(x(now).toPx(), tall.toPx()); lineTo(at(past.first()).x, tall.toPx()); close() }, Brush.verticalGradient(listOf(shade, shade.copy(alpha = 0f)), peak, tall.toPx()))
                drawPath(line(past), Brush.horizontalGradient(yellows, 0f, x(now).toPx()), style = Stroke(2.dp.toPx(), cap = StrokeCap.Round))
                drawPath(line(future), grey, style = Stroke(1.6.dp.toPx(), pathEffect = dashes(3.dp.toPx(), 3.dp.toPx())))
                drawLine(grey.copy(alpha = 0.5f), Offset(x(now).toPx(), 0f), Offset(x(now).toPx(), tall.toPx()), 1.dp.toPx())
                drawCircle(yellows[2], 4.7.dp.toPx(), at(future.first()))
                if (clear != null && clear > now && clear < end) drawCircle(grey, 3.4.dp.toPx(), Offset(x(clear).toPx(), y(safe).toPx()))
            }
            At(x(now), (-9).dp) { W(tr("Now"), 11.0, FontWeight.SemiBold, Palette.text2, lines = 1) }
            At(wide, y(safe) - 9.dp, 1f) { W(tr("Sleep-safe %lld mg", t), 11.0, color = Palette.text3, lines = 1) }
            for (k in ticks) if (k > start + 5400.0 && k < end - 7200.0) At(x(k) + 3.dp, tall + 10.dp, 0f) { W(hour(k, arabic), 10.0, color = Palette.text2, lines = 1) }
            val points = past + future
            Scrub(points.map { x(it.time) to y(it.milligrams) }, tall, color = { yellows[2] }) { i -> Reading(words.tr("%lld mg", points[i].milligrams.roundedInt()), timeText(points[i].time, arabic)) }
        } }
        W(summary, 13.0, color = Palette.text2)
    }
}
