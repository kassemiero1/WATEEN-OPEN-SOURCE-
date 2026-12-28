package com.wateen.app.strength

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
import com.wateen.app.design.*
import com.wateen.app.food.WhitePill
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.app.pages.*
import com.wateen.app.settings.Field
import com.wateen.shared.ai.AIMessage
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.keepScreenOn
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.sp
import com.wateen.app.settings.DarkPill
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.OutlinedPill
import com.wateen.app.settings.settingsFill
import com.wateen.shared.intake.typedNumber
import com.wateen.shared.strength.*

// StrengthTrainerView.swift: PROGRESS | MY WORKOUTS | WATEEN WORKOUTS. Logging never changes Strain.

private val soft = Tone(0xE4E6E9, 0x343940)

@Composable
fun StrengthPage(now: Moment, beat: Int?, start: Int = 1) {
    FeatureIntro(IntroSet.ST)
    val go = LocalGo.current; val log = LocalStrength.current; val words = LocalWords.current
    var tab by remember { mutableIntStateOf(start) }
    var building by remember { mutableStateOf<Template?>(null) }; var generating by remember { mutableStateOf(false) }; var info by remember { mutableStateOf(false) }
    fun begin(t: Template) { log.running = Strength.begin(t, words.tr(t.name), Moment.now(), log.sessions.all) }
    Page {
        Column(Modifier.fillMaxSize().belowStatusBar()) {
            Spacer(Modifier.height(44.dp))
            Tabs(listOf("Progress", "My workouts", "Wateen workouts"), tab, Modifier.padding(horizontal = 14.dp), 12.5, true) { tab = it }
            key(tab) { Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(top = 22.dp)) {
                when (tab) {
                    0 -> Progress(now)
                    1 -> Mine({ log.running = Session(words.tr("Workout"), Moment.now(), emptyList()) }, ::begin, { building = it }) { generating = true }
                    else -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        W(tr("Ready-made plans. Start one as it is, or save a copy to My Workouts and change it."), 15.0, color = Palette.text2, modifier = Modifier.padding(bottom = 6.dp))
                        for (t in Strength.workouts) PlanCard(t, "Save a copy", { begin(t) }) { building = Template(words.tr(t.name), t.exercises) }
                    }
                }
                Spacer(Modifier.aboveNavigation().height(40.dp))
            } }
        }
        Box(Modifier.belowStatusBar().fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) {
            BarButton(Icon.CLOSE, tr("Close"), Modifier.align(Alignment.CenterStart)) { go("") }
            Caps(tr("Strength Trainer"), 15.0, modifier = Modifier.align(Alignment.Center).semantics { heading() }, lines = 1)
            BarButton(Icon.INFO, tr("About Strength Trainer"), Modifier.align(Alignment.CenterEnd)) { info = true }
        }
    }
    building?.let { t -> FullSheet { WorkoutBuilder(t) { building = null } } }
    if (generating) FullSheet { GenerateSheet({ generating = false }) { generating = false; building = it } }
    if (info) FullSheet { AboutStrength { info = false } }
    AnimatedVisibility(log.running != null, enter = slideInVertically { it }, exit = slideOutVertically { it }) {
        // Kept while the page slides away.
        val held = remember { arrayOfNulls<Session>(1) }; val s = log.running ?: held[0]; held[0] = s
        if (s != null) SessionPage(s, beat, true, { if (log.running != null) log.running = it }) { log.running = null }
    }
}

/** Words in a row with a line under the picked one. */
@Composable
private fun Tabs(names: List<String>, at: Int, modifier: Modifier, size: Double, even: Boolean, pick: (Int) -> Unit) = Row(modifier.fillMaxWidth(), if (even) Arrangement.Start else Arrangement.spacedBy(36.dp, Alignment.CenterHorizontally)) {
    names.forEachIndexed { i, name ->
        Column((if (even) Modifier.weight(1f) else Modifier.width(IntrinsicSize.Max)).heightIn(min = 44.dp).semantics { selected = i == at }.tap { pick(i) }, Arrangement.spacedBy(10.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            Caps(tr(name), size, if (i == at) Palette.text else Palette.text2, lines = 1, shrinkTo = 0.7)
            Box(Modifier.fillMaxWidth().height(2.5.dp).background(if (i == at) Palette.text.now else Color.Transparent))
        }
    }
}

@Composable
private fun Mine(quick: () -> Unit, begin: (Template) -> Unit, build: (Template) -> Unit, generate: () -> Unit) {
    val log = LocalStrength.current
    if (log.sessions.all.isEmpty()) {
        W(tr("Start a Workout"), 28.0, FontWeight.SemiBold)
        W(tr("Jump right into a workout and log exercises as you go."), 16.0, color = Palette.text2, modifier = Modifier.padding(top = 8.dp, bottom = 22.dp))
    }
    WhitePill("Quick start", tap = quick)
    Box(Modifier.padding(horizontal = 24.dp).padding(top = 30.dp).fillMaxWidth().height(1.dp).background(Palette.separator.now))
    W(tr("My Workouts"), 28.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 28.dp).semantics { heading() })
    if (log.templates.all.isEmpty()) {
        Column(Modifier.padding(top = 18.dp).fillMaxWidth().border(1.5.dp, Color.White.copy(alpha = 0.18f), RoundedCornerShape(24.dp)).padding(horizontal = 16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
            Dumbbell(Modifier.padding(top = 34.dp))
            W(tr("Create your first workout"), 22.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 18.dp), align = TextAlign.Center)
            W(tr("Build a workout in seconds with your AI. Type what you want to train and Wateen does the rest."), 16.0, color = Palette.text2, align = TextAlign.Center)
            WhitePill("Generate with AI", Modifier.padding(horizontal = 22.dp).padding(top = 10.dp, bottom = 28.dp).fillMaxWidth(), tap = generate)
        }
    } else {
        Column(Modifier.padding(top = 18.dp), Arrangement.spacedBy(12.dp)) {
            for (t in log.templates.all) key(t.id) { Held({ log.delete(t) }) { hold -> PlanCard(t, "Edit", { begin(t) }, hold) { build(t) } } }
        }
        WhitePill("Generate with AI", Modifier.padding(top = 18.dp).fillMaxWidth(), tap = generate)
    }
    DarkPill("Build manually", Modifier.padding(top = 14.dp)) { build(Template("", emptyList())) }
}

