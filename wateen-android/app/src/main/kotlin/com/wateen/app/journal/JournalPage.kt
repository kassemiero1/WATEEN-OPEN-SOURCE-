package com.wateen.app.journal

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.ai.LocalAI
import com.wateen.app.ai.aiErrorText
import com.wateen.app.ai.rememberDictation
import com.wateen.app.design.*
import com.wateen.app.food.WhitePill
import com.wateen.app.home.Turning
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.app.pages.*
import com.wateen.app.settings.Field
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.LocalProfile
import com.wateen.app.settings.TimeField
import com.wateen.shared.ai.AIMessage
import com.wateen.shared.ai.latinDigits
import com.wateen.shared.journal.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// JournalView.swift: a day pager and pills, Smart log, behaviors with ✕ and ✓, notes, and a Done that stays.

private val sand = hex(0xC9AE8C)
private val middle = Tone(0xD9D2C8, 0x6D6E6E)

@Composable
fun JournalPage(now: Moment, picking: Boolean = false, morning: Boolean = false) {
    if (!morning) FeatureIntro(IntroSet.JR)
    val go = LocalGo.current; val log = LocalJournal.current; val ai = LocalAI.current; val words = LocalWords.current; val arabic = isArabic
    val cal = remember { Cal() }; val today = cal.startOfDay(now); val scope = rememberCoroutineScope(); val feel = LocalHapticFeedback.current
    val woman = LocalProfile.current.sex == "woman"; val choices = LocalChoices.current; val name = LocalProfile.current.name.substringBefore(' ')
    val habits = log.active.filter { !it.womenOnly || woman }
    var date by remember { mutableStateOf(if (morning) cal.startOfDay(today, -1) else today) }
    var day by remember { mutableStateOf(log.day(date, cal)) }
    // The first morning starts with the habits picked for you.
    var starting by remember { mutableStateOf(morning && !LocalPicked.on(choices)) }
    var quick by remember { mutableStateOf("") }; var typing by remember { mutableStateOf(false) }
    var thinking by remember { mutableStateOf(false) }; var note by remember { mutableStateOf<String?>(null) }
    var editing by remember { mutableStateOf(picking) }; var saved by remember { mutableStateOf(false) }
    val talk = rememberDictation(); val focus = remember { FocusRequester() }

    // Answers save as you go; an untouched day isn't written.
    fun keep(e: JournalEntry) { if (e.answers.isNotEmpty() || e.notes.isNotEmpty() || log.has(e.day, cal)) log.save(e, cal) }
    fun show(d: Moment) { keep(day); date = d; day = log.day(d, cal) }
    val latest by rememberUpdatedState(day)
    LaunchedEffect(day) { delay(600); keep(day) }
    DisposableEffect(Unit) { onDispose { keep(latest) } }
    fun fill() {
        if (thinking || quick.isBlank()) return
        if (!ai.connected) { note = words.tr("Connect your AI in Settings to use smart log."); return }
        thinking = true; val about = day.day
        scope.launch {
            try {
                val reply = latinDigits(ai.ask(Journal.instructions(habits), listOf(AIMessage(true, quick)), 8000, "low"))
                // The answers go to the day they were about, also after moving to another.
                val (new, n) = Journal.apply(reply, if (day.day == about) day else log.day(about, cal), habits.map { it.id }.toSet(), cal)
                if (day.day == about) day = new else keep(new)
                note = if (n == 0) words.tr("Nothing matched your habits.") else words.tr("Filled in %lld answers. Check them below.", n)
                if (n > 0) { quick = ""; typing = false }
            } catch (e: CancellationException) { throw e } catch (e: Exception) { note = aiErrorText(e, words) } finally { thinking = false }
        }
    }
    var heard by remember { mutableStateOf(false) }
    LaunchedEffect(talk.listening) { if (heard && !talk.listening && talk.text.isNotBlank()) { quick = talk.text; fill() }; heard = talk.listening }

    if (starting) return JournalStart(now, { go("") }) { LocalPicked.done(choices); starting = false }
    Box(Modifier.fillMaxSize().background(Palette.pageBottom.now).background(Brush.verticalGradient(0f to sand, 0.22f to middle.now, 0.52f to Palette.pageBottom.now))) {
        Column(Modifier.fillMaxSize().imePadding().fadesUnder().verticalScroll(rememberScrollState())) {
            Spacer(Modifier.belowStatusBar().height(44.dp))
            Column(Modifier.padding(horizontal = 20.dp)) {
                Row(Modifier.fillMaxWidth().padding(top = 16.dp), Arrangement.spacedBy(40.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                    val title = if (cal.sameDay(date, today)) tr("Today") else if (cal.daysBetween(date, today) == 1) tr("Yesterday") else weekday(date, arabic, false)
                    Arrow(Icon.BACK, "Previous day", date > cal.addingDays(today, -6)) { show(cal.addingDays(date, -1)) }
                    Box(Modifier.widthIn(min = 110.dp), Alignment.Center) { Caps(title, 15.0, lines = 1) }
                    Arrow(Icon.FORWARD, "Next day", date < today) { show(cal.addingDays(date, 1)) }
                }
                DayPills(today, date, cal, Modifier.padding(top = 22.dp), { d -> val a = (if (d == day.day) day else log.day(d, cal)).answers.keys; val n = habits.count { it.id in a }; if (n == 0) 0f else if (n >= habits.size) 1f else n / habits.size.toFloat() }, ::show)
                val about = dayMonthLong(date, arabic); val greets = morning && cal.daysBetween(date, today) == 1
                if (greets) W(if (name.isEmpty()) tr("Good morning") else tr("Good morning, %@", name), 17.0, FontWeight.Medium, Palette.text2, Modifier.padding(top = 34.dp))
                W(if (greets) tr("How was yesterday?") else tr(if (cal.sameDay(date, today)) "What's happening today, %@?" else "What happened on %@?", about), 30.0, FontWeight.SemiBold, modifier = Modifier.padding(top = if (greets) 4.dp else 34.dp))

                CompositionLocalProvider(LocalDark provides true) { Column(Modifier.padding(top = 26.dp).fillMaxWidth().background(Brush.horizontalGradient(listOf(hex(0x2A2A48), hex(0x273544))), RoundedCornerShape(26.dp)).border(1.5.dp, hex(0x4A47A0).copy(alpha = 0.7f), RoundedCornerShape(26.dp)).padding(20.dp), Arrangement.spacedBy(18.dp)) {
                    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Glyph(Icon.SPARKLES, 23.dp, Palette.ai); W(tr("Smart log with AI"), 18.0, FontWeight.Medium, modifier = Modifier.weight(1f)); if (thinking) Turning { Glyph(Icon.SYNC, 18.dp) } }
                    if (typing || quick.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp), horizontalAlignment = Alignment.End) {
                        Box(Modifier.fillMaxWidth().background(Color.White.copy(alpha = 0.08f), RoundedCornerShape(12.dp)).padding(12.dp)) { Field(quick, "e.g. two coffees, dinner at 11, phone in bed", Modifier.fillMaxWidth().focusRequester(focus), lines = 4) { quick = it } }
                        val on = quick.isNotBlank() && !thinking
                        Box(Modifier.alpha(if (on) 1f else 0.5f).heightIn(min = 36.dp).tap(enabled = on, onClick = ::fill).background(Color.White.copy(alpha = 0.12f), CircleShape).padding(horizontal = 16.dp), Alignment.Center) { Caps(tr("Fill in"), 12.0) }
                        LaunchedEffect(typing) { if (typing) runCatching { focus.requestFocus() } }
                    }
                    if (talk.listening) W(talk.text.ifEmpty { tr("Listening…") }, 15.0, color = Palette.body)
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        LogKey(if (typing) "Hide" else "Text", Icon.KEYBOARD, false, !thinking) { typing = !typing }
                        LogKey(if (talk.listening) "Stop" else "Talk", if (talk.listening) Icon.STOP else Icon.MIC, true, !thinking) { if (talk.listening) talk.stop() else { note = null; talk.start() } }
                    }
                    W(note ?: tr(talk.failed ?: "Say or type what happened, in English or Arabic. Your connected AI fills in the answers below for you to check."), 13.0, color = Palette.body)
                } }

                Box(Modifier.padding(top = 36.dp)) { SectionLine("Behaviors") }
                Column(Modifier.padding(top = 14.dp), Arrangement.spacedBy(12.dp)) { for (h in habits) key(h.id, date) { Behavior(h, day.answers[h.id], cal, date) { a -> day = day.copy(answers = if (a == null) day.answers - h.id else day.answers + (h.id to a)) } } }

                val left = habits.filter { it.id !in day.answers }
                if (day.answers.isNotEmpty() && left.isNotEmpty()) Box(Modifier.padding(top = 14.dp).fillMaxWidth().heightIn(min = 48.dp).tap { day = day.copy(answers = day.answers + left.associate { it.id to Answer(false) }) }.border(1.dp, Palette.text.now.copy(alpha = 0.3f), CircleShape), Alignment.Center) { Caps(tr("No to the rest"), 13.0) }
                Row(Modifier.padding(top = 14.dp).fillMaxWidth().tap { editing = true }.padding(vertical = 8.dp), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Glyph(Icon.PLUS, 15.dp, Palette.ai, 2.dp); W(tr("Add or remove habits"), 15.0, FontWeight.SemiBold, Palette.ai) }

                Caps(tr("Notes"), 13.0, Palette.text2, Modifier.padding(top = 30.dp).semantics { heading() })
                Box(Modifier.padding(top = 10.dp).fillMaxWidth().card(16.dp).heightIn(min = 93.dp).padding(16.dp)) { Field(day.notes, if (date == today) "Anything else about today?" else "Anything else about that day?", Modifier.fillMaxWidth(), lines = 8) { day = day.copy(notes = it) } }
                W(tr("After about 2 weeks of answers, Lab > Patterns shows which habits go with better or worse nights for you."), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 14.dp))
            }
            Spacer(Modifier.aboveNavigation().height(130.dp))
        }
        Box(Modifier.belowStatusBar().fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) {
            BarButton(Icon.CLOSE, tr("Close"), Modifier.align(Alignment.CenterStart)) { talk.stop(); go("") }
            Caps(tr("Journal"), 15.0, modifier = Modifier.align(Alignment.Center).semantics { heading() })
            BarButton(Icon.PENCIL, tr("Choose habits"), Modifier.align(Alignment.CenterEnd)) { editing = true }
        }
        Box(Modifier.align(Alignment.BottomCenter).aboveNavigation().padding(horizontal = 22.dp).padding(bottom = 6.dp).shadow(1.dp, CircleShape)) {
            WhitePill("Done") { talk.stop(); log.save(day, cal); feel.performHapticFeedback(HapticFeedbackType.Confirm); saved = true }
        }
        AnimatedVisibility(saved, enter = fadeIn()) {
            Column(Modifier.fillMaxSize().background(Palette.background.now.copy(alpha = 0.94f)), Arrangement.spacedBy(10.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                Box(Modifier.size(64.dp).background(Palette.recoveryHigh.now, CircleShape), Alignment.Center) { Glyph(Icon.CHECK, 32.dp, Palette.background, 2.6.dp) }
                W(tr("Saved"), 22.0, FontWeight.Bold)
                val n = Journal.streak(log.days.all, now, cal); if (n > 1) W(tr("%lld days in a row", n), 17.0, color = Palette.text2)
            }
            LaunchedEffect(Unit) { delay(1100); go("") }
        }
    }
    if (editing) FullSheet { HabitPicker { editing = false } }
}

