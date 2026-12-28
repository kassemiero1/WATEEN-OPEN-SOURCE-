package com.wateen.app.ai

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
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
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.food.LocalFood
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.LocalProfile
import com.wateen.shared.ai.Coach
import com.wateen.shared.ai.CoachAnswer
import com.wateen.shared.ai.CoachBlock
import com.wateen.shared.ai.CoachNumber
import com.wateen.shared.ai.CoachTopic
import com.wateen.shared.health.Week
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.util.UUID
import kotlin.math.exp

// The new design's Coach (NewCoach.swift). The same chats, memory and questions to the AI as before; only the layout differs.

/** Reads the last week of the numbers an answer can speak about. */
val LocalCoachWeek = staticCompositionLocalOf<(suspend () -> Week)?> { null }
/** Leaves Coach's window for a page of the app. */
val LocalLeave = staticCompositionLocalOf<((String) -> Unit)?> { null }

private val violet = hex(0x7B6CF6); private val pink = hex(0xE45BD0); private val blue = hex(0x4FA3F7)
private val coachTop = Tone(0xF1EFFA, 0x171B24); private val coachEnd = Tone(0xF5F6F7, 0x080A0C); private val coachLight = Tone(0xC9BDF7, 0x4A37A2, 0.62f, 0.55f)

/** Coach's ground: a violet light behind the mark. */
@Composable
internal fun Modifier.coachGround(): Modifier {
    val a = coachTop.now; val b = coachEnd.now; val c = coachLight.now
    return drawBehind {
        drawRect(Brush.verticalGradient(listOf(a, b)))
        val at = Offset(size.width / 2, 170.dp.toPx()); val r = 390.dp.toPx()
        drawCircle(Brush.radialGradient(listOf(c, c.copy(alpha = 0f)), at, r), r, at)
    }
}

/** One heartbeat, over 0…1. */
private fun beat(x: Float): Float {
    fun g(m: Float, w: Float, h: Float) = h * exp(-((x - m) * (x - m)) / (2 * w * w))
    return g(.36f, .02f, .12f) + g(.44f, .0085f, -.16f) + g(.47f, .0085f, 1f) + g(.5f, .009f, -.34f) + g(.6f, .03f, .2f)
}

/** The vein: a heartbeat passing along a line. [speed]: beats a second; 0 stands still. */
@Composable
internal fun Vein(height: Dp, amp: Dp, speed: Float, modifier: Modifier = Modifier, fades: Boolean = true) {
    val still = LocalStill.current || speed == 0f
    val at = remember { mutableFloatStateOf(0.03f) }; val pace by rememberUpdatedState(speed)
    if (!still) LaunchedEffect(Unit) { var last = 0L; while (true) withFrameNanos { if (last != 0L) at.floatValue = (at.floatValue - (it - last) / 1e9f * pace + 1f) % 1f; last = it } }
    val path = remember { Path() }; val mirrored = !fades && LocalLayoutDirection.current == LayoutDirection.Rtl
    Canvas(modifier.fillMaxWidth().height(height).clearAndSetSemantics {}) {
        path.rewind()
        val beats = size.width / 201.dp.toPx(); val step = 1.5.dp.toPx(); val off = at.floatValue; val a = amp.toPx(); val mid = size.height / 2
        var x = 0f
        while (x <= size.width) { val y = mid - beat((x / size.width * beats + off) % 1f) * a; if (x == 0f) path.moveTo(0f, y) else path.lineTo(x, y); x += step }
        // Beside the mark the line starts at the mark, so in Arabic its colours run from the right.
        val brush = Brush.horizontalGradient(0f to (if (fades) violet.copy(alpha = 0f) else violet), .25f to violet, .5f to pink, .75f to blue, 1f to blue.copy(alpha = 0f), startX = if (mirrored) size.width else 0f, endX = if (mirrored) 0f else size.width)
        drawPath(path, brush, 0.10f, Stroke(9.dp.toPx(), join = StrokeJoin.Round)); drawPath(path, brush, 0.18f, Stroke(5.dp.toPx(), join = StrokeJoin.Round))
        drawPath(path, brush, 1f, Stroke(2.dp.toPx(), join = StrokeJoin.Round))
    }
}