/** The empty card's dumbbell: a light bar, dark plates, leaning. */
@Composable
private fun Dumbbell(modifier: Modifier) = LeftToRight {
    Canvas(modifier.size(76.dp).graphicsLayer { rotationZ = -20f }.clearAndSetSemantics {}) {
        val u = size.width / 76; val c = center
        fun plate(x: Float, w: Float, h: Float, color: Color) { for (side in listOf(-1, 1)) drawRoundRect(color, Offset(c.x + side * x * u - w * u / 2, c.y - h * u / 2), Size(w * u, h * u), CornerRadius(w * u * 0.4f)) }
        drawRoundRect(hex(0x3A3F4A), Offset(c.x - 14 * u, c.y - 4 * u), Size(28 * u, 8 * u))
        plate(18f, 10f, 44f, hex(0x8C9BFF)); plate(28.5f, 8f, 30f, hex(0x8C9BFF)); plate(35f, 4f, 10f, hex(0x3A3F4A))
    }
}

/** Long press shows Delete. */
@Composable
private fun Held(delete: () -> Unit, content: @Composable (() -> Unit) -> Unit) = Box {
    var open by remember { mutableStateOf(false) }
    content { open = true }
    if (open) DropMenu({ open = false }, listOf(Line(tr("Delete"), Icon.TRASH, danger = true, tap = delete)))
}

@Composable
private fun PlanCard(t: Template, editTitle: String, start: () -> Unit, hold: (() -> Unit)? = null, edit: () -> Unit) = Column(Modifier.fillMaxWidth().then(if (hold == null) Modifier else Modifier.tap(hold = hold) {}).card(18.dp).padding(18.dp), Arrangement.spacedBy(12.dp)) {
    val words = LocalWords.current
    W(if (t.name.isEmpty()) tr("Workout") else tr(t.name), 19.0, FontWeight.SemiBold)
    W(t.exercises.joinToString(" · ") { words.tr(it.name) }, 14.0, color = Palette.text2, lines = 2)
    Caps(tr("%lld exercises · %lld sets", t.exercises.size, t.exercises.sumOf { it.sets.size }), 11.0, Palette.text2)
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.weight(1f).heightIn(min = 40.dp).tap(onClick = start).background(Color.White, CircleShape), Alignment.Center) { Caps(tr("Start"), 12.0, always(0x000000)) }
        Box(Modifier.weight(1f).heightIn(min = 40.dp).tap(onClick = edit).background(soft.now, CircleShape), Alignment.Center) { Caps(tr(editTitle), 12.0) }
    }
}

// Progress

