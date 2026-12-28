package com.wateen.app.ai

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.food.LocalFood
import com.wateen.app.home.Turning
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.app.pages.*
import com.wateen.app.settings.Field
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.LocalProfile
import com.wateen.shared.ai.AIProvider
import com.wateen.shared.ai.Coach
import com.wateen.shared.health.Today
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.intake.on
import com.wateen.shared.intake.water
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.util.UUID
import kotlin.math.abs

// The full Coach page (CoachView.swift): a chat with your own AI about your own numbers.

/** Today's numbers, for Coach's own lines. */
val LocalToday = compositionLocalOf<Today?> { null }
internal val black = always(0x000000)
private val groundTop = Tone(0xDCDDF5, 0x262A5C); private val groundMid = Tone(0xF4F4F8, 0x0B0C12); private val groundEnd = Tone(0xF4F4F8, 0x050507)
private val suggestions = listOf("How was my week?", "Is my protein enough?", "When should I stop caffeine?", "What should I eat tonight?")
internal val goals = listOf("Sleep better", "More energy", "Get fitter", "Lose weight", "Build muscle", "Feel less stressed")

/** Claude, ChatGPT or Gemini; for "Other" a friendly name from the model's. */
@Composable
internal fun assistantName(): String { val ai = LocalAI.current; val p = ai.provider; return (if (p == AIProvider.COMPATIBLE) Coach.friendlyName(ai.model(p)) else null) ?: tr(p.title) }

@Composable
fun CoachPage(now: Moment, prefill: String = "", resume: String? = null) {
    FeatureIntro(IntroSet.CO)
    if (LocalChoices.current.newDesign) return NewCoachPage(now, prefill, resume)
    val desk = LocalCoach.current; val ai = LocalAI.current; val go = LocalGo.current; val words = LocalWords.current; val t = LocalToday.current
    var id by rememberSaveable { mutableStateOf(resume ?: UUID.randomUUID().toString()) }
    val chat = remember(id) { desk.chat(id) }
    var draft by rememberSaveable { mutableStateOf(prefill) }
    val focus = LocalFocusManager.current; val scroll = rememberScrollState(); val on = ai.connected
    fun send(text: String) { focus.clearFocus(); draft = ""; chat.send(text) }
    LaunchedEffect(chat.messages.size, chat.thinking) { if (chat.messages.isNotEmpty()) { withFrameNanos { }; scroll.animateScrollTo(Int.MAX_VALUE) } }

    val name = LocalProfile.current.name.trim(); val morning = Cal().minuteOfDay(now) < 12 * 60; val night = t?.night
    val question = if (morning) {
        if (night != null) lasting(night.asleepMinutes).let { h -> if (name.isEmpty()) tr("Good morning. You slept %@ last night. How did you feel when you woke up?", h) else tr("Good morning, %@. You slept %@ last night. How did you feel when you woke up?", name, h) }
        else if (name.isEmpty()) tr("Good morning. How did you feel when you woke up?") else tr("Good morning, %@. How did you feel when you woke up?", name)
    } else if (name.isEmpty()) tr("How is your day going so far?") else tr("Hi %@. How is your day going so far?", name)
    // Questions that fit today's numbers.
    val fitting = buildList {
        t?.recovery?.score?.let { add(if (it < 34) "Why is my recovery low today?" else if (it >= 67) "How hard should I train today?" else "What does my recovery mean today?") }
        if ((t?.stress?.latest?.value ?: 0.0) >= 2) add("How can I calm my body down?")
        if (night != null && night.asleepMinutes < 360) add("I slept badly. What should I do today?")
    }

    val a = groundTop.now; val b = groundMid.now; val c = groundEnd.now; val right = isArabic
    Column(Modifier.fillMaxSize().drawBehind { drawRect(Brush.linearGradient(listOf(a, b, c), Offset(if (right) size.width else 0f, 0f), Offset(size.width / 2, size.height))) }.imePadding()) {
        Row(Modifier.belowStatusBar().fillMaxWidth().height(50.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            BarButton(Icon.BACK, tr("Back")) { go("") }
            Row(Modifier.padding(start = 4.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                WateenMark(26.dp)
                Box(Modifier.height(28.dp).background(Palette.text.now.copy(alpha = 0.12f), CircleShape).padding(horizontal = 10.dp), Alignment.Center) { W(if (on) assistantName() else tr("Coach"), 13.0, FontWeight.SemiBold, lines = 1) }
            }
            Spacer(Modifier.weight(1f))
            if (on && chat.messages.isNotEmpty()) Box(Modifier.size(40.dp).tap(tr("New conversation")) { chat.stop(); id = UUID.randomUUID().toString() }, Alignment.Center) { Glyph(Icon.COMPOSE, 21.dp, Palette.text, 1.7.dp) }
            MemoryKey(15.0) { go("memory") }
        }
        Column(Modifier.weight(1f).verticalScroll(scroll).padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 16.dp), Arrangement.spacedBy(22.dp)) {
            WeeklyCard(now, on, chat.thinking) { send(words.tr(Coach.WEEKLY)) }
            if (on) {
                if (chat.messages.isEmpty()) {
                    Bubble(Said(false, question, "question"))
                    if (desk.memory.isEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Caps(tr("What's your main goal?"), 13.0)
                        W(tr("Tell Coach once and it will keep it in mind in every answer."), 15.0, color = Palette.text2)
                        Chips(goals, outlined = true) { g -> send(words.tr("My main goal is: %@. Remember it, and ask me one short question about what's driving it.", words.tr(g))) }
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Caps(tr("Try asking"), 13.0); Chips(fitting + suggestions, outlined = false) { send(words.tr(it)) } }
                }
                for (m in chat.messages) key(m.id) { Bubble(m) }
                if (chat.thinking) ThinkingRow()
                chat.error?.let { W(it, 13.0, color = Palette.alert) }
            } else NotConnected()
        }
        if (on) Column(Modifier.aboveNavigation().padding(bottom = 8.dp), Arrangement.spacedBy(10.dp)) {
            if (chat.messages.isEmpty() && !chat.thinking) Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) {
                val said = if (morning) "I woke up feeling %@. Look at last night and today's numbers and tell me what that means for my day, in a few short lines." else "Today I'm feeling %@. Look at my numbers so far and tell me what would help most for the rest of the day, in a few short lines."
                for (w in if (morning) listOf("Rested", "Okay", "Groggy", "Sore", "Stressed") else listOf("Great", "Busy", "Tired", "Stressed", "Hungry"))
                    Box(Modifier.height(40.dp).tap { send(words.tr(said, words.tr(w).lowercase())) }.background(Color.White, CircleShape).padding(horizontal = 16.dp), Alignment.Center) { W(tr(w), 15.0, FontWeight.Medium, black, lines = 1) }
            }
            InputBar(draft, chat.thinking, { draft = it }, chat::stop) { send(draft) }
        }
    }
}