private val markIn = Tone(0xFFFFFF, 0x241D4D); private val markOut = Tone(0xFFFFFF, 0x12131D)
/** The mark on its vein. */
@Composable
private fun MarkOnVein(fast: Boolean, modifier: Modifier = Modifier) = LeftToRight {
    Box(modifier.fillMaxWidth().height(if (fast) 176.dp else 150.dp), Alignment.Center) {
        Vein(if (fast) 176.dp else 150.dp, if (fast) 72.dp else 46.dp, if (fast) 0.75f else 0.28f)
        val a = markIn.now; val b = markOut.now; val glow = violet.copy(alpha = if (LocalDark.current) 0.5f else 0.3f)
        Box(Modifier.drawBehind { val r = 76.dp.toPx(); drawCircle(Brush.radialGradient(0.4f to glow, 1f to glow.copy(alpha = 0f), center = center, radius = r), r) }
            .background(b.copy(alpha = 0.45f), CircleShape).padding(7.dp).background(Brush.radialGradient(listOf(a, b)), CircleShape)) { WateenMark(76.dp) }
    }
}

/** The small vein over an answer: it moves while the answer is on its way. */
@Composable
internal fun CoachLine(moving: Boolean) =
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { WateenMark(30.dp); Vein(28.dp, 10.dp, if (moving) 0.75f else 0f, Modifier.weight(1f).alpha(0.85f), fades = false) }

/** Today's three rings, lit one after the other while Coach thinks. */
@Composable
private fun Reading() {
    val t = LocalToday.current ?: return; if (LocalChoices.current.hideRecovery) return
    val still = LocalStill.current; var lit by remember { mutableIntStateOf(if (still) 3 else 0) }
    LaunchedEffect(Unit) { if (!still) while (lit < 3) { kotlinx.coroutines.delay(700); lit++ } }
    val score = t.recovery?.score; val strain = t.strain?.strain; val sleep = t.sleepPercent
    if (score == null && strain == null && sleep == null) return
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(30.dp, Alignment.CenterHorizontally)) {
        @Composable fun one(i: Int, title: String, share: Double?, tone: Tone, text: String?) {
            val a by animateFloatAsState(if (lit > i) 1f else 0.35f, label = "lit")
            Column(Modifier.alpha(a).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(9.dp), Alignment.CenterHorizontally) { Dial(share, tone, 64.dp, 5.5.dp) { DialNumber(text, size = 19.0) }; Caps(tr(title), 10.5, lines = 1) }
        }
        one(0, "Sleep", sleep?.div(100.0), Palette.sleep, sleep?.toString())
        one(1, "Recovery", score?.div(100.0), score?.let(Palette::recovery) ?: Palette.recoveryHigh, score?.toString())
        one(2, "Strain", strain?.div(21), Palette.activity, strain?.let { decimal(it) })
    }
}

/** The numbers an answer spoke about, from the band, not from the AI. A tile opens its trend. */
@Composable
internal fun AnswerNumbers(text: String) {
    val t = LocalToday.current ?: return; val load = LocalCoachWeek.current
    fun value(n: CoachNumber): Double? = when (n) {
        CoachNumber.SLEEP -> t.night?.asleepMinutes?.div(60); CoachNumber.RECOVERY -> t.recovery?.score?.toDouble()
        CoachNumber.HRV -> t.night?.rmssd; CoachNumber.RESTING_HR -> t.night?.restingHR; CoachNumber.STRAIN -> t.strain?.strain
    }
    val shown = remember(text, t) { CoachAnswer.numbers(text).filter { value(it) != null }.take(2) }
    if (shown.isEmpty()) return
    val week by produceState<Week?>(null, t) { value = load?.invoke() }
    val leave = LocalLeave.current; val go = LocalGo.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Caps(tr("Your numbers today"), 12.5, modifier = Modifier.padding(top = 4.dp).semantics { heading() })
        CompositionLocalProvider(LocalGo provides (leave ?: go)) { Two { for (n in shown) {
            val usual = week?.usual?.get(n.metric); val days = week?.of(n.metric).orEmpty(); val m = Modifier.weight(1f).fillMaxHeight()
            when (n) {
                CoachNumber.SLEEP -> PageTile("Hours of sleep", "trend/SLEEP_HOURS", Palette.sleep, value(n), usual, days, step = 0.05, modifier = m) { clock(it * 60) }
                CoachNumber.RECOVERY -> PageTile("Recovery", "trend/RECOVERY", value(n)?.let { Palette.recovery(it.toInt()) } ?: Palette.recoveryHigh, value(n), usual, days, modifier = m, format = ::percent)
                CoachNumber.HRV -> PageTile("HRV", "trend/HRV", Palette.hrv, value(n), usual, days, "ms", modifier = m) { decimal(it, 0) }
                CoachNumber.RESTING_HR -> PageTile("Resting HR", "trend/RESTING_HR", Palette.heartRate, value(n), usual, days, "bpm", false, modifier = m) { decimal(it, 0) }
                CoachNumber.STRAIN -> PageTile("Strain", "trend/STRAIN", Palette.activity, value(n), usual, days, step = 0.05, modifier = m) { decimal(it) }
            }
        } } }
    }
}