@Composable
private fun Progress(now: Moment) = Column(verticalArrangement = Arrangement.spacedBy(26.dp)) {
    val log = LocalStrength.current; val all = log.sessions.all; val arabic = isArabic; val cal = remember { Cal() }
    val from = Strength.week(now, cal); val week = all.filter { it.start >= from }
    if (all.isEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        W(tr("Start Tracking Your Progress"), 22.0, FontWeight.SemiBold)
        W(tr("Complete a workout with Strength Trainer and you'll see your progress and trends here."), 15.0, color = Palette.body)
    }
    Row(Modifier.height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
        for ((v, l) in listOf("${week.size}" to "Workouts this week", grouped(week.sumOf { it.volume }) to "kg lifted this week", clock(week.sumOf { it.minutes }) to "Time this week"))
            Column(Modifier.weight(1f).fillMaxHeight().semantics(mergeDescendants = true) {}.card(14.dp).padding(14.dp), Arrangement.spacedBy(6.dp)) { W(v, 22.0, FontWeight.Bold, face = Face.NUMBER, lines = 1, shrinkTo = 0.6); W(tr(l), 12.0, color = Palette.body) }
    }
    Column(Modifier.fillMaxWidth().card(18.dp).padding(18.dp), Arrangement.spacedBy(14.dp)) {
        Caps(tr("Weekly volume"), 13.0, Palette.text2, Modifier.semantics { heading() })
        val weeks = Strength.weekly(all, now, cal)
        if (weeks.all { it.second == 0.0 }) W(tr("Finish a workout with weights and reps to see your weekly volume (weight × reps)."), 15.0, color = Palette.text2) else VolumeChart(weeks)
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Caps(tr("Personal records"), 13.0, Palette.text2, Modifier.semantics { heading() })
        val best = Strength.records(all)
        for (name in Strength.keyLifts + best.values.sortedByDescending { it.at }.map { it.exercise }.filter { it !in Strength.keyLifts }) {
            val r = best[name] ?: Strength.bestReps(all, name)
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.card(14.dp).heightIn(min = 64.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { W(tr(name), 17.0, FontWeight.Medium); if (r != null) W(dayMonthYear(r.at, arabic), 13.0, color = Palette.text2) }
                W(when { r != null && r.kg > 0 -> tr("%@ kg × %lld", numberText(r.kg), r.reps); r != null -> tr("%lld reps", r.reps); else -> tr(if (name == "Pull-up") "-- reps" else "-- kg") }, 16.0, FontWeight.SemiBold, if (r == null) Palette.text2 else Palette.text, face = Face.NUMBER, lines = 1)
            }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Caps(tr("Recent workouts"), 13.0, Palette.text2, Modifier.semantics { heading() })
        if (all.isEmpty()) W(tr("Workouts you finish show here. They count towards Strength activity time; Strain stays based on your heart rate."), 15.0, color = Palette.text2)
        for (s in all.takeLast(12).reversed()) key(s.id) { Held({ log.delete(s) }) { hold ->
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.tap(hold = hold) {}.card(14.dp).padding(14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { W(s.name, 16.0, FontWeight.Medium); W(dayMonthYear(s.start, arabic) + " · " + clock(s.minutes), 13.0, color = Palette.text2) }
                W(tr("%@ kg", grouped(s.volume)), 15.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1)
            }
        } }
    }
}

/** Eight weeks of bars with round steps at the side; press and slide to read one. */
@Composable
private fun VolumeChart(weeks: List<Pair<Moment, Double>>) = LeftToRight {
    val arabic = isArabic; val words = LocalWords.current; val top = weeks.maxOf { it.second }
    val step = roundStep(maxOf(top / 3, 1.0)); val most = kotlin.math.ceil(top / step) * step
    val blue = Palette.activity.now; val ink = Palette.text.now; val about = tr("Weekly volume")
    var picked by remember { mutableStateOf<Int?>(null) }
    BoxWithConstraints(Modifier.fillMaxWidth().height(170.dp).semantics { contentDescription = about }) {
        val wide = maxWidth - 46.dp; val tall = 146.dp; val col = wide / 8
        fun y(v: Double) = tall * (1 - (v / most).toFloat())
        Canvas(Modifier.matchParentSize()) {
            var v = 0.0; while (v <= most + 1e-6) { val at = y(v).toPx(); drawLine(ink.copy(alpha = 0.12f), Offset(0f, at), Offset(wide.toPx(), at), 0.5.dp.toPx()); v += step }
            for (i in 0..8 step 2) drawLine(ink.copy(alpha = 0.12f), Offset((col * i).toPx(), 0f), Offset((col * i).toPx(), tall.toPx() + 8.dp.toPx()), 0.5.dp.toPx())
            weeks.forEachIndexed { i, w -> if (w.second > 0) { val at = y(w.second).toPx(); drawRoundRect(blue.copy(alpha = if (picked == null || picked == i) 1f else 0.35f), Offset((col * (i + 0.225f)).toPx(), at), Size((col * 0.55f).toPx(), tall.toPx() - at), CornerRadius(3.dp.toPx())) } }
        }
        var v = 0.0; while (v <= most + 1e-6) { At(wide + 6.dp, y(v), 0f) { W(grouped(v), 11.0, color = Palette.text2, lines = 1) }; v += step }
        for (i in 0..6 step 2) At(col * i + 4.dp, tall + 14.dp, 0f) { W(dayMonth(weeks[i].first, arabic), 11.0, color = Palette.text2, lines = 1) }
        Scrub(weeks.mapIndexed { i, w -> col * (i + 0.5f) to y(w.second) }, tall, picked = { picked = it }) { i -> Reading(words.tr("%@ kg", grouped(weeks[i].second)), words.tr("Week of %@", dayMonth(weeks[i].first, arabic))) }
    }
}

@Composable
fun AboutStrength(close: () -> Unit) = FixedSheet(close, 0.52f) {
    SheetBar("Strength Trainer", null, close)
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp), Arrangement.spacedBy(18.dp)) {
        for (t in listOf("Log your sets as you lift: weight, reps and a rest timer between sets. Wateen fills in last time's weights so you can see if you're getting stronger.",
            "Progress shows your weekly volume (weight × reps added up) and the heaviest set of each exercise.",
            "A finished workout is saved as a Weightlifting activity, so it counts towards Strength activity time. It doesn't change Strain: Strain stays based on your heart rate from the band.",
            "Generate with AI uses the AI you connected in Settings. Only your request is sent, nothing else.")) W(tr(t), 16.0)
        Spacer(Modifier.aboveNavigation())
    }
}
/** A sheet's bar with its title and a word on one side. */
@Composable
private fun SheetBar(title: String, leave: String?, close: () -> Unit) = Box(Modifier.fillMaxWidth().padding(top = 16.dp).height(44.dp).padding(horizontal = 16.dp)) {
    if (leave != null) BarWord(leave, tap = close) else BarWord("Done", Modifier.align(Alignment.CenterEnd), true, tap = close)
    W(tr(title), 17.0, FontWeight.SemiBold, modifier = Modifier.align(Alignment.Center).semantics { heading() }, lines = 1)
}

