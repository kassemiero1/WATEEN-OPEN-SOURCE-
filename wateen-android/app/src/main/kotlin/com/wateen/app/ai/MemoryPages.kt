package com.wateen.app.ai

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.intro.FeatureIntro
import com.wateen.app.intro.IntroSet
import com.wateen.app.pages.*
import com.wateen.app.settings.*
import com.wateen.shared.ai.ChatSession
import com.wateen.shared.ai.MemoryItem
import com.wateen.shared.ai.MemoryKind
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// My memory, one memory, the snapshot and the chat history (CoachMemory.swift, ChatHistory.swift).

private enum class MemoryTab(val title: String, val none: String) {
    TIMELINE("Timeline", "Nothing yet. Tell Coach your goals and it will remember them."),
    GOALS("Goals", "No goals yet. Tell Coach what you're working towards."),
    SUPPLEMENTS("Supplements", "No supplements yet. Tell Coach what you take and when."),
}

@Composable
fun MemoryPage() {
    FeatureIntro(IntroSet.CM)
    val go = LocalGo.current; val all = LocalCoach.current.memory
    var tab by rememberSaveable { mutableStateOf(MemoryTab.TIMELINE) }
    InnerPage("My memory", side = 20.dp) {
        W(tr("Shape your Wateen experience."), 26.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 16.dp))
        W(tr("Help Coach understand you better."), 17.0, color = Palette.text2, modifier = Modifier.padding(top = 6.dp))
        ShareCard(Modifier.padding(top = 24.dp))
        Column(Modifier.padding(top = 24.dp), Arrangement.spacedBy(12.dp)) {
            for ((title, icon, place) in listOf(Triple("Chat history", Icon.CLOCK_BACK, "chats"), Triple("My memory snapshot", Icon.BULB_PLAIN, "snapshot")))
                Row(Modifier.fillMaxWidth().tap { go(place) }.background(MemoryLook.card, RoundedCornerShape(18.dp)).heightIn(min = 64.dp).padding(horizontal = 20.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
                    Box(Modifier.width(30.dp), Alignment.Center) { Glyph(icon, 25.dp, Palette.text, 1.6.dp) }
                    W(tr(title), 18.0, FontWeight.Medium, modifier = Modifier.weight(1f)); Glyph(Icon.ARROW, 20.dp, MemoryLook.accent, 1.9.dp)
                }
        }
        Row(Modifier.padding(top = 30.dp), Arrangement.spacedBy(12.dp)) {
            for (t in MemoryTab.entries) { val on = t == tab
                Box(Modifier.heightIn(min = 44.dp).semantics { selected = on }.tap { tab = t }.background(if (on) Color.White else Palette.text.now.copy(alpha = 0.10f), RoundedCornerShape(12.dp)).padding(horizontal = 18.dp), Alignment.Center) { W(tr(t.title), 17.0, FontWeight.Medium, if (on) black else Palette.text, lines = 1) }
            }
        }
        val shown = all.filter { tab == MemoryTab.TIMELINE || it.kind == if (tab == MemoryTab.GOALS) MemoryKind.GOAL else MemoryKind.SUPPLEMENT }.sortedByDescending { it.start.t }
        if (shown.isEmpty()) W(tr(tab.none), 16.0, color = Palette.text2, modifier = Modifier.padding(top = 18.dp))
        Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(14.dp)) {
            for (m in shown) Column(Modifier.fillMaxWidth().tap { go("memoryItem/${m.id}") }.background(MemoryLook.card, RoundedCornerShape(20.dp)).padding(20.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(14.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { W(m.title, 19.0, FontWeight.SemiBold, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 15.dp, Palette.text2, 2.dp) }
                if (m.detail.isNotEmpty()) W(m.detail, 17.0, color = Palette.text2, lines = 2)
                MemoryChips(m); StartLine(m.start)
            }
        }
        W(tr("Coach saves your goals, supplements and lasting facts you share in chat, and uses them in every answer. It stays on this iPhone and is sent only to your own AI. Tap a memory to edit it."), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 20.dp))
    }
}