/** "Memory" with its bulb, in a bar. */
@Composable
internal fun MemoryKey(size: Double, weight: FontWeight = FontWeight.Medium, tap: () -> Unit) =
    Row(Modifier.heightIn(min = 44.dp).tap(onClick = tap).padding(horizontal = 4.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { W(tr("Memory"), size, weight, lines = 1); Glyph(Icon.BULB, 21.dp, Palette.text, 1.6.dp) }

@Composable
internal fun Chips(items: List<String>, outlined: Boolean, tap: (String) -> Unit) = FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
    val ink = Palette.text.now
    for (t in items) Box(Modifier.tap { tap(t) }.then(if (outlined) Modifier.border(1.dp, ink.copy(alpha = 0.35f), CircleShape) else Modifier.background(ink.copy(alpha = 0.10f), CircleShape)).padding(horizontal = 14.dp, vertical = 9.dp)) { W(tr(t), 15.0, FontWeight.Medium) }
}

private val inputFill = Tone(0xFFFFFF, 0x15161C)
@Composable
internal fun InputBar(draft: String, thinking: Boolean, change: (String) -> Unit, stop: () -> Unit, round: Boolean = false, send: () -> Unit) {
    val talk = rememberDictation(); Heard(talk, change)
    val shape = RoundedCornerShape(if (round) 28.dp else 18.dp)
    val edge = Brush.horizontalGradient((if (round) listOf(hex(0x7B6CF6), hex(0xE45BD0), hex(0x4FA3F7)) else listOf(hex(0x7B6CF6), hex(0x4FA3F7))).let { if (isArabic) it.reversed() else it })
    Column {
        talk.failed?.let { W(tr(it), 13.0, color = Palette.text2, modifier = Modifier.padding(horizontal = 20.dp).padding(bottom = 8.dp)) }
        Row(Modifier.padding(horizontal = 16.dp).fillMaxWidth().heightIn(min = if (round) 56.dp else 54.dp).background(inputFill.now, shape).border(1.5.dp, edge, shape).padding(start = if (round) 20.dp else 16.dp, end = 6.dp, top = 6.dp, bottom = 6.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Field(draft, if (round) "Ask about your body" else "Ask Wateen anything", Modifier.weight(1f), 16.0, 4, change = change)
            @Composable fun key(icon: Icon, name: String, can: Boolean, tap: () -> Unit) = Box(Modifier.size(36.dp).tap(tr(name), can, onClick = tap).background(if (can) (if (round) Palette.ink.now else Color.White) else Palette.raised.now, CircleShape), Alignment.Center) { Glyph(icon, if (icon == Icon.STOP) 14.dp else 17.dp, if (can) (if (round) Palette.onInk else black) else Palette.text3, 2.6.dp) }
            if (thinking) key(Icon.STOP, "Stop", true, stop)
            else if (draft.isEmpty()) Box(Modifier.size(40.dp).tap(tr(if (talk.listening) "Stop listening" else "Talk")) { if (talk.listening) talk.stop() else talk.start() }, Alignment.Center) { Glyph(if (talk.listening) Icon.WAVEFORM else Icon.MIC, 21.dp, if (talk.listening) Palette.ai else Palette.text, 1.8.dp) }
            else key(Icon.ARROW_UP, "Send", draft.isNotBlank(), send)
        }
    }
}

/** What is heard goes into the field as it comes. */
@Composable
internal fun Heard(talk: Dictation, change: (String) -> Unit) { val put by rememberUpdatedState(change); LaunchedEffect(talk) { snapshotFlow { talk.text }.collect { if (it.isNotEmpty()) put(it) } } }

/** What Coach is doing, with a note once the model is slow. */
@Composable
internal fun ThinkingRow(centred: Boolean = false) = Column(if (centred) Modifier.fillMaxWidth().padding(horizontal = 24.dp) else Modifier, Arrangement.spacedBy(4.dp), if (centred) Alignment.CenterHorizontally else Alignment.Start) {
    var slow by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { kotlinx.coroutines.delay(15_000); slow = true }
    ThinkingStatus(centred = centred)
    if (slow) W(tr("The model is slow right now. It stops by itself after 45 seconds, or tap stop and try a faster model in Settings > AI."), 12.0, color = Palette.text3)
}

@Composable
internal fun HowItAnswers() = Column(Modifier.fillMaxWidth().card(18.dp).padding(20.dp), Arrangement.spacedBy(14.dp)) {
    Caps(tr("How Coach answers"), 13.0)
    W(tr("Every answer is built from numbers Wateen computed on your iPhone, and each claim carries a tag:"), 16.0)
    for ((k, text) in listOf(Claim.MEASURED to "straight from the band or your logs.", Claim.ESTIMATE to "a model's best guess, like caffeine in your body.", Claim.PATTERN to "something that repeated in your data. Likely related, not proven.")) Claimed(k, tr(text), 15.0, Palette.text2)
}

@Composable
private fun NotConnected() {
    val go = LocalGo.current
    HowItAnswers()
    Column(Modifier.fillMaxWidth().card(18.dp).padding(20.dp), Arrangement.spacedBy(12.dp)) {
        W(tr("Connect your AI to switch Coach on"), 19.0, FontWeight.SemiBold)
        W(tr("Use your own Claude, ChatGPT or Gemini key. It stays on this iPhone."), 15.0, color = Palette.text2)
        Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).tap { go("ai") }.background(Color.White, CircleShape), Alignment.Center) { Caps(tr("Connect AI"), 14.0, black) }
    }
}