/** What scrolls under the bar fades away, so a coloured page shows behind it. */
@Composable
fun Modifier.fadesUnder(): Modifier {
    val bar = LocalStatusBar.current ?: WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    return graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent { drawContent(); drawRect(Brush.verticalGradient(0f to Color.Transparent, 0.5f to Color.Black.copy(alpha = 0.12f), 1f to Color.Black, startY = 0f, endY = (bar + 54.dp).toPx()), blendMode = BlendMode.DstIn) }
}

@Composable
private fun Arrow(icon: Icon, label: String, on: Boolean, tap: () -> Unit) = Box(Modifier.size(44.dp).alpha(if (on) 1f else 0.5f).tap(tr(label), on, onClick = tap), Alignment.Center) { Glyph(icon, 20.dp, Palette.text, 2.6.dp) }

/** Seven days ending today: a tick when every behavior is answered, a partial ring when some are. [share] is how many. */
@Composable
private fun DayPills(today: Moment, picked: Moment, cal: Cal, modifier: Modifier, share: (Moment) -> Float, pick: (Moment) -> Unit) = Row(modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
    val arabic = isArabic; val green = Palette.recoveryHigh.now
    for (i in 6 downTo 0) {
        val d = cal.startOfDay(today, -i); val on = d == picked; val s = share(d)
        val state = if (s >= 1f) tr("Done") else if (s > 0f) tr("Partly done") else ""; val name = dayMonthYear(d, arabic)
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { selected = on; stateDescription = state }.tap(name) { pick(d) }.then(if (on) Modifier.border(2.5.dp, Color.White, CircleShape) else Modifier).background(Color.White.copy(alpha = 0.12f), CircleShape).padding(vertical = 12.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
            W(weekday(d, arabic, true), 15.0, color = Palette.text2, lines = 1, shrinkTo = 0.6); W(dayNumber(d), 19.0, FontWeight.SemiBold, lines = 1)
            if (s >= 1f) Box(Modifier.size(22.dp).background(green, CircleShape), Alignment.Center) { Glyph(Icon.CHECK, 12.dp, always(0x000000), 3.dp) }
            else Canvas(Modifier.size(22.dp)) { drawCircle(Color.White.copy(alpha = 0.25f)); if (s > 0) drawArc(green, -90f, 360 * s, false, Offset.Zero, size, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round)) }
        }
    }
}

