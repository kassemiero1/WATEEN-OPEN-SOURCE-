package com.wateen.app.labs

import android.net.Uri
import androidx.compose.animation.*
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.*
import com.wateen.app.settings.Field
import com.wateen.shared.labs.*
import com.wateen.shared.time.Moment

// The new design's lab pages (NewLabs.swift). A value is only ever judged by the lab's own range: Wateen has no "optimal" of its own.

/** A square-cornered button in the page's strongest colour: white in dark mode, dark in light mode. */
@Composable
fun SolidBar(title: String, tap: () -> Unit) = Box(Modifier.fillMaxWidth().tap(onClick = tap).background(Palette.ink.now, RoundedCornerShape(8.dp)).heightIn(min = 50.dp), Alignment.Center) { Caps(tr(title), 13.0, Palette.onInk) }

/** A marker's place against the lab's own range. */
enum class MarkerState(val title: String, val color: Tone) {
    INSIDE("In range", Tone(0x0E8A4F, 0x19EC8A)), UNKNOWN("No lab range", Tone(0x3F7583, 0x7FB6C2)), OUTSIDE("Out of range", Tone(0xB56A10, 0xF09A2A));
    companion object { fun of(m: LabMarker) = when (m.flag) { LabMarker.Flag.LOW, LabMarker.Flag.HIGH -> OUTSIDE; LabMarker.Flag.NORMAL -> INSIDE; LabMarker.Flag.UNKNOWN -> UNKNOWN } }
}

@Composable
private fun MarkerChip(state: MarkerState, word: String = state.title) = Row(Modifier.background(state.color.now.copy(alpha = 0.17f), RoundedCornerShape(4.dp)).heightIn(min = 22.dp).padding(horizontal = 7.dp), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) {
    when (state) { MarkerState.INSIDE -> Glyph(Icon.CHECK, 9.dp, state.color, 1.7.dp); MarkerState.UNKNOWN -> Box(Modifier.size(6.dp).background(state.color.now, CircleShape)); MarkerState.OUTSIDE -> W("!", 12.0, FontWeight.Bold, state.color, face = Face.NUMBER, lines = 1) }
    W(tr(word), 12.5, FontWeight.SemiBold, state.color, lines = 1)
}

/** One marker's latest value, and the biomarker it is. */
class Tested(val marker: LabMarker, val date: Moment) { val known = Biomarker.matching(marker.name, marker.unit); val state = MarkerState.of(marker) }
fun tested(all: List<LabReport>) = all.sortedByDescending { it.date }.flatMap { r -> r.markers.map { Tested(it, r.date) } }.distinctBy { it.marker.name.lowercase() }.sortedBy { it.marker.name.lowercase() }
private fun shares(list: List<Tested>) = MarkerState.entries.map { s -> list.count { it.state == s } to s.color }

@Composable
internal fun NewLabResults(reports: @Composable () -> Unit, add: () -> Unit) {
    val go = LocalGo.current; val all = LocalLabs.current.all; val mine = remember(all) { tested(all) }
    InnerPage("Lab results", behind = { CornerGround(Grounds.labs) }) { Column(verticalArrangement = Arrangement.spacedBy(22.dp)) {
        Box(Modifier.padding(top = 14.dp, bottom = 8.dp).fillMaxWidth(), Alignment.Center) {
            TickDial(Modifier.size(262.dp), shares(mine))
            Column(Modifier.widthIn(max = 200.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
                WateenName(24.0)
                Caps(tr("Lab results"), 14.0)
                Row(Modifier.padding(top = 14.dp).tap { go("biomarkers") }.background(Palette.text.now.copy(alpha = 0.12f), RoundedCornerShape(9.dp)).heightIn(min = 44.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Caps(tr("Biomarkers"), 12.5); Glyph(Icon.FORWARD, 13.dp, Palette.text2, 2.dp) }
            }
        }
        Column(Modifier.fillMaxWidth().card(14.dp).border(1.dp, Palette.text.now.copy(alpha = 0.09f), RoundedCornerShape(14.dp)).padding(18.dp), Arrangement.spacedBy(18.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp)) {
                    W(tr("Add lab results"), 18.0, FontWeight.SemiBold)
                    W(tr("Upload lab test results from doctor visits to follow slow, meaningful change in your biomarkers over time."), 15.0, color = Palette.body)
                }
                ReportBoard(Modifier.size(84.dp, 100.dp))
            }
            SolidBar("Upload results", add)
        }
        reports()
        Column(Modifier.fillMaxWidth().card(14.dp).padding(18.dp), Arrangement.spacedBy(10.dp)) {
            W(tr("Your privacy comes first"), 18.0, FontWeight.SemiBold)
            W(tr("Reports stay on your phone. Only the photo or PDF you add goes to your own AI to be read."), 15.0, color = Palette.body)
            W(tr("Important note"), 15.5, FontWeight.SemiBold, modifier = Modifier.padding(top = 10.dp))
            W(tr("Wateen isn't a laboratory or a healthcare provider. The values and ranges are your lab's, read by AI, and AI can make mistakes. Check them against the report, and talk to your doctor about anything flagged."), 15.0, color = Palette.body)
        }
    } }
}