/** Tell Coach something by typing or talking. */
@Composable
private fun ShareCard(modifier: Modifier) {
    val desk = LocalCoach.current; val talk = rememberDictation()
    var draft by rememberSaveable { mutableStateOf("") }
    var kind by rememberSaveable { mutableStateOf(MemoryKind.ABOUT) }
    var typing by rememberSaveable { mutableStateOf(false) }
    val focus = remember { FocusRequester() }
    fun add(t: String) { desk.remember(t, kind = kind); draft = ""; typing = false }
    // What was said is saved once the talking ends.
    val put by rememberUpdatedState(::add)
    LaunchedEffect(talk) { var was = false; snapshotFlow { talk.listening }.collect { if (was && !it && talk.text.isNotBlank()) put(talk.text); was = it } }
    LaunchedEffect(typing) { if (typing) runCatching { focus.requestFocus() } }
    val shape = RoundedCornerShape(24.dp); val accent = MemoryLook.accent.now; val ink = Palette.text.now
    Column(modifier.fillMaxWidth().background(MemoryLook.card, shape).border(1.5.dp, accent.copy(alpha = 0.5f), shape).padding(20.dp), Arrangement.spacedBy(16.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) { Glyph(Icon.SPARKLES, 23.dp, MemoryLook.accent); W(tr("Share something new"), 18.0, FontWeight.Medium) }
        // What it is: Coach files it under that tab.
        if (typing || draft.isNotEmpty() || talk.listening) FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for (k in MemoryKind.entries) { val on = k == kind
                Box(Modifier.heightIn(min = 34.dp).semantics { selected = on }.tap { kind = k }.then(if (on) Modifier.background(MemoryLook.chip.now, CircleShape) else Modifier.border(1.dp, ink.copy(alpha = 0.25f), CircleShape)).padding(horizontal = 12.dp), Alignment.Center) { W(tr(k.title), 14.0, FontWeight.Medium, if (on) MemoryLook.accent else Palette.text2, lines = 1) }
            }
        }
        if (typing || draft.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Field(draft, "Add something Coach should know", Modifier.weight(1f).focusRequester(focus).background(ink.copy(alpha = 0.08f), RoundedCornerShape(12.dp)).padding(12.dp), 17.0, 4) { draft = it }
            val can = draft.isNotBlank()
            Box(Modifier.heightIn(min = 40.dp).alpha(if (can) 1f else 0.5f).tap(enabled = can) { add(draft) }.background(Color.White, CircleShape).padding(horizontal = 14.dp), Alignment.Center) { Caps(tr("Add"), 12.0, black) }
        }
        if (talk.listening) W(talk.text.ifEmpty { tr("Listening…") }, 15.0, color = Palette.text2)
        talk.failed?.let { W(tr(it), 13.0, color = Palette.text2) }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            @Composable fun pill(title: String, icon: Icon, lit: Boolean, tap: () -> Unit) { val s = RoundedCornerShape(16.dp)
                Row(Modifier.weight(1f).heightIn(min = 52.dp).tap(onClick = tap).background(if (lit) MemoryLook.chip.now.copy(alpha = 0.7f) else ink.copy(alpha = 0.10f), s).border(1.dp, if (lit) accent.copy(alpha = 0.6f) else ink.copy(alpha = 0.12f), s), Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Glyph(icon, 20.dp, if (lit) MemoryLook.accent else Palette.text, 1.6.dp); Caps(tr(title), 14.0, lines = 1) }
            }
            pill(if (typing) "Hide" else "Text", Icon.KEYBOARD, false) { typing = !typing }
            pill(if (talk.listening) "Stop" else "Talk", if (talk.listening) Icon.STOP else Icon.MIC, true) { if (talk.listening) talk.stop() else talk.start() }
        }
    }
}

/** Active or Past, and what kind it is. */
@Composable
private fun MemoryChips(m: MemoryItem) = Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    val s = RoundedCornerShape(8.dp); val ink = Palette.text.now
    Box(Modifier.heightIn(min = 32.dp).background(if (m.active) MemoryLook.chip.now else ink.copy(alpha = 0.08f), s).padding(horizontal = 14.dp), Alignment.Center) { W(tr(if (m.active) "Active" else "Past"), 15.0, FontWeight.Medium, if (m.active) MemoryLook.accent else Palette.text2) }
    Box(Modifier.heightIn(min = 32.dp).border(1.5.dp, ink.copy(alpha = 0.3f), s).padding(horizontal = 12.dp), Alignment.Center) { W(tr(m.kind.title), 15.0, FontWeight.Medium, Palette.text2) }
}

@Composable
private fun StartLine(at: Moment) = Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.size(9.dp).background(MemoryLook.accent.now, CircleShape))
    val brush = Brush.horizontalGradient(listOf(hex(0x9B7BFF), hex(0x6FB7F0)).let { if (isArabic) it.reversed() else it })
    Painted(tr("Start date: %@", dayMonthYear(at, isArabic)), 16.0, FontWeight.Medium, brush)
}

