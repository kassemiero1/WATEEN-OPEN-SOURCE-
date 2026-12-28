package com.wateen.app.ai

import androidx.compose.animation.*
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.AiRing
import com.wateen.app.home.CoachKey
import com.wateen.app.home.aiBrush
import com.wateen.app.home.aiColors
import com.wateen.app.home.glass
import com.wateen.app.home.seenThrough
import com.wateen.app.pages.*
import com.wateen.app.settings.Field
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.LocalProfile
import com.wateen.shared.ai.*
import com.wateen.shared.health.PastDay
import com.wateen.shared.health.StrainPlanner
import com.wateen.shared.health.Today
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// Coach on every page: the bar at the bottom, the first-visit card and the panel (PageCoach.swift).

/** What the panel opens with. [day]: an earlier day the page shows. */
class CoachAsk(val page: CoachPage, val day: Moment? = null, val opening: CoachOpening = CoachOpening.PAGE)
val LocalAskCoach = staticCompositionLocalOf<(CoachAsk) -> Unit> { {} }

/** Room a page keeps free at its end for the bar over it. */
val LocalBarRoom = compositionLocalOf { 0.dp }

/** One line built on the phone, no AI needed. */
fun teaser(page: CoachPage, t: Today?, name: String, w: Words): String {
    val first = name.trim().substringBefore(' '); val r = t?.recovery?.score
    val line = when (page) {
        CoachPage.RECOVERY -> r?.let { w.tr("Recovery is %@ today. Ask what moved it.", "$it%") }
        CoachPage.STRAIN -> t?.strain?.strain?.let { s -> if (r != null) StrainPlanner.target(r).let { w.tr("Strain is %@ so far, aiming for about %@. Ask how to get there.", decimal(s), decimal((it.start + it.endInclusive) / 2)) } else w.tr("Strain is %@ so far. Ask what it means for today.", decimal(s)) }
        CoachPage.SLEEP -> t?.night?.let { w.tr("You slept %@. Ask how to sleep better tonight.", duration(it.asleepMinutes, w.arabic)) }
        CoachPage.STRESS -> t?.stress?.latest?.value?.let { w.tr("Stress is %@ of 3 right now. Ask how to bring it down.", decimal(it)) }
        CoachPage.TODAY -> r?.let { w.tr("Recovery %@ today. Ask how to plan your day.", "$it%") }
        else -> null
    } ?: if (page == CoachPage.TODAY) w.tr("Ask Coach how to plan your day") else w.tr("Ask Coach about your %@", w.tr(page.title).lowercase())
    return if (first.isEmpty()) line else if (w.arabic) "$first، $line" else "$first, ${line.replaceFirstChar { it.lowercase() }}"
}

/** A page with its Coach bar (null [page]: only the key, about today). */
@Composable
fun WithCoach(page: CoachPage?, day: Moment? = null, text: String? = null, content: @Composable () -> Unit) {
    val layer = rememberGraphicsLayer(); val open = LocalAskCoach.current
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().seenThrough(layer)) { CompositionLocalProvider(LocalBarRoom provides 60.dp, content = content) }
        Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().aboveNavigation().padding(start = 16.dp, end = 16.dp, bottom = 8.dp)) {
            if (page == null) Box(Modifier.align(Alignment.CenterEnd)) { CoachKey(layer) { open(CoachAsk(CoachPage.TODAY)) } }
            else CoachBar(page, day, text, layer) { open(CoachAsk(page, day)) }
        }
    }
}

private enum class Stage { KEY, WORKING, LINE }

/**
 * On Sleep, Recovery, Strain and Stress it reads the page by itself: the key grows to a short bar with a light round it while the AI
 * works, then to the full width with the answer's first words. Without an AI, or on an earlier day, it shows a line made here.
 */