@Composable
fun GenerateSheet(close: () -> Unit, done: (Template) -> Unit) = FixedSheet(close, 0.52f) {
    val ai = LocalAI.current; val words = LocalWords.current; val scope = rememberCoroutineScope()
    var request by remember { mutableStateOf("") }; var thinking by remember { mutableStateOf(false) }; var note by remember { mutableStateOf<String?>(null) }
    SheetBar("Generate with AI", "Cancel", close)
    Column(Modifier.fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(20.dp), Arrangement.spacedBy(16.dp)) {
        W(tr("What do you want to train?"), 22.0, FontWeight.SemiBold)
        Box(Modifier.fillMaxWidth().card(14.dp).heightIn(min = 70.dp).padding(14.dp)) { Field(request, "e.g. 45 minutes, chest and triceps, dumbbells only", Modifier.fillMaxWidth(), lines = 5) { request = it } }
        note?.let { W(it, 13.0, color = Palette.text2) }
        val typed = request.isNotBlank()
        WhitePill(if (thinking) "Building…" else "Generate with AI", Modifier.alpha(if (typed) 1f else 0.5f).fillMaxWidth(), typed && !thinking) {
            if (!ai.connected) { note = words.tr("Connect your AI in Settings to generate workouts."); return@WhitePill }
            thinking = true
            scope.launch {
                try { Strength.parse(ai.ask(Strength.instructions, listOf(AIMessage(true, request)), 8000, "low"))?.let(done) ?: run { note = words.tr("The AI's answer couldn't be read. Try again.") } }
                catch (e: CancellationException) { throw e } catch (e: Exception) { note = aiErrorText(e, words) } finally { thinking = false }
            }
        }
        W(tr("Uses the AI you connected in Settings. You can change everything before saving."), 13.0, color = Palette.text2)
    }
}

@Composable
fun WorkoutBuilder(t: Template, close: () -> Unit) {
    val log = LocalStrength.current; val words = LocalWords.current
    var name by remember { mutableStateOf(t.name) }; var list by remember { mutableStateOf(t.exercises) }; var picking by remember { mutableStateOf(false) }
    fun edit(e: Exercise, sets: List<LiftSet>) { list = list.map { if (it.id == e.id) it.copy(sets = sets) else it } }
    FormSheet(if (name.isEmpty()) "New workout" else name, close, action = "Save", enabled = list.isNotEmpty(), onAction = { if (log.save(t.copy(name = name.trim().ifEmpty { words.tr("Workout") }, exercises = list))) close() }) {
        FormSection(rows = arrayOf({ FormText(name, "Workout name") { name = it } }))
        for (e in list) key(e.id) { Column {
            Row(verticalAlignment = Alignment.CenterVertically) {
                W(tr(e.name), 17.0, FontWeight.SemiBold, Palette.text2, Modifier.weight(1f).padding(start = 16.dp).semantics { heading() })
                Box(Modifier.size(44.dp, 34.dp).tap(tr("Remove %@", tr(e.name))) { list = list.filter { it.id != e.id } }, Alignment.Center) { Glyph(Icon.TRASH, 20.dp, Palette.alert, 1.8.dp) }
            }
            FormSection(rows = arrayOf<(@Composable () -> Unit)?>(*e.sets.mapIndexed { i, s -> @Composable { key(s.id) { SwipeAway({ edit(e, e.sets.filter { it.id != s.id }) }) { Box(Modifier.background(formCell.now).padding(horizontal = 16.dp, vertical = 6.dp)) { SetRow(i + 1, s, false) { n -> edit(e, e.sets.map { if (it.id == s.id) n else it }) } } } } } }.toTypedArray(),
                { AddRow(Icon.PLUS, "Add set") { edit(e, e.sets + LiftSet(e.sets.lastOrNull()?.kg, e.sets.lastOrNull()?.reps)) } }))
        } }
        FormSection(rows = arrayOf({ AddRow(Icon.PLUS_CIRCLE, "Add exercise") { picking = true } }))
    }
    if (picking) FullSheet { ExercisePicker({ picking = false }) { names -> list = list + names.map { Exercise.plain(it) } } }
}
@Composable private fun AddRow(icon: Icon, title: String, tap: () -> Unit) = FormRow(Modifier.tap(onClick = tap)) { Box(Modifier.width(30.dp)) { Glyph(icon, 20.dp, Palette.brand, 2.dp) }; W(tr(title), 17.0, color = Palette.brand) }