@Composable
private fun RowScope.LogKey(title: String, icon: Icon, lit: Boolean, on: Boolean, tap: () -> Unit) {
    val shape = RoundedCornerShape(16.dp)
    Row(Modifier.weight(1f).heightIn(min = 52.dp).tap(enabled = on, onClick = tap).background(Brush.horizontalGradient(if (lit) listOf(hex(0x3B3D6E), hex(0x34506A)) else List(2) { hex(0x3F4452) }), shape).border(1.dp, if (lit) hex(0x5B57C8) else Color.White.copy(alpha = 0.12f), shape), Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        Glyph(icon, 21.dp, if (lit) always(0x8C9BFF) else always(0xFFFFFF), 1.6.dp); Caps(tr(title), 14.0, lines = 1)
    }
}

/** One behavior: the question, then square ✕ and ✓. Follow-ups open under a yes. */
@Composable
private fun Behavior(h: Habit, a: Answer?, cal: Cal, date: Moment, change: (Answer?) -> Unit) = Column(Modifier.fillMaxWidth().card(18.dp).padding(horizontal = 22.dp, vertical = 18.dp), Arrangement.spacedBy(14.dp)) {
    val feel = LocalHapticFeedback.current
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        W(tr(h.question), 17.0, FontWeight.Medium, modifier = Modifier.weight(1f).padding(end = 8.dp))
        for (yes in listOf(false, true)) {
            val on = a?.yes == yes
            Box(Modifier.size(46.dp).semantics { selected = on }.tap(tr(if (yes) "Yes" else "No")) { feel.performHapticFeedback(HapticFeedbackType.SegmentTick); change(if (on) null else Answer(yes, a?.time, a?.count)) }
                .background(if (on) (if (yes) Palette.recoveryHigh.now else Color.White) else Palette.raised.now, RoundedCornerShape(10.dp)), Alignment.Center) { Glyph(if (yes) Icon.CHECK else Icon.CLOSE, 18.dp, if (on) always(0x000000) else Palette.text, 2.6.dp) }
        }
    }
    if (a?.yes == true) when (h.followUp) {
        FollowUp.NONE -> {}
        FollowUp.TIME -> TimeField("What time?", a.time?.let(cal::minuteOfDay) ?: (21 * 60), 17.0) { change(a.copy(time = cal.startOfDay(date) + it * 60.0)) }
        FollowUp.COUNT -> Row(verticalAlignment = Alignment.CenterVertically) { val n = a.count ?: 1; W(tr("How many: %lld", n), 13.0, modifier = Modifier.weight(1f)); StepPill(if (n > 1) ({ change(a.copy(count = n - 1)) }) else null, if (n < 20) ({ change(a.copy(count = n + 1)) }) else null) }
    }
}