/** An answer laid out the new way: a headline, the words, your numbers, then what to do, numbered. */
@Composable
internal fun NewAnswer(text: String, numbers: Boolean, fade: Int = 0) {
    val blocks = remember(text) { CoachAnswer.arrange(CoachBlock.parse(text)) }
    val cut = if (numbers) CoachAnswer.numbersAt(blocks) else blocks.size
    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp)) {
        CoachBlocks(blocks.take(cut), if (cut == blocks.size) fade else 0, numbered = true)
        if (numbers) AnswerNumbers(text)
        if (cut < blocks.size) CoachBlocks(blocks.drop(cut), fade, numbered = true, first = false)
    }
}

/** The number before a point. */
@Composable
internal fun PointNumber(mark: String) = Box(Modifier.size(26.dp).background(Palette.text.now.copy(alpha = 0.10f), CircleShape), Alignment.Center) { W(mark, 14.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }

@Composable
internal fun NextChips(items: List<String>, tap: (String) -> Unit) = Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) {
    val edge = Palette.text.now.copy(alpha = 0.3f)
    for (q in items) Box(Modifier.heightIn(min = 40.dp).tap { tap(q) }.border(1.dp, edge, CircleShape).padding(horizontal = 14.dp), Alignment.Center) { W(q, 14.0, FontWeight.SemiBold, lines = 1) }
}