/** Weight and reps for one set; with a check button during a session. */
@Composable
fun SetRow(index: Int, set: LiftSet, check: Boolean = true, change: (LiftSet) -> Unit) = Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
    val feel = LocalHapticFeedback.current; val now by rememberUpdatedState(set)
    W(tr("Set %lld", index), 15.0, color = Palette.text2, modifier = Modifier.width(58.dp), lines = 1, shrinkTo = 0.8)
    Amount("kg", set.kg, KeyboardType.Decimal, Modifier.weight(1f)) { change(now.copy(kg = it)) }
    Amount("reps", set.reps?.toDouble(), KeyboardType.Number, Modifier.weight(1f)) { v -> change(now.copy(reps = v?.toInt())) }
    if (check) Box(Modifier.size(44.dp).semantics { selected = set.done }.tap(tr("Set %lld done", index)) { if (!set.done) feel.performHapticFeedback(HapticFeedbackType.Confirm); change(now.copy(done = !set.done)) }
        .background(if (set.done) Palette.recoveryHigh.now else Palette.raised.now, RoundedCornerShape(10.dp)), Alignment.Center) { Glyph(Icon.CHECK, 19.dp, if (set.done) always(0x000000) else Palette.text, 2.8.dp) }
}
@Composable
private fun Amount(unit: String, value: Double?, keys: KeyboardType, modifier: Modifier, change: (Double?) -> Unit) {
    var text by remember { mutableStateOf(numberText(value)) }
    LaunchedEffect(value) { if (typedNumber(text) != value) text = numberText(value) }
    val hint = tr(unit)
    Row(modifier.background(Palette.raised.now.copy(alpha = 0.6f), RoundedCornerShape(10.dp)).heightIn(min = 44.dp).padding(horizontal = 10.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
        BasicTextField(text, { if (it.length <= 7) { text = it; change(typedNumber(it)) } }, Modifier.weight(1f).semantics { contentDescription = hint }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = keys),
            textStyle = TextStyle(Palette.text.now, 17.sp, FontWeight.SemiBold, fontFamily = LocalFonts.current.number, textAlign = TextAlign.End), cursorBrush = SolidColor(Palette.brand.now)) { field ->
            Box(contentAlignment = Alignment.CenterEnd) { if (text.isEmpty()) W(hint, 17.0, FontWeight.SemiBold, Palette.text3, lines = 1); field() }
        }
        W(hint, 13.0, color = Palette.text2, lines = 1)
    }
}

/** SELECT EXERCISES: search, your own, A to Z, tick several, then ADD. */
@Composable
fun ExercisePicker(close: () -> Unit, start: List<String> = emptyList(), pick: (List<String>) -> Unit) = FixedSheet(close) {
    val words = LocalWords.current; val arabic = isArabic
    var query by remember { mutableStateOf("") }; var picked by remember { mutableStateOf(start) }; var naming by remember { mutableStateOf(false) }; var custom by remember { mutableStateOf("") }
    val sections = remember(query, words) {
        val q = query.trim(); val order = java.text.Collator.getInstance(java.util.Locale.forLanguageTag(if (arabic) "ar" else "en"))
        Strength.all.map { it to words.tr(it) }.filter { (n, w) -> q.isEmpty() || n.contains(q, true) || w.contains(q, true) }.sortedWith { a, b -> order.compare(a.second, b.second) }.groupBy { it.second.take(1).uppercase() }
    }
    Box(Modifier.fillMaxWidth().padding(top = 16.dp).height(44.dp).padding(horizontal = 16.dp)) { BarButton(Icon.BACK, tr("Back"), tap = close); Caps(tr("Select exercises"), 15.0, modifier = Modifier.align(Alignment.Center).semantics { heading() }, lines = 1) }
    Column(Modifier.weight(1f).imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 24.dp), Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth().background(settingsFill.now, RoundedCornerShape(14.dp)).heightIn(min = 50.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Glyph(Icon.SEARCH, 20.dp, Palette.text2, 2.dp); Field(query, "Search for an exercise…", Modifier.weight(1f)) { query = it } }
        val dash = Palette.text2.now.copy(alpha = 0.5f)
        Row(Modifier.padding(top = 6.dp).fillMaxWidth().tap { custom = query.trim(); naming = true }.dashed(dash).padding(6.dp), Arrangement.spacedBy(20.dp), Alignment.CenterVertically) { Thumb(Icon.PLUS, Palette.text); W(tr("Add custom exercise"), 17.0, FontWeight.Medium) }
        for ((letter, names) in sections) {
            W(letter, 15.0, FontWeight.SemiBold, Palette.text2, Modifier.padding(top = 10.dp))
            for ((name, shown) in names) {
                val on = name in picked
                Row(Modifier.fillMaxWidth().semantics { selected = on }.tap(shown) { picked = if (on) picked - name else picked + name }.card(14.dp).then(if (on) Modifier.border(1.5.dp, Palette.recoveryHigh.now, RoundedCornerShape(14.dp)) else Modifier).padding(6.dp), Arrangement.spacedBy(20.dp), Alignment.CenterVertically) {
                    Thumb(Icon.DUMBBELL, Palette.text2); W(shown, 17.0, FontWeight.Medium, modifier = Modifier.weight(1f))
                    Box(Modifier.padding(end = 10.dp).size(24.dp).then(if (on) Modifier.background(Palette.recoveryHigh.now, CircleShape) else Modifier.border(2.dp, Palette.text2.now, CircleShape)), Alignment.Center) { if (on) Glyph(Icon.CHECK, 15.dp, Palette.onInk, 3.4.dp) }
                }
            }
        }
        if (sections.isEmpty()) W(tr("No exercise by that name. Add it as a custom exercise."), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 10.dp))
    }
    Box(Modifier.fillMaxWidth().background(Palette.background.now).aboveNavigation().padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 6.dp)) {
        OutlinedPill(if (picked.isEmpty()) "Add" else tr("Add %lld", picked.size), Palette.recoveryHigh, picked.isNotEmpty()) { pick(picked); close() }
    }
    if (naming) FullSheet { Question("Custom exercise", null, "Add", false, { naming = false }, { Box(Modifier.fillMaxWidth().background(Palette.raised.now, RoundedCornerShape(12.dp)).padding(12.dp)) { Field(custom, "Name", Modifier.fillMaxWidth()) { custom = it } } }) { val n = custom.trim(); if (n.isNotEmpty()) { pick(listOf(n)); close() } } }
}
@Composable private fun Thumb(icon: Icon, color: Tone, width: Int = 64, height: Int = 56) = Box(Modifier.size(width.dp, height.dp).background(Palette.text.now.copy(alpha = 0.08f), RoundedCornerShape(10.dp)), Alignment.Center) { Glyph(icon, 25.dp, color, 1.8.dp) }
private fun Modifier.dashed(color: Color) = drawWithContent { drawContent(); val w = 1.2.dp.toPx(); drawRoundRect(color, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), CornerRadius(14.dp.toPx()), Stroke(w, pathEffect = dashes(5.dp.toPx(), 4.dp.toPx()))) }