@Composable
private fun CoachBar(page: CoachPage, day: Moment?, text: String?, layer: GraphicsLayer, open: () -> Unit) {
    if (!page.longBar) return Box(Modifier.fillMaxWidth(), Alignment.CenterEnd) { CoachKey(layer, open) }
    val desk = LocalCoach.current; val t = LocalToday.current; val name = LocalProfile.current.name; val words = LocalWords.current
    val key = remember(page, t?.day?.label) { desk.openingKey(CoachOpening.PAGE, page, null, t?.day?.label ?: Moment.now()) }
    val reads = LocalAI.current.connected && day == null && text == null
    var appeared by remember { mutableStateOf(false) }
    LaunchedEffect(key, reads) { if (reads && desk.answer(key) == null) { delay(350); appeared = true; desk.begin(key, CoachOpening.PAGE, page, null, name) } }
    val plain = text ?: day?.let { tr("Ask Coach about %@", weekday(it, words.arabic, true) + (if (words.arabic) "، " else ", ") + dayMonth(it, words.arabic)) } ?: teaser(page, t, name, words)
    val written = if (reads) desk.answer(key)?.let(Coach::preview)?.ifEmpty { null } else null
    val stage = if (!reads || desk.answer(key) != null || desk.job(key)?.done == true) Stage.LINE else if (appeared) Stage.WORKING else Stage.KEY
    val line = if (stage == Stage.WORKING) tr("Looking at your numbers…") else written ?: plain; val ask = tr("Ask Coach")
    BoxWithConstraints(Modifier.fillMaxWidth(), Alignment.CenterEnd) {
        val still = LocalStill.current
        val wide by animateDpAsState(when (stage) { Stage.KEY -> 64.dp; Stage.WORKING -> 250.dp; Stage.LINE -> maxWidth }, if (still) androidx.compose.animation.core.snap() else spring(0.86f, 130f), label = "bar")
        AnimatedContent(stage == Stage.KEY, transitionSpec = { (fadeIn() + scaleIn(initialScale = 0.6f)) togetherWith (fadeOut() + scaleOut(targetScale = 0.6f)) }, contentAlignment = Alignment.CenterEnd, label = "key") { alone ->
            if (alone) CoachKey(layer, open) else Box(Modifier.width(wide.coerceIn(56.dp, maxWidth)).tap(onClick = open).semantics(mergeDescendants = true) { contentDescription = "$ask. $line" }) {
                Row(Modifier.fillMaxWidth().glass(layer, CircleShape).border(0.5.dp, Palette.separator.now, CircleShape).heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 10.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                    WateenMark(24.dp, gradient = if (stage == Stage.WORKING) aiBrush else null)
                    Box(Modifier.weight(1f)) { if (stage == Stage.WORKING) Shimmer(line) else W(line, 16.0, FontWeight.Medium, lines = 2) }
                    if (stage == Stage.LINE) Glyph(Icon.CHEVRON_UP, 18.dp, Palette.text2, 2.2.dp)
                }
                if (stage == Stage.WORKING) AiRing(null, Modifier.matchParentSize(), spinning = true)
            }
        }
    }
}

/** The panel's talk after its opening. */
private class PanelTalk(private val desk: CoachDesk, private val scope: CoroutineScope, private val past: PastDay?) {
    var messages by mutableStateOf(emptyList<Said>())
    var replies by mutableStateOf(emptyList<String>())
    var commits by mutableStateOf(emptyList<String>())
    var error by mutableStateOf<String?>(null)
    var thinking by mutableStateOf(false)
    /** The answer arriving now. */
    var live by mutableStateOf<String?>(null)
    private var request: Job? = null
    fun stop() { request?.cancel() }
    /** [before]: the opening and what asked for it. */
    fun send(typed: String, before: List<Said>, words: Words) {
        val text = typed.trim(); if (text.isEmpty() || thinking) return
        messages = messages + Said(true, text); error = null; replies = emptyList(); commits = emptyList(); live = null; thinking = true
        val history = before + messages; val mine = Said(false, ""); var raw = ""
        fun show(t: String) { messages = if (messages.any { it.id == mine.id }) messages.map { if (it.id == mine.id) it.copy(text = t) else it }.filter { it.id != mine.id || t.isNotEmpty() } else if (t.isEmpty()) messages else messages + mine.copy(text = t) }
        request = scope.launch {
            try {
                val whole = desk.read(desk.system(past), history) { raw = latinDigits(it); val seen = Coach.visible(raw); if (seen.isNotEmpty()) { live = mine.id; show(seen) } }
                val parts = Coach.split(desk.extract(whole)); show(parts.body); replies = parts.replies.take(3); commits = parts.commits.take(3)
            } catch (e: Exception) {
                error = if (e is CancellationException) words.tr("Stopped.") else desk.why(e)
                if (raw.isNotEmpty()) show(Coach.split(Coach.extract(raw).first).body)
                if (e is CancellationException) throw e
            } finally { thinking = false; request = null }
        }
    }
}