private enum class Show(val title: String, val state: MarkerState?) { ALL("All", null), OUTSIDE("Out of range", MarkerState.OUTSIDE), INSIDE("In range", MarkerState.INSIDE), UNKNOWN("No lab range", MarkerState.UNKNOWN), UNTESTED("Not tested yet", null) }

/** Every biomarker: yours by how they sit in the lab's range, then the ones you haven't tested. */
@Composable
fun LabsSummary(start: String = "", opened: Boolean = false) {
    val go = LocalGo.current; val words = LocalWords.current; val reports = LocalLabs.current.all; val mine = remember(reports) { tested(reports) }
    var query by rememberSaveable { mutableStateOf(start) }; var open by rememberSaveable { mutableStateOf(opened) }
    var show by rememberSaveable { mutableStateOf(Show.ALL) }; var group by rememberSaveable { mutableStateOf<BiomarkerGroup?>(null) }; var newest by rememberSaveable { mutableStateOf(false) }
    // In the order of the names as read, whichever the language.
    val ordered = remember(words) { val by = java.text.Collator.getInstance(java.util.Locale(if (words.arabic) "ar" else "en")); Biomarker.all.map { it to words.tr(it.name) }.sortedWith { a, b -> by.compare(a.second, b.second) }.map { it.first } }
    val (shown, rest) = remember(mine, query, show, group, newest, words) {
        val q = query.trim()
        fun finds(name: String, b: Biomarker?) = q.isEmpty() || name.contains(q, true) || b != null && (words.tr(b.name).contains(q, true) || b.matches(q))
        val found = mine.filter { (group == null || it.known?.group == group) && finds(it.marker.name, it.known) }.let { l -> if (newest) l.sortedByDescending { it.date } else l }
        val had = mine.mapNotNull { it.known }.toSet()
        listOf(MarkerState.OUTSIDE, MarkerState.INSIDE, MarkerState.UNKNOWN).filter { show == Show.ALL || show.state == it }.map { s -> s to found.filter { it.state == s } }.filter { it.second.isNotEmpty() } to
            if (show == Show.ALL || show == Show.UNTESTED) ordered.filter { it !in had && (group == null || it.group == group) && finds(it.name, it) } else emptyList()
    }
    InnerPage("Labs summary", behind = { CornerGround(Grounds.labs) }, items = {
        item { Column(Modifier.padding(top = 10.dp, bottom = 14.dp), Arrangement.spacedBy(10.dp)) {
            Row(Modifier.padding(vertical = 6.dp), Arrangement.spacedBy(26.dp), Alignment.CenterVertically) {
                Box(Modifier.size(138.dp).semantics(mergeDescendants = true) {}, Alignment.Center) {
                    TickDial(Modifier.fillMaxSize(), shares(mine), 60)
                    Column(Modifier.padding(horizontal = 22.dp), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) { W(if (mine.isEmpty()) "--" else "${mine.size}", 32.0, FontWeight.Bold, face = Face.NUMBER, lines = 1); Caps(tr("Biomarkers"), 10.5, Palette.text2, lines = 1, shrinkTo = 0.7) }
                }
                Column(Modifier.weight(1f), Arrangement.spacedBy(16.dp)) { for (s in MarkerState.entries) Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.SpaceBetween, Alignment.CenterVertically) {
                    MarkerChip(s); W(if (mine.isEmpty()) "--" else "${mine.count { it.state == s }}", 17.0, FontWeight.SemiBold, face = Face.NUMBER, lines = 1)
                } }
            }
            Row(Modifier.padding(top = 10.dp).fillMaxWidth().background(well.now, RoundedCornerShape(12.dp)).border(1.dp, Palette.text.now.copy(alpha = 0.1f), RoundedCornerShape(12.dp)).heightIn(min = 50.dp).padding(start = 16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Glyph(Icon.SEARCH, 19.dp, Palette.text2, 1.8.dp)
                Field(query, "Search for vitamin D, cortisol…", Modifier.weight(1f), 16.0) { query = it }
                Box(Modifier.size(44.dp)) { if (query.isNotEmpty()) Box(Modifier.fillMaxSize().tap(tr("Clear")) { query = "" }, Alignment.Center) { Glyph(Icon.CLOSE, 13.dp, Palette.text2, 1.8.dp) } }
            }
            Column(Modifier.fillMaxWidth().card(12.dp)) {
                val state = tr(if (open) "Expanded" else "Collapsed")
                Row(Modifier.fillMaxWidth().tap { open = !open }.semantics { stateDescription = state }.heightIn(min = 50.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                    Caps(tr("Filter and sort"), 12.5)
                    if (show != Show.ALL || group != null || newest) Box(Modifier.size(7.dp).background(MarkerState.INSIDE.color.now, CircleShape))
                    Spacer(Modifier.weight(1f)); Glyph(Icon.CHEVRON_DOWN, 15.dp, Palette.text, 1.9.dp, Modifier.rotate(if (open) 180f else 0f))
                }
                AnimatedVisibility(open, enter = fadeIn() + expandVertically(), exit = fadeOut() + shrinkVertically()) { Column(Modifier.padding(bottom = 12.dp), Arrangement.spacedBy(6.dp)) {
                    Chips("Show") { for (s in Show.entries) PickChip(s.title, show == s) { show = s } }
                    Chips("Type of test") { PickChip("All types", group == null) { group = null }; for (g in BiomarkerGroup.entries) PickChip(g.title, group == g) { group = g } }
                    Chips("Sort by") { PickChip("A to Z", !newest) { newest = false }; PickChip("Newest test", newest) { newest = true } }
                } }
            }
        } }
        for ((state, list) in shown) {
            item(state.name) { Head(state.title, list.size) }
            items(list, { it.marker.id }) { t -> MarkerCard(t.marker.name, { go("marker/${t.marker.id}") }) {
                Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(5.dp)) {
                    W(numberText(Math.round(t.marker.value * 100) / 100.0), 24.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1); W(t.marker.unit, 14.0, color = Palette.text2, modifier = Modifier.alignByBaseline().weight(1f), lines = 1)
                    Box(Modifier.align(Alignment.CenterVertically)) { MarkerChip(t.state, when (t.marker.flag) { LabMarker.Flag.LOW -> "Low"; LabMarker.Flag.HIGH -> "High"; else -> t.state.title }) }
                }
            } }
        }
        if (rest.isNotEmpty()) {
            item("none") { Head("No data available", rest.size) }
            items(rest, { it.name }) { b -> val none = tr("Not tested yet"); MarkerCard(tr(b.name), { go("untested/" + Uri.encode(b.name)) }) { W("--", 22.0, FontWeight.Bold, modifier = Modifier.clearAndSetSemantics { contentDescription = none }, face = Face.NUMBER, lines = 1) } }
        }
        if (shown.isEmpty() && rest.isEmpty()) item("empty") { Box(Modifier.fillMaxWidth().padding(vertical = 30.dp), Alignment.Center) { W(tr("No biomarkers match."), 16.0, color = Palette.text2) } }
    }) {}
}