@Composable
internal fun AskRow(title: String, note: String?, first: Boolean, tap: () -> Unit, picture: (@Composable () -> Unit)? = null) {
    if (!first) Box(Modifier.fillMaxWidth().height(1.dp).background(Palette.separator.now))
    Row(Modifier.fillMaxWidth().tap(onClick = tap).heightIn(min = 66.dp).padding(vertical = 10.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(13.dp), Alignment.CenterVertically) {
        picture?.invoke()
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { W(title, 16.0, FontWeight.SemiBold); if (note != null) W(note, 13.0, color = Palette.text2) }
        Glyph(Icon.FORWARD, 13.dp, Palette.text2, 1.8.dp)
    }
}

@Composable
private fun Pictured(icon: Icon, tone: Tone) = Box(Modifier.size(40.dp).background(tone.now.copy(alpha = 0.17f), RoundedCornerShape(13.dp)), Alignment.Center) { Glyph(icon, 21.dp, tone, 1.7.dp) }

/** What was sent, said shortly: the feeling, the goal or the report, without the wording meant for the AI. */
private fun shortly(text: String, words: Words): String {
    if (text == words.tr(Coach.WEEKLY)) return words.tr("Write my weekly report")
    for (t in listOf(MORNING, DAY, GOAL)) { val head = words.tr(t).substringBefore("%@"); val tail = words.tr(t).substringAfter("%@"); if (text.startsWith(head) && text.endsWith(tail)) return text.dropLast(tail.length) + "." }
    return text
}
internal const val MORNING = "I woke up feeling %@. Look at last night and today's numbers and tell me what that means for my day, in a few short lines."
internal const val DAY = "Today I'm feeling %@. Look at my numbers so far and tell me what would help most for the rest of the day, in a few short lines."
internal const val GOAL = "My main goal is: %@. Remember it, and ask me one short question about what's driving it."

@Composable
internal fun NewCoachPage(now: Moment, prefill: String, resume: String?) {
    val desk = LocalCoach.current; val ai = LocalAI.current; val go = LocalGo.current; val words = LocalWords.current; val t = LocalToday.current
    var id by rememberSaveable { mutableStateOf(resume ?: UUID.randomUUID().toString()) }
    val chat = remember(id) { desk.chat(id) }
    // An older chat's answers were about another day: only this visit's show today's numbers.
    val old = rememberSaveable(id) { ArrayList(chat.messages.map { it.id }) }
    var draft by rememberSaveable { mutableStateOf(prefill) }
    val focus = LocalFocusManager.current; val scroll = rememberScrollState(); val on = ai.connected; val fresh = chat.messages.isEmpty()
    fun send(text: String) { focus.clearFocus(); draft = ""; chat.send(text) }
    LaunchedEffect(chat.messages.size, chat.thinking) { if (chat.messages.isNotEmpty()) { withFrameNanos { }; scroll.animateScrollTo(Int.MAX_VALUE) } }
    val minutes = Cal().minuteOfDay(now); val morning = minutes < 12 * 60
    val logged = LocalFood.current.entries.all.any { it.date >= Cal().startOfDay(now, -6) }

    Column(Modifier.fillMaxSize().coachGround().imePadding()) {
        Row(Modifier.belowStatusBar().fillMaxWidth().height(52.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Box(Modifier.width(96.dp)) { BarButton(Icon.BACK, tr("Back")) { go("") } }
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }, Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) {
                Caps(tr("Coach"), 14.0, lines = 1); if (on) W(assistantName(), 12.0, color = Palette.text2, lines = 1)
            }
            Row(Modifier.width(96.dp), Arrangement.spacedBy(8.dp, Alignment.End)) {
                if (fresh) { if (desk.sessions.isNotEmpty()) BarButton(Icon.CLOCK, tr("Chat history")) { go("chats") } }
                else BarButton(Icon.COMPOSE, tr("New conversation")) { chat.stop(); id = UUID.randomUUID().toString() }
                BarButton(Icon.BULB, tr("Memory")) { go("memory") }
            }
        }
        Column(Modifier.weight(1f).verticalScroll(scroll).padding(bottom = 16.dp)) {
            if (!on) { MarkOnVein(false); Connect(); Column(Modifier.padding(16.dp).padding(top = 12.dp), Arrangement.spacedBy(12.dp)) { HowItAnswers(); WeeklyCard(now, false, false) {} }; return@Column }
            if (fresh && !chat.thinking) {
                MarkOnVein(false)
                val name = LocalProfile.current.name.trim().substringBefore(' '); val part = if (morning) "Good morning" else if (minutes < 17 * 60) "Good afternoon" else "Good evening"
                val sub = if (!morning) tr("How is your day going so far?") else t?.night?.let { tr("You slept %@. How did you feel when you woke up?", lasting(it.asleepMinutes)) } ?: tr("How did you feel when you woke up?")
                W(if (name.isEmpty()) tr(part) else tr("$part, %@", name), 27.0, FontWeight.SemiBold, modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp).semantics { heading() }, align = TextAlign.Center)
                W(sub, 16.0, color = Palette.text2, modifier = Modifier.fillMaxWidth().padding(top = 6.dp).padding(horizontal = 48.dp), align = TextAlign.Center, lineSpacing = 3.0)
                FlowRow(Modifier.fillMaxWidth().padding(top = 14.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(7.dp, Alignment.CenterHorizontally), Arrangement.spacedBy(8.dp)) {
                    for (w in if (morning) listOf("Rested", "Okay", "Groggy", "Sore", "Stressed") else listOf("Great", "Busy", "Tired", "Stressed", "Hungry"))
                        Box(Modifier.height(40.dp).tap { send(words.tr(if (morning) MORNING else DAY, words.tr(w).lowercase())) }.background(Palette.ink.now, CircleShape).padding(horizontal = 12.5.dp), Alignment.Center) { W(tr(w), 14.0, FontWeight.SemiBold, Palette.onInk, lines = 1) }
                }
                if (desk.memory.isEmpty()) Column(Modifier.padding(horizontal = 20.dp).padding(top = 24.dp), Arrangement.spacedBy(10.dp)) {
                    Caps(tr("What's your main goal?"), 12.5)
                    W(tr("Tell Coach once and it will keep it in mind in every answer."), 14.0, color = Palette.text2)
                    Chips(goals, outlined = true) { g -> send(words.tr(GOAL, words.tr(g))) }
                }
                Caps(tr("Ask about today"), 12.5, modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 24.dp, bottom = 10.dp).semantics { heading() })
                val hidden = LocalChoices.current.hideRecovery; val score = t?.recovery?.score.takeUnless { hidden }
                val topics = remember(t, hidden, logged) { CoachAnswer.topics(score, t?.stress?.latest?.value, t?.night?.asleepMinutes.takeUnless { hidden }, if (logged) 3 else 4) }
                Column(Modifier.padding(horizontal = 16.dp).fillMaxWidth().card(20.dp).padding(horizontal = 14.dp, vertical = 2.dp)) {
                    topics.forEachIndexed { i, q -> AskRow(tr(q.question), tr(q.note), i == 0, { send(words.tr(q.question)) }) {
                        when (q.picture) {
                            CoachTopic.Picture.RECOVERY -> Dial(score?.div(100.0), score?.let(Palette::recovery) ?: Palette.recoveryHigh, 40.dp, 3.6.dp) { DialNumber(score?.toString(), size = 14.0) }
                            CoachTopic.Picture.SLEEP -> Pictured(Icon.MOON_LINE, Palette.sleep); CoachTopic.Picture.STRESS -> Pictured(Icon.PULSE, Palette.heartRate)
                            CoachTopic.Picture.CAFFEINE -> Pictured(Icon.CUP, Palette.heartRate); CoachTopic.Picture.FOOD -> Pictured(Icon.FORK, Palette.mint); CoachTopic.Picture.WEEK -> Pictured(Icon.CALENDAR, Palette.hrv)
                        }
                    } }
                    if (logged) AskRow(tr("Write my weekly report"), tr("The last 7 days, in short"), false, { send(words.tr(Coach.WEEKLY)) }) { Pictured(Icon.CALENDAR, Palette.hrv) }
                }
            }
            Column(Modifier.padding(horizontal = 20.dp).padding(top = if (fresh) 0.dp else 10.dp), Arrangement.spacedBy(18.dp)) {
                val weekly = words.tr(Coach.WEEKLY)
                for (m in chat.messages) key(m.id) {
                    if (m.mine) { Bubble(m.copy(text = shortly(m.text, words))); if (m.text == weekly && logged) WeeklyCard(now, false, false) {} }
                    else Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { CoachLine(false); Bubble(m, numbers = m.id !in old) }
                }
            }
            if (chat.thinking) Column(Modifier.padding(top = 28.dp)) {
                MarkOnVein(true); ThinkingRow(centred = true); Spacer(Modifier.height(30.dp)); Reading()
            }
            chat.error?.let { W(it, 14.0, color = Palette.alert, modifier = Modifier.padding(horizontal = 20.dp).padding(top = 14.dp)) }
        }
        if (on) Column(Modifier.aboveNavigation().padding(bottom = 8.dp), Arrangement.spacedBy(10.dp)) {
            val last = chat.messages.lastOrNull()
            if (last != null && !last.mine && !chat.thinking) {
                val said = chat.messages.filter { it.mine }.map { it.text }
                val next = remember(last.id, words) { CoachAnswer.next(last.text) { words.tr(it) in said } }
                NextChips(next.map { tr(it) }, ::send)
            }
            InputBar(draft, chat.thinking, { draft = it }, chat::stop, round = true) { send(draft) }
        }
    }
}

@Composable
private fun Connect() = Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
    val go = LocalGo.current
    W(tr("Connect your AI to switch Coach on"), 24.0, FontWeight.SemiBold, modifier = Modifier.semantics { heading() }, align = TextAlign.Center)
    W(tr("Use your own Claude, ChatGPT or Gemini key. It stays on this iPhone."), 15.5, color = Palette.text2, align = TextAlign.Center, lineSpacing = 3.0)
    Spacer(Modifier.height(8.dp)); Wide("Connect AI") { go("ai") }
}