/** The panel over a page. It pulls up to the whole height; Memory, the full Coach and the AI page open inside it. */
@Composable
fun CoachPanel(ask: CoachAsk, past: PastDay?, now: Moment, close: () -> Unit) {
    var tall by remember { mutableStateOf(ask.opening != CoachOpening.PAGE) }
    val share by animateDpAsState(if (tall) 94.dp else 62.dp, spring(0.9f, 300f), label = "tall")
    val stack = remember { Stack() }
    FixedSheet(close, share.value / 100, page = false, grow = { tall = true }) {
        LaunchedEffect(stack.pages) { if (stack.pages.isNotEmpty()) tall = true }
        CompositionLocalProvider(LocalTopRoom provides 12.dp, LocalBarRoom provides 0.dp) {
            Box(Modifier.fillMaxSize()) { Paged(stack, { PanelTalkPage(ask, past, now) }) { CoachPageOf(it, now) } }
        }
    }
}

/** Coach's own pages, wherever they are opened. */
@Composable
fun CoachPageOf(route: String, now: Moment) {
    val about = route.substringAfter('/', "")
    when (route.substringBefore('/')) {
        "coach" -> CoachPage(now, prefill = android.net.Uri.decode(about)); "chat" -> CoachPage(now, resume = about)
        "memory" -> MemoryPage(); "memoryItem" -> MemoryItemPage(about); "snapshot" -> SnapshotPage(); "chats" -> ChatsPage(now)
        "ai" -> AISettingsPage()
    }
}
val coachPages = setOf("coach", "chat", "memory", "memoryItem", "snapshot", "chats", "ai")

private val questionFill = Tone(0xE9EBED, 0x2A2E31)