// A workout in progress (StrengthSessionView.swift)

@Composable
fun SessionPage(s: Session, beat: Int?, countdown: Boolean, change: (Session) -> Unit, leave: () -> Unit) = Page {
    val log = LocalStrength.current; val choices = LocalChoices.current; val words = LocalWords.current; val arabic = isArabic; val feel = LocalHapticFeedback.current
    var counting by remember { mutableStateOf(countdown && !log.counted(s)) }
    var tab by remember { mutableIntStateOf(if (s.exercises.isEmpty()) 1 else 0) }
    var picking by remember { mutableStateOf(false) }; var menu by remember { mutableStateOf(false) }; var asking by remember { mutableStateOf(false) }
    var rest by remember { mutableStateOf<Moment?>(null) }; var pause by remember { mutableIntStateOf(choices.number("strength.rest").toInt().takeIf { it > 0 } ?: 90) }
    var summary by remember { mutableStateOf<Pair<Session, List<Record>>?>(null) }
    var at by remember { mutableStateOf(if (countdown) Moment.now() else s.start + 754.0) }
    val now by rememberUpdatedState(s)
    LaunchedEffect(countdown) { while (countdown) { delay(1000 - (System.currentTimeMillis() % 1000)); at = Moment.now() } }
    fun finish() { val f = now.copy(minutes = maxOf(0.0, Moment.now().since(now.start) / 60)); log.finish(f)?.let { summary = f to it } }
    fun back() { if (s.doneSets.isEmpty()) leave() else asking = true }
    fun edit(e: Exercise, sets: List<LiftSet>) = change(now.copy(exercises = now.exercises.map { if (it.id == e.id) it.copy(sets = sets) else it }))
    fun remove(e: Exercise) = change(now.copy(exercises = now.exercises.filter { it.id != e.id }))
    BackHandler { back() }
    Column(Modifier.fillMaxSize().keepScreenOn().belowStatusBar().imePadding()) {
        Spacer(Modifier.height(44.dp))
        Tabs(listOf("Live session", "Exercises"), tab, Modifier.padding(top = 4.dp), 13.0, false) { tab = it }
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(top = 20.dp, bottom = 30.dp), Arrangement.spacedBy(16.dp)) {
            if (tab == 0) {
                if (beat != null) Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(Icon.HEART, 20.dp, Palette.recoveryLow); W("$beat", 28.0, FontWeight.Bold, face = Face.NUMBER, lines = 1); W(tr("bpm"), 14.0) }
                if (s.exercises.isEmpty()) { W(tr("Add your first exercise to start logging sets."), 16.0, color = Palette.text2, modifier = Modifier.padding(top = 4.dp)); AddCard { picking = true } }
                for (e in s.exercises) key(e.id) { ExerciseCard(e, { remove(e) }) { sets -> val ticked = sets.count { it.done } > e.sets.count { it.done }; edit(e, sets); if (ticked) { at = Moment.now(); rest = at + pause.toDouble() } } }
            } else {
                for (e in s.exercises) key(e.id) { Row(Modifier.fillMaxWidth().card(14.dp).padding(6.dp).padding(end = 4.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                    Thumb(Icon.DUMBBELL, Palette.text2, 56)
                    Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { W(tr(e.name), 17.0, FontWeight.Medium); W(tr("%lld of %lld sets done", e.sets.count { it.done }, e.sets.size), 13.0, color = Palette.text2) }
                    Box(Modifier.size(44.dp).tap(tr("Remove %@", tr(e.name))) { remove(e) }, Alignment.Center) { Glyph(Icon.MINUS_CIRCLE, 24.dp, Palette.text2, 1.8.dp) }
                } }
                AddCard { picking = true }
            }
        }
        rest?.let { until -> RestBar(until.since(at), { rest = until + 30.0 }) { rest = null } }
        Box(Modifier.aboveNavigation().padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 6.dp)) {
            if (s.exercises.isEmpty()) OutlinedPill("Start first set", enabled = false) {} else if (s.doneSets.isEmpty()) OutlinedPill("Tick a set to finish", enabled = false) {} else WhitePill("Finish workout") { finish() }
        }
    }
    Box(Modifier.belowStatusBar().fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) {
        Box(Modifier.align(Alignment.CenterStart)) {
            BarButton(Icon.MORE, tr("Workout options")) { menu = true }
            if (menu) DropMenu({ menu = false }, listOfNotNull(if (s.doneSets.isEmpty()) null else Line(tr("Finish workout"), Icon.CHECK) { finish() }) + listOf(60, 90, 120, 180).map { n -> Line(tr("Rest between sets") + ": " + tr("%lld s", n), on = n == pause) { pause = n; choices.number("strength.rest", n.toDouble()) } } +
                Line(tr(if (s.doneSets.isEmpty()) "Leave workout" else "Discard workout"), Icon.CLOSE, danger = true) { back() })
        }
        Column(Modifier.align(Alignment.Center).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) { Caps(dayMonthYear(s.start, arabic), 14.0, lines = 1); LeftToRight { W(if (counting) "0:00:00" else clockSeconds(kotlin.math.floor(maxOf(0.0, at.since(s.start)))), 15.0, FontWeight.SemiBold, Palette.text2, face = Face.NUMBER, lines = 1) } }
        BarButton(Icon.PLUS, tr("Add exercise"), Modifier.align(Alignment.CenterEnd)) { picking = true }
    }
    AnimatedVisibility(counting, exit = fadeOut()) { Countdown { log.count(now); at = Moment.now(); change(now.copy(start = at)); counting = false } }
    if (picking) FullSheet { ExercisePicker({ picking = false }) { names -> change(now.copy(exercises = now.exercises + names.map { n -> Exercise(n, Strength.last(log.sessions.all, n) ?: listOf(LiftSet(reps = 10))) })); if (names.isNotEmpty()) tab = 0 } }
    if (asking) Sheet({ asking = false }) { Column(Modifier.fillMaxWidth().padding(vertical = 14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
        W(tr("Leave without saving?"), 17.0, FontWeight.SemiBold); OutlinedPill("Discard workout", Palette.alert) { asking = false; leave() }; WellButton("Keep going") { asking = false }
    } }
    summary?.let { (f, r) -> FullSheet { WorkoutSaved(f, r) { summary = null; leave() } } }
}

