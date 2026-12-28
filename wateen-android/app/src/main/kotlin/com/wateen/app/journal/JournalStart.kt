package com.wateen.app.journal

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.food.WhitePill
import com.wateen.app.pages.*
import com.wateen.app.settings.Choices
import com.wateen.app.settings.LocalProfile
import com.wateen.shared.intake.ActivityLevel
import com.wateen.shared.journal.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

/** Whether the first morning's page has been seen. */
internal object LocalPicked { fun on(c: Choices) = c.on("journal.picked"); fun done(c: Choices) = c.turn("journal.picked", true) }

/** The habits that suit this person. The region is the phone's own setting; Wateen doesn't look up where you are. */
@Composable
fun rememberPicks(now: Moment = Moment.now()): List<Pick> {
    val p = LocalProfile.current; val region = JournalPicks.region(java.util.TimeZone.getDefault().id, LocalConfiguration.current.locales[0].country)
    return remember(p, region) { JournalPicks.of(About(p.age(now), p.woman, region, Cal().month(now), p.cycle, p.fasting(now), p.caffeine, p.level == ActivityLevel.ACTIVE || p.level == ActivityLevel.VERY_ACTIVE)) }
}

/** The first morning: habits picked for you, each with its reason, to keep or leave. */
@Composable
fun JournalStart(now: Moment, close: () -> Unit, picks: List<Pick> = rememberPicks(now), done: () -> Unit) {
    val log = LocalJournal.current; val mine = remember { if (log.started) log.selected else emptyList() }
    // Someone who already keeps a journal sees theirs ticked and the suggestions waiting; a new one starts with the suggestions.
    var ticked by remember { mutableStateOf(if (mine.isNotEmpty()) mine else picks.map { it.id }) }
    var all by remember { mutableStateOf(false) }
    val woman = LocalProfile.current.woman
    val shown = (mine + picks.map { it.id }).distinct().mapNotNull { id -> log.habits.firstOrNull { it.id == id } }.filter { !it.womenOnly || woman }
    Page {
        Column(Modifier.fillMaxSize().fadesUnder().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)) {
            Spacer(Modifier.belowStatusBar().height(64.dp))
            Caps(tr("Your journal"), 12.0, Palette.ai)
            W(tr("Picked for you"), 32.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 8.dp).semantics { heading() })
            W(tr("A few quick questions each morning show what helps your sleep and recovery. We picked these from your age, sex, what you track and the region your phone is set to. Keep what fits."), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 10.dp))
            Column(Modifier.padding(top = 22.dp), Arrangement.spacedBy(10.dp)) { for (h in shown) key(h.id) {
                val on = h.id in ticked
                Row(Modifier.fillMaxWidth().semantics { selected = on }.tap { ticked = if (on) ticked - h.id else ticked + h.id }.card(16.dp).padding(horizontal = 18.dp, vertical = 14.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                        W(tr(h.question), 16.0, FontWeight.Medium, if (on) Palette.text else Palette.text2)
                        W(tr(picks.firstOrNull { it.id == h.id }?.why ?: "You chose this"), 13.0, color = if (on) Palette.ai else Palette.text3)
                    }
                    if (on) Box(Modifier.size(26.dp).background(Palette.recoveryHigh.now, CircleShape), Alignment.Center) { Glyph(Icon.CHECK, 14.dp, always(0x000000), 2.8.dp) } else Box(Modifier.size(26.dp).border(1.6.dp, Palette.text3.now, CircleShape))
                }
            } }
            Row(Modifier.padding(top = 10.dp).fillMaxWidth().tap { log.selected = ticked; all = true }.padding(vertical = 12.dp), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) { Glyph(Icon.PLUS, 15.dp, Palette.ai, 2.dp); W(tr("See all habits"), 15.0, FontWeight.SemiBold, Palette.ai) }
            W(tr("You can change this any time with the pencil in your Journal."), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 4.dp))
            Spacer(Modifier.aboveNavigation().height(130.dp))
        }
        Box(Modifier.belowStatusBar().fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) { BarButton(Icon.CLOSE, tr("Close"), Modifier.align(Alignment.CenterStart), close) }
        Box(Modifier.align(Alignment.BottomCenter).aboveNavigation().padding(horizontal = 22.dp).padding(bottom = 6.dp).shadow(1.dp, CircleShape)) { WhitePill(tr("Start with %lld habits", ticked.size), enabled = ticked.isNotEmpty()) { log.selected = ticked; done() } }
    }
    if (all) FullSheet { HabitPicker { all = false; ticked = log.selected } }
}