@Composable
internal fun PanelTalkPage(ask: CoachAsk, past: PastDay?, now: Moment) {
    val desk = LocalCoach.current; val ai = LocalAI.current; val go = LocalGo.current; val words = LocalWords.current; val choices = LocalChoices.current
    val t = LocalToday.current; val name = LocalProfile.current.name; val first = name.trim().substringBefore(' ')
    val feel = LocalHapticFeedback.current; val focus = LocalFocusManager.current; val scroll = rememberScrollState(); val scope = rememberCoroutineScope()
    val on = ai.connected; val today = t?.day?.label ?: Cal().startOfDay(now); val outlook = ask.opening != CoachOpening.PAGE
    val key = remember { desk.openingKey(ask.opening, ask.page, past, today) }
    val talk = remember { PanelTalk(desk, scope, past) }
    var draft by remember { mutableStateOf("") }
    // The opening counts as arriving only if this panel saw it being written.
    var watched by remember { mutableStateOf(desk.answer(key) == null) }
    var round by remember { mutableIntStateOf(0) }
    LaunchedEffect(on, round) { if (on) desk.begin(key, ask.opening, ask.page, past, name) }
    LaunchedEffect(Unit) { if (ask.opening == CoachOpening.OUTLOOK) choices.number("outlook.seenDay", today.t) }
    val job = desk.job(key); val answer = desk.answer(key)
    val parts = answer?.let(Coach::split); val writing = on && job != null && !job.done
    val opening = if (!on) "" else parts?.body ?: job?.let { if (it.error != null) Coach.split(Coach.extract(it.raw).first).body else Coach.visible(it.raw) }.orEmpty()
    val thinking = writing || talk.thinking
    fun again() { talk.stop(); talk.messages = emptyList(); talk.replies = emptyList(); talk.commits = emptyList(); talk.error = null; talk.live = null; desk.reset(key); watched = true; round++ }
    fun send(text: String) {
        if (thinking) return
        focus.clearFocus(); draft = ""
        // The model's own opening comes with the question that asked for it: some providers want the person to speak first.
        talk.send(text, if (opening.isEmpty()) emptyList() else listOf(Said(true, Coach.ask(ask.opening, ask.page, past?.let { dayFacts(it, words.arabic) }, first, words.arabic)), Said(false, opening)), words)
    }
    LaunchedEffect(talk.messages.size) { if (talk.messages.isNotEmpty()) { withFrameNanos { }; scroll.animateScrollTo(Int.MAX_VALUE) } }

    val new = choices.newDesign
    Column(Modifier.fillMaxSize().then(if (new) Modifier.coachGround() else Modifier.panelGround()).imePadding()) {
        Row(Modifier.padding(top = 14.dp).fillMaxWidth().height(44.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            val coach = tr("Coach"); Box(Modifier.semantics { contentDescription = coach }.then(if (new) Modifier.weight(1f) else Modifier)) { if (new) CoachLine(thinking) else WateenMark(26.dp, gradient = aiBrush) }
            if (!new) Spacer(Modifier.weight(1f)); MemoryKey(15.0, FontWeight.SemiBold) { go("memory") }
        }
        Column(Modifier.weight(1f).verticalScroll(scroll).padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 16.dp), Arrangement.spacedBy(22.dp)) {
            if (!on) {
                W(if (outlook) tr("Connect your AI and it will write your outlook each morning from your recovery, sleep and plans.") else teaser(ask.page, t, name, words), 15.0)
                if (!outlook) W(tr("Connect your AI and Coach will talk you through this page using your own numbers."), 13.0, color = Palette.text2)
                Wide("Connect AI") { go("ai") }
                return@Column
            }
            if (opening.isEmpty() && talk.messages.isEmpty() && !outlook && !thinking) Greeting(ask.page, first, now, t, name, ::send)
            if (opening.isNotEmpty()) key(job?.id, round) { Bubble(Said(false, opening, "opening"), live = watched, whole = !writing, numbers = new && past == null && !outlook) }
            for (m in talk.messages) key(m.id) { Bubble(m, live = m.id == talk.live, whole = m.id != talk.live || !talk.thinking, numbers = new && past == null) }
            if (if (talk.thinking) talk.live == null else writing && opening.isEmpty()) ThinkingStatus(if (outlook) outlookLines else standardLines)
            (talk.error ?: job?.error)?.let { e -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                W(e, 13.0, color = Palette.alert); if (outlook && opening.isEmpty() && talk.messages.isEmpty()) PrimaryButton("Try again") { again() }
            } }
            if (!thinking) {
                val fresh = talk.messages.isEmpty()
                val commits = if (fresh) parts?.commits.orEmpty().take(3) else talk.commits
                if (ask.opening == CoachOpening.OUTLOOK && commits.isNotEmpty()) {
                    Caps(tr("Commit to today"), 12.0, modifier = Modifier.padding(top = 4.dp))
                    val place = "outlook.commits.${today.t.toLong()}"
                    var done by remember { mutableStateOf(choices.text(place)?.split('\n').orEmpty().toSet()) }
                    for (c in commits) { val yes = c in done
                        Row(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                            W(c, 15.0, modifier = Modifier.weight(1f))
                            Box(Modifier.height(32.dp).tap { done = if (yes) done - c else done + c; choices.text(place, done.joinToString("\n")); feel.performHapticFeedback(HapticFeedbackType.Confirm) }
                                .background(if (yes) Palette.recoveryHigh.now else Palette.text.now.copy(alpha = 0.1f), CircleShape).padding(horizontal = 12.dp), Alignment.Center) { Caps(tr(if (yes) "Committed" else "Commit"), 10.5, if (yes) Palette.onInk else Palette.text, lines = 1) }
                        }
                    }
                }
                val replies = if (fresh) parts?.replies.orEmpty().take(3) else talk.replies
                if (replies.isNotEmpty()) FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (r in replies) Box(Modifier.tap { send(r) }.then(if (new) Modifier.border(1.dp, Palette.text.now.copy(alpha = 0.3f), CircleShape) else Modifier.background(aiColors[1].copy(alpha = 0.16f), CircleShape)).padding(horizontal = if (new) 14.dp else 12.dp, vertical = if (new) 10.dp else 8.dp)) { W(r, 13.0, FontWeight.SemiBold) }
                }
                if (outlook && (opening.isNotEmpty() || !fresh)) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { ClaimChip(Claim.ESTIMATE); W(tr("Written by your AI from your own numbers. It isn't medical advice."), 12.0, color = Palette.text3) }
            }
        }
        if (on) PanelInput(draft, thinking, { draft = it }, { if (talk.thinking) talk.stop() else desk.cancel(key) }, ::again) { send(draft) }
    }
}