@Composable
fun MemoryItemPage(id: String) {
    val desk = LocalCoach.current; val go = LocalGo.current
    val saved = desk.memory.firstOrNull { it.id == id }
    var m by remember { mutableStateOf(saved) }
    var asking by remember { mutableStateOf(false) }
    val item = m ?: return InnerPage("Memory") {}
    fun put(n: MemoryItem) { m = n; if (n.title.isNotBlank()) desk.update(n) }
    SettingsPage("Memory") {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { MemoryChips(item); StartLine(item.start) }
        FieldRow("Title", item.title) { put(item.copy(title = it)) }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Caps(tr("Details"), 12.0, Palette.text2)
            Field(item.detail, "Details", Modifier.fillMaxWidth().background(settingsFill.now, RoundedCornerShape(12.dp)).heightIn(min = 72.dp).padding(16.dp), lines = 8) { put(item.copy(detail = it)) }
        }
        MenuRow("Kind", item.kind, MemoryKind.entries.map { it to it.title }) { put(item.copy(kind = it)) }
        ToggleRow("Active", item.active, "Turn off when it's no longer true, like a supplement you stopped. Coach keeps it as past.") { put(item.copy(active = it)) }
        OutlinedPill("Delete memory", Palette.alert) { asking = true }
    }
    if (asking) FullSheet { Question("Delete this memory?", "Coach won't know it any more.", "Delete", true, { asking = false }) { desk.forget(id); go("") } }
}

/** Exactly what Coach is told about you at the start of every chat. */
@Composable
fun SnapshotPage() = InnerPage("My memory snapshot", side = 20.dp) {
    val all = LocalCoach.current.memory
    Column(Modifier.padding(top = 12.dp), Arrangement.spacedBy(22.dp)) {
        W(tr("This is what Coach knows about you. It's added to every chat, so answers fit you."), 15.0, color = Palette.body)
        if (all.isEmpty()) W(tr(MemoryTab.TIMELINE.none), 16.0, color = Palette.text2)
        for (kind in MemoryKind.entries) { val list = all.filter { it.kind == kind }; if (list.isEmpty()) continue
            Column(Modifier.fillMaxWidth().background(MemoryLook.card, RoundedCornerShape(20.dp)).padding(20.dp), Arrangement.spacedBy(12.dp)) {
                Caps(tr(kind.title), 13.0, Palette.text2, Modifier.semantics { heading() })
                for (m in list) Row(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp)) {
                    Box(Modifier.padding(top = 8.dp).size(7.dp).background(if (m.active) MemoryLook.accent.now else Palette.text3.now, CircleShape))
                    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) { W(m.title, 17.0, FontWeight.Medium); if (m.detail.isNotEmpty()) W(m.detail, 15.0, color = Palette.text2); if (!m.active) W(tr("No longer true"), 13.0, color = Palette.text3) }
                }
            }
        }
    }
}

/** Past chats, newest first. */
@Composable
fun ChatsPage(now: Moment) {
    val desk = LocalCoach.current; val go = LocalGo.current; val arabic = isArabic; val cal = remember { Cal() }
    var clearing by remember { mutableStateOf(false) }
    InnerPage("Chat history", side = 20.dp) {
        Column(Modifier.padding(top = 12.dp), Arrangement.spacedBy(12.dp)) {
            if (desk.sessions.isEmpty()) W(tr("Your chats with Coach will show here."), 16.0, color = Palette.text2, modifier = Modifier.padding(top = 8.dp))
            val today = tr("Today"); val yesterday = tr("Yesterday")
            for ((title, list) in desk.sessions.groupBy { s -> if (cal.sameDay(s.updated, now)) today else if (cal.sameDay(s.updated, cal.addingDays(now, -1))) yesterday else weekday(s.updated, arabic, false) + (if (arabic) "، " else ", ") + dayMonthLong(s.updated, arabic) }) {
                Caps(title, 12.0, Palette.text2, Modifier.padding(top = 14.dp).semantics { heading() })
                for (s in list) key(s.id) { ChatRow(s, { go("chat/${s.id}") }) { desk.delete(s.id) } }
            }
            if (desk.sessions.isNotEmpty()) {
                W(tr("Chats stay on this iPhone and are included in backups. Long-press a chat to delete it."), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 16.dp))
                Box(Modifier.padding(top = 6.dp)) { OutlinedPill("Delete all chats", Palette.alert) { clearing = true } }
            }
        }
    }
    if (clearing) FullSheet { Question("Delete all chats?", "What Coach remembers about you stays.", "Delete all chats", true, { clearing = false }) { desk.deleteChats() } }
}

@Composable
private fun ChatRow(s: ChatSession, open: () -> Unit, delete: () -> Unit) {
    var menu by remember { mutableStateOf(false) }; val words = LocalWords.current
    Row(Modifier.fillMaxWidth().tap(hold = { menu = true }, onClick = open).background(MemoryLook.card, RoundedCornerShape(18.dp)).padding(horizontal = 20.dp, vertical = 16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(5.dp)) {
            W(s.title.ifEmpty { tr("Photo") }, 17.0, FontWeight.Medium, lines = 2)
            W(tr(if (s.messages.size == 1) "%lld message" else "%lld messages", s.messages.size) + " · " + timeText(s.updated, isArabic), 14.0, color = Palette.text2)
        }
        Glyph(Icon.FORWARD, 14.dp, Palette.text2, 2.dp)
        if (menu) DropMenu({ menu = false }, listOf(Line(words.tr("Delete"), Icon.TRASH, danger = true, tap = delete)))
    }
}