@Composable
private fun AddCard(tap: () -> Unit) = Row(Modifier.fillMaxWidth().tap(onClick = tap).background(Palette.recoveryHigh.now.copy(alpha = 0.10f), RoundedCornerShape(14.dp)).dashed(Palette.recoveryHigh.now).padding(6.dp), Arrangement.spacedBy(22.dp), Alignment.CenterVertically) { Thumb(Icon.PLUS, Palette.text, 84, 64); Caps(tr("Add exercise"), 15.0) }

@Composable
private fun ExerciseCard(e: Exercise, remove: () -> Unit, change: (List<LiftSet>) -> Unit) = Column(Modifier.fillMaxWidth().card(18.dp).padding(18.dp), Arrangement.spacedBy(12.dp)) {
    var menu by remember { mutableStateOf(false) }; val sets by rememberUpdatedState(e.sets)
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        W(tr(e.name), 19.0, FontWeight.SemiBold, modifier = Modifier.weight(1f))
        Box { Box(Modifier.size(44.dp, 36.dp).tap(tr("More for %@", tr(e.name))) { menu = true }, Alignment.Center) { Glyph(Icon.MORE, 22.dp, Palette.text, 2.2.dp) }; if (menu) DropMenu({ menu = false }, listOf(Line(tr("Remove exercise"), Icon.TRASH, danger = true, tap = remove))) }
    }
    e.sets.forEachIndexed { i, s -> key(s.id) { SetRow(i + 1, s) { n -> change(sets.map { if (it.id == s.id) n else it }) } } }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
        Small(Icon.PLUS, "Add set", Palette.text) { change(sets + LiftSet(sets.lastOrNull()?.kg, sets.lastOrNull()?.reps)) }
        if (e.sets.size > 1) Small(Icon.MINUS, "Remove set", Palette.text2) { change(sets.dropLast(1)) }
    }
}
@Composable private fun Small(icon: Icon, title: String, color: Tone, tap: () -> Unit) = Row(Modifier.heightIn(min = 40.dp).tap(onClick = tap), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(icon, 17.dp, color, 2.dp); W(tr(title), 15.0, if (color === Palette.text) FontWeight.Medium else FontWeight.Normal, color) }