@Composable
internal fun Wide(title: String, tap: () -> Unit) = Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).tap(onClick = tap).background(Palette.ink.now, CircleShape), Alignment.Center) { Caps(tr(title), 14.0, Palette.onInk) }

@Composable
private fun Greeting(page: CoachPage, first: String, now: Moment, t: Today?, name: String, ask: (String) -> Unit) {
    val words = LocalWords.current; val h = Cal().minuteOfDay(now) / 60
    val part = if (h < 12) "Good morning" else if (h < 17) "Good afternoon" else "Good evening"
    Column(Modifier.padding(top = 4.dp), Arrangement.spacedBy(14.dp)) {
        W(if (first.isEmpty()) tr(part) else tr("$part, %@", first), 26.0, FontWeight.SemiBold)
        W(teaser(page, t, name, words), 15.0, color = Palette.text2)
        if (LocalChoices.current.newDesign) Column(Modifier.fillMaxWidth().card(20.dp).padding(horizontal = 14.dp, vertical = 2.dp)) { page.suggestions.forEachIndexed { i, q -> AskRow(tr(q), null, i == 0, { ask(words.tr(q)) }) } }
        else Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { for (q in page.suggestions) Box(Modifier.tap { ask(words.tr(q)) }.background(questionFill.now, CircleShape).padding(horizontal = 14.dp, vertical = 10.dp)) { W(tr(q), 14.0, FontWeight.Medium) } }
    }
}

@Composable
private fun PanelInput(draft: String, thinking: Boolean, change: (String) -> Unit, stop: () -> Unit, again: () -> Unit, send: () -> Unit) {
    val go = LocalGo.current; val words = LocalWords.current; val talk = rememberDictation(); Heard(talk, change)
    var menu by remember { mutableStateOf(false) }
    Column(Modifier.aboveNavigation().padding(horizontal = 16.dp).padding(bottom = 8.dp)) {
        talk.failed?.let { W(tr(it), 13.0, color = Palette.text2, modifier = Modifier.padding(bottom = 8.dp)) }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box { Box(Modifier.size(44.dp).tap(tr("More")) { menu = true }.background(Palette.raised.now, RoundedCornerShape(12.dp)), Alignment.Center) { Glyph(Icon.PLUS, 19.dp, Palette.text, 2.6.dp) }
                if (menu) DropMenu({ menu = false }, listOf(Line(words.tr("Open full Coach"), Icon.BUBBLES) { go("coach") }, Line(words.tr("What Coach remembers"), Icon.BRAIN) { go("memory") }, Line(words.tr("New conversation"), Icon.COMPOSE, tap = again))) }
            val edge = Brush.horizontalGradient(listOf(aiColors[2].copy(alpha = 0.7f), Palette.brand.now.copy(alpha = 0.35f)).let { if (isArabic) it.reversed() else it })
            Box(Modifier.weight(1f).heightIn(min = 44.dp).background(barGlass.now, CircleShape).border(1.dp, edge, CircleShape).padding(horizontal = 16.dp, vertical = 10.dp), Alignment.CenterStart) { Field(draft, "Ask Coach anything", Modifier.fillMaxWidth(), 17.0, 4, change = change) }
            @Composable fun round(icon: Icon, name: String, fill: Tone, tone: Tone, size: Dp = 19.dp, tap: () -> Unit) = Box(Modifier.size(44.dp).tap(tr(name), onClick = tap).background(fill.now, CircleShape), Alignment.Center) { Glyph(icon, size, tone, 2.4.dp) }
            if (thinking) round(Icon.STOP, "Stop", Palette.ink, Palette.onInk, 16.dp, stop)
            else if (draft.isNotEmpty()) round(Icon.ARROW_UP, "Send", Palette.ink, Palette.onInk, tap = send)
            else if (talk.listening) round(Icon.WAVEFORM, "Stop listening", Palette.ai, Palette.onInk, 21.dp) { talk.stop() }
            else round(Icon.MIC, "Talk", Palette.raised, Palette.text, 21.dp) { talk.start() }
        }
    }
}
private val barGlass = Tone(0xFFFFFF, 0xFFFFFF, 0.72f, 0.08f)