@Composable
private fun Chips(title: String, content: @Composable RowScope.() -> Unit) = Column {
    W(tr(title), 13.0, FontWeight.SemiBold, Palette.text2, Modifier.padding(horizontal = 16.dp))
    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), content = content)
}

@Composable
private fun Head(title: String, n: Int) = Row(Modifier.fillMaxWidth().padding(top = 20.dp), Arrangement.SpaceBetween) {
    W(tr(title), 20.0, FontWeight.SemiBold, modifier = Modifier.alignByBaseline()); W(tr(if (n == 1) "%lld biomarker" else "%lld biomarkers", n), 13.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1)
}

@Composable
private fun MarkerCard(name: String, tap: () -> Unit, value: @Composable () -> Unit) = Column(Modifier.padding(top = 10.dp).fillMaxWidth().tap(onClick = tap).card(10.dp).padding(14.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(12.dp)) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { W(name, 16.0, FontWeight.SemiBold, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 13.dp, Palette.text2, 1.9.dp) }
    value()
}

/** A biomarker you have no result for. */
@Composable
fun UntestedMarker(name: String) {
    val b = Biomarker.all.firstOrNull { it.name == name } ?: return InnerPage("") {}
    val go = LocalGo.current; val words = LocalWords.current; val shown = tr(b.name); var adding by remember { mutableStateOf(false) }
    InnerPage("Biomarkers", behind = { CornerGround(Grounds.labs) }) { Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(14.dp)) {
        Column(Modifier.fillMaxWidth().card(14.dp).padding(18.dp), Arrangement.spacedBy(10.dp)) {
            W(tr(b.group.title), 14.0, FontWeight.SemiBold, Palette.text2)
            W(shown, 24.0, FontWeight.Bold)
            W(tr("No result yet"), 17.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 10.dp))
            W(tr("Upload a lab report that includes this test, and its value and history show here."), 15.0, color = Palette.body)
            Box(Modifier.padding(top = 8.dp)) { SolidBar("Upload results") { adding = true } }
        }
        WideButton("Ask Coach about this", Icon.SPARKLES) { go("coach/" + Uri.encode(words.tr("What does %@ show in a blood test, and when is it worth asking my doctor about it?", shown))) }
    } }
    if (adding) FullSheet { AddLab({ adding = false }) }
}