/** Choose which habits to answer, or add your own. */
@Composable
fun HabitPicker(close: () -> Unit) {
    val log = LocalJournal.current; val words = LocalWords.current; val woman = LocalProfile.current.sex == "woman"
    var query by remember { mutableStateOf("") }; var own by remember { mutableStateOf("") }
    val q = query.trim().lowercase(); val picked = log.selected
    Box {
        FormSheet("Choose habits", close, leave = "", action = "Done", onAction = close) {
            FormSection(null, null, false, { FormRow { Field(own, "Add your own habit", Modifier.weight(1f)) { own = it }; val on = own.isNotBlank(); Box(Modifier.tap(enabled = on) { log.add(own); own = "" }.padding(8.dp)) { W(tr("Add"), 17.0, color = if (on) Palette.brand else Palette.text3) } } })
            val suggested = rememberPicks().filter { it.id !in picked }
            if (q.isEmpty() && suggested.isNotEmpty()) FormSection("Suggested for you", "From your age, sex, what you track and the region your phone is set to. Worked out on this phone.", false, *suggested.mapNotNull { p -> log.habits.firstOrNull { it.id == p.id }?.let { p to it } }.map { (p, h) -> @Composable {
                FormRow(Modifier.tap { log.toggle(h.id) }) { Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(tr(h.title), 17.0); W(tr(p.why), 12.0, color = Palette.ai) }; Glyph(Icon.PLUS, 18.dp, Palette.ai, 2.dp) }
            } }.toTypedArray())
            for (g in Group.entries) {
                val items = log.habits.filter { it.group == g && (!it.womenOnly || woman) && (q.isEmpty() || q in words.tr(it.title).lowercase() || q in it.title.lowercase()) }
                if (items.isNotEmpty()) key(g) { FormSection(g.title, null, false, *items.map { h -> @Composable {
                    val on = h.id in picked
                    FormRow(Modifier.semantics { selected = on }.tap { log.toggle(h.id) }) {
                        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(tr(h.title), 17.0); W(tr(h.question), 12.0, color = Palette.text2) }
                        if (on) Box(Modifier.size(21.dp).background(Palette.ai.now, CircleShape), Alignment.Center) { Glyph(Icon.CHECK, 12.dp, formCell, 2.4.dp) } else Box(Modifier.size(21.dp).border(1.5.dp, Palette.text3.now, CircleShape))
                    }
                } }.toTypedArray()) }
            }
            Spacer(Modifier.height(50.dp))
        }
        Row(Modifier.align(Alignment.BottomCenter).imePadding().aboveNavigation().padding(horizontal = 24.dp).padding(bottom = 10.dp).fillMaxWidth().shadow(10.dp, CircleShape).background(formCell.now, CircleShape).height(48.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Glyph(Icon.SEARCH, 19.dp, Palette.text, 2.dp); Field(query, "Search habits", Modifier.weight(1f)) { query = it }
        }
    }
}