/** The last 7 days of logs, worked out here, with or without an AI. */
@Composable
internal fun WeeklyCard(now: Moment, connected: Boolean, busy: Boolean, ask: () -> Unit) {
    val entries = LocalFood.current.entries.all; val p = LocalProfile.current; val cal = remember { Cal() }
    val week = remember(entries, now) { val from = cal.startOfDay(now, -6); entries.filter { it.date >= from } }
    val meals = week.filter { it.kind == IntakeEntry.MEAL }; val days = meals.map { cal.startOfDay(it.date) }.distinct().size
    val kcal = if (days > 0) meals.sumOf { it.amount } / days else 0.0; val protein = if (days > 0) meals.sumOf { it.protein ?: 0.0 } / days else 0.0
    val drunk = week.water() / 7; val coffee = week.filter { it.kind == IntakeEntry.CAFFEINE }.sumOf { it.amount } / 7
    Card {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) { CardTitle("This week", Icon.CALENDAR, Palette.ai, Modifier.weight(1f)); ClaimChip(Claim.MEASURED) }
        if (week.isEmpty()) return@Card com.wateen.app.home.PendingNote(tr("Log meals, water and caffeine and your weekly averages show up here."))
        Tiles((if (days > 0) grouped(kcal) else null) to "kcal / day", (if (days > 0) tr("%lld g", protein.roundInt()) else null) to "protein / day", water(drunk) to "water / day")
        val text = buildList {
            if (days > 0) {
                add(tr("Meals logged on %lld of 7 days.", days)); val off = (kcal - p.kcalGoal).toInt()
                add(if (abs(off) < 100) tr("Calories on target.") else tr(if (off > 0) "Calories %lld over your goal on average." else "Calories %lld under your goal on average.", abs(off)))
                if (protein < p.proteinGoal * 0.85) add(tr("Protein below goal."))
            }
            add(if (drunk >= p.waterGoal * 0.9) tr("Water on track.") else tr("Water %lld%% of goal.", (drunk / maxOf(p.waterGoal, 1.0) * 100).toInt()))
            if (coffee > 0) add(tr("Caffeine about %lld mg a day.", coffee.toInt()))
        }
        W(text.joinToString(" "), 13.0, color = Palette.text2)
        if (connected) Box(Modifier.padding(top = 4.dp)) {
            if (busy) Row(Modifier.fillMaxWidth().alpha(0.4f).heightIn(min = 48.dp).border(1.5.dp, Palette.text.now.copy(alpha = 0.7f), CircleShape), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Turning { Glyph(Icon.SYNC, 18.dp, Palette.text) }; Caps(tr("Writing your report…"), 13.0) }
            else WideButton("Write my weekly report", Icon.SPARKLES, onClick = ask)
        }
    }
}
private fun Double.roundInt() = kotlin.math.round(this).toInt()