@Composable
private fun RestBar(seconds: Double, more: () -> Unit, skip: () -> Unit) {
    val left = maxOf(0, seconds.toInt()); val black = always(0x000000); val feel = LocalHapticFeedback.current; val over = seconds <= 0
    var was by remember { mutableStateOf(over) }
    LaunchedEffect(over) { if (over && !was) { repeat(3) { feel.performHapticFeedback(HapticFeedbackType.LongPress); delay(180) } }; was = over }
    val clock = if (left >= 3600) clockSeconds(left.toDouble()) else "${left / 60}:${"%02d".format(java.util.Locale.ROOT, left % 60)}"
    Row(Modifier.padding(horizontal = 16.dp).padding(bottom = 6.dp).fillMaxWidth().background(if (over) Palette.recoveryHigh.now else Color.White, CircleShape).padding(horizontal = 20.dp, vertical = 8.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Glyph(Icon.STOPWATCH, 22.dp, black, 2.dp); W(if (over) tr("Rest over. Next set.") else tr("Rest %@", clock), 17.0, FontWeight.SemiBold, black, Modifier.weight(1f), Face.NUMBER, lines = 1, shrinkTo = 0.7)
        Box(Modifier.size(48.dp, 40.dp).tap(tr("Add 30 seconds"), onClick = more), Alignment.Center) { LeftToRight { W(if (isArabic) "+30" else "+30s", 15.0, FontWeight.SemiBold, black, lines = 1) } }
        Box(Modifier.heightIn(min = 40.dp).widthIn(min = 44.dp).tap(onClick = skip), Alignment.Center) { Caps(tr("Skip"), 12.0, black) }
    }
}

/** WHOOP's full-screen blue 3, 2, 1 before a workout starts. */
@Composable
fun Countdown(still: Boolean = false, finished: () -> Unit) {
    var n by remember { mutableIntStateOf(3) }
    LaunchedEffect(Unit) { if (!still) { repeat(3) { delay(1000); if (n > 1) n-- }; finished() } }
    val about = tr("Starting in %lld", n)
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(hex(0x62A6E6), hex(0x0088E6), hex(0x12285C)))).tap(enabled = false) {}.clearAndSetSemantics { contentDescription = about; liveRegion = LiveRegionMode.Polite }, Alignment.Center) {
        AnimatedContent(n, transitionSpec = { (fadeIn() + slideInVertically { -it / 3 }) togetherWith (fadeOut() + slideOutVertically { it / 3 }) }, label = "count") { W("$it", 120.0, FontWeight.Bold, always(0xFFFFFF), lines = 1) }
    }
}

/** After Finish: time, sets, volume and any new records. */
@Composable
fun WorkoutSaved(s: Session, records: List<Record>, close: () -> Unit) = FixedSheet(close) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).padding(top = 44.dp), Arrangement.spacedBy(22.dp)) {
        Box(Modifier.align(Alignment.CenterHorizontally).size(66.dp).background(Palette.recoveryHigh.now, CircleShape), Alignment.Center) { Glyph(Icon.CHECK, 36.dp, always(0x0E1214), 3.dp) }
        W(tr("Workout saved"), 26.0, FontWeight.SemiBold, modifier = Modifier.fillMaxWidth(), align = TextAlign.Center)
        Row(Modifier.height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) { for ((v, l) in listOf(clock(s.minutes) to "Time", "${s.doneSets.size}" to "Sets", grouped(s.volume) to "kg lifted"))
            Column(Modifier.weight(1f).fillMaxHeight().semantics(mergeDescendants = true) {}.card(14.dp).padding(14.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) { W(v, 22.0, FontWeight.Bold, face = Face.NUMBER, lines = 1, shrinkTo = 0.6); W(tr(l), 12.0, color = Palette.text2, align = TextAlign.Center) } }
        if (records.isNotEmpty()) Column(Modifier.fillMaxWidth().card(18.dp).padding(18.dp), Arrangement.spacedBy(10.dp)) {
            Caps(tr("New personal records"), 13.0, Palette.text2)
            for (r in records) Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(Icon.TROPHY, 21.dp, Palette.caution); W(tr(r.exercise), 17.0, modifier = Modifier.weight(1f)); W(tr("%@ kg × %lld", numberText(r.kg), r.reps), 17.0, FontWeight.SemiBold, lines = 1) }
        }
        W(tr("Saved as a Weightlifting activity: it counts towards Strength activity time. Strain stays based on your heart rate."), 13.0, color = Palette.text2)
        WhitePill("Done", tap = close)
    }
}
