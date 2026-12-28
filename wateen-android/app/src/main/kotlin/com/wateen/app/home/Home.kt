package com.wateen.app.home

import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.zIndex
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.shared.health.HealthCheck
import com.wateen.shared.health.InsightCard
import java.util.Locale

// The iPhone's Home (TodayView.swift), section by section, with its sizes.

data class ActivityRow(val icon: Icon, val value: String, val title: String, val start: String, val end: String, val tint: Tone = Palette.sleep, val tag: String? = null, val open: String? = null, /** How long an activity lasted; null for sleep. */ val minutes: Double? = null)

/** What Home shows. Null means there's no reading, never a zero. */
data class HomeState(
    val initial: String, val name: String?, val streak: Int, val battery: Int?, val connected: Boolean,
    val sleep: Int?, val recovery: Int?, val strain: Double?, val target: ClosedFloatingPointRange<Double>?,
    val stress: Double?, val stressTime: String?, val activities: List<ActivityRow>,
    val tonight: Tonight? = null, val week: List<JournalDay> = emptyList(), val dashboard: List<DashItem> = emptyList(),
    /** Nights still needed before Recovery is personal; 0 once ready. */
    val nightsLeft: Int = 0,
    val health: HealthCheck? = null,
    val stressChart: StressChart? = null, val days: List<WeekDay> = emptyList(),
    /** The day began before midnight and is still going. */
    val overMidnight: Boolean = false,
    val insights: List<InsightCard> = emptyList(),
    /** Hours asleep on the last nights, for the cards' small picture. */
    val nightHours: List<Double> = emptyList(), val getStarted: Boolean = false, val paired: Boolean = false,
    /** Still the last saved numbers. */
    val updating: Boolean = false,
    /** Today's outlook has been opened. */
    val outlookSeen: Boolean = false,
    /** What the pager says: Today, or an earlier day. */
    val dayTitle: String? = null, val canGoBack: Boolean = false,
    /** Set while an earlier day is on show. */
    val past: PastView? = null,
    /** Sleep and Recovery are hidden in Settings. */
    val hidden: Boolean = false,
    /** After 8 in the evening: the outlook looks back on the day. */
    val night: Boolean = false,
    /** Settings, App settings, New design. */
    val newDesign: Boolean = false,
    /** The dashboard's last seven days, for the new design's tiles. */
    val weeks: Map<DashMetric, List<WeekPoint>> = emptyMap(),
    /** Yesterday's journal has answers. */
    val yesterdayLogged: Boolean = false,
)

/** [measured] is null while the day is still loading. */
data class PastView(val measured: Boolean?, val date: String)

/** What Home's buttons do. Those of pages not built yet do nothing. */
class HomeActions(
    val openBand: () -> Unit = {}, val move: (Int) -> Unit = {}, val calendar: () -> Unit = {},
    val dismiss: (String) -> Unit = {}, val hideGetStarted: () -> Unit = {}, val refresh: suspend () -> String? = { null },
)

@Composable
fun HomeScreen(s: HomeState, scroll: ScrollState = rememberScrollState(), actions: HomeActions = HomeActions(), pull: HomePull = rememberHomePull(actions.refresh), more: @Composable () -> Unit = {}) = Page {
    val behind = rememberGraphicsLayer()
    var ringsEnd by remember { mutableIntStateOf(Int.MAX_VALUE) }
    val pinned by remember { derivedStateOf { scroll.value > ringsEnd } }
    Box(Modifier.fillMaxSize().seenThrough(behind)) {
    Column(Modifier.nestedScroll(pull).verticalScroll(scroll).graphicsLayer { translationY = pull.pull }.then(if (s.newDesign) Modifier.glow(s) else Modifier).belowStatusBar().padding(horizontal = 16.dp).aboveNavigation().padding(bottom = 24.dp + dockHeight)) {
        // The page comes down with the finger; the bar goes up by as much, so it stays put.
        Box(Modifier.zIndex(1f).graphicsLayer { translationY = -pull.pull }) { TopBar(s, actions); PullArrow(pull, Modifier.align(Alignment.BottomCenter)) }
        if (s.past == null) CaughtUp(pull)
        Box(Modifier.fillMaxWidth().padding(top = 26.dp)) { Wordmark(Modifier); Box(Modifier.matchParentSize().wrapContentSize(unbounded = true)) { PullLogo(pull, Modifier) }; com.wateen.app.demo.DemoBadge(Modifier.align(Alignment.CenterEnd)) }
        Modifier.onPlaced { ringsEnd = (it.positionInParent().y + it.size.height).toInt() }.padding(top = 22.dp).let { if (s.newDesign) BigRings(s, it) else Rings(s, it) }
        if (s.past != null) { PastSections(s); return@Column }
        if (s.newDesign) {
            Sentence(s, Modifier.padding(top = 22.dp))
            if (s.getStarted) GetStarted(s.paired, actions, Modifier.padding(top = 22.dp))
            NewDayCard(s, Modifier.padding(top = 16.dp))
            s.tonight?.let { TonightCard(it, Modifier.padding(top = 12.dp), 18.dp) }
            if (s.week.isNotEmpty()) NewJournalCard(s.yesterdayLogged, Modifier.padding(top = 12.dp))
            InsightStack(s, pull.refreshing, actions.dismiss, Modifier.padding(top = 14.dp))
            Monitors(s, Modifier.padding(top = if (s.insights.isEmpty()) 12.dp else 22.dp))
        } else {
            InsightStack(s, pull.refreshing, actions.dismiss, Modifier.padding(top = 27.dp))
            Monitors(s, Modifier.padding(top = if (s.insights.isEmpty()) 27.dp else 17.dp))
            if (s.getStarted) GetStarted(s.paired, actions, Modifier.padding(top = 33.dp))
            MyDayTitle()
            Outlook(s, Modifier.padding(top = 17.dp))
            Activities(s, Modifier.padding(top = 17.dp))
            s.tonight?.let { TonightCard(it, Modifier.padding(top = 17.dp)) }
            if (s.week.isNotEmpty()) JournalCard(s.week, Modifier.padding(top = 17.dp))
        }
        if (s.nightsLeft > 0) {
            SectionTitle(tr("Looking Ahead"), Modifier.padding(top = 27.dp))
            CalibrationCard(s.nightsLeft, Modifier.padding(top = 8.dp))
        }
        if (s.dashboard.isNotEmpty()) {
            SectionTitle(tr("My Dashboard"), Modifier.padding(top = 26.dp)) { CustomizeButton() }
            if (s.newDesign) { if (s.nightsLeft > 0) Personalizing(); Tiles(s) } else Dashboard(s.dashboard, s.nightsLeft, s.stressChart, s.days)
        }
        more()
    }
    val fade by animateFloatAsState(if (pinned && s.past == null) 1f else 0f, if (LocalStill.current) snap() else tween(180, easing = EaseOut), label = "rings")
    if (fade > 0) PinnedRings(s, Modifier.alpha(fade))
    }
    Dock(behind, Modifier.align(Alignment.BottomCenter))
}

/** Opens a page. */
@Composable
internal fun opens(page: String): () -> Unit { val go = com.wateen.app.pages.LocalGo.current; return { go(page) } }

@Composable
private fun Monitors(s: HomeState, modifier: Modifier) = Row(modifier, Arrangement.spacedBy(12.dp)) {
    val corner = if (s.newDesign) 18.dp else 12.dp
    HalfCard(tr("Health monitor"), "vitals", corner) { HealthReading(s) }
    HalfCard(tr("Stress monitor"), "stress", corner) { StressReading(s) }
}

@Composable
private fun MyDayTitle() = SectionTitle(tr("My Day"), Modifier.padding(top = 33.dp)) { AddButton() }

@Composable
internal fun AddButton() {
    var adding by remember { mutableStateOf(false) }
    Box(Modifier.size(32.dp).background(Palette.ink.now, RoundedCornerShape(8.dp)).tap(tr("Add to my day")) { adding = true }, Alignment.Center) {
        Glyph(Icon.PLUS, 16.dp, Palette.onInk, 2.3.dp)
        if (adding) AddMenu { adding = false }
    }
}

/** An earlier day under the rings: its activities, sleep to sleep, and that week's journal. */
@Composable
private fun PastSections(s: HomeState) {
    MyDayTitle()
    if (s.past?.measured != null) Outlook(s, Modifier.padding(top = 17.dp))
    Activities(s, Modifier.padding(top = 17.dp))
    if (s.week.isNotEmpty()) JournalCard(s.week, Modifier.padding(top = 17.dp))
    W(s.past?.date.orEmpty(), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 24.dp))
}

private val pagerFill = Tone(0xE6E9EB, 0x31383D)
private val pagerDay = Tone(0xD5D9DC, 0x454C51)
private val streakFill = Tone(0xE4E7EA, 0x2F373C)

@Composable
private fun TopBar(s: HomeState, actions: HomeActions) = Box(Modifier.fillMaxWidth().height(32.dp)) {
    Box(Modifier.align(Alignment.CenterStart)) {
        com.wateen.app.profile.Avatar(s.initial, 32.dp, Modifier.tap(tr("Profile"), onClick = opens("profile")))
        val days = tr("Day streak, %lld days", s.streak)
        Row(
            Modifier.padding(start = 27.dp).height(32.dp).background(streakFill.now, RoundedCornerShape(12.dp)).tap(onClick = opens("streak")).padding(start = 16.dp, end = 10.dp)
                .clearAndSetSemantics { contentDescription = days },
            Arrangement.spacedBy(12.dp), Alignment.CenterVertically,
        ) {
            Flame(19.5.dp, s.streak > 0)
            W("${s.streak}", 13.5, FontWeight.Bold, face = Face.NUMBER)
        }
    }
    // Just opened, the logo turns here until today is worked out; the last numbers show meanwhile.
    if (s.updating && s.past == null) TurningMark(24.dp, Modifier.align(Alignment.Center))
    else Row(Modifier.align(Alignment.Center).widthIn(min = 138.dp).height(30.dp).background(pagerFill.now, CircleShape), verticalAlignment = Alignment.CenterVertically) {
        Arrow(Icon.BACK, tr("Previous day"), s.canGoBack) { actions.move(-1) }
        Box(Modifier.widthIn(min = 82.dp).height(26.dp).background(pagerDay.now, CircleShape).tap(tr("Opens a calendar"), onClick = actions.calendar).padding(horizontal = 10.dp), Alignment.Center) {
            Caps(s.dayTitle ?: tr("Today"), 11.5, lines = 1, shrinkTo = 0.7)
        }
        Arrow(Icon.FORWARD, tr("Next day"), s.past != null) { actions.move(1) }
    }
    val status = tr(if (s.connected) "Band connected" else "Band not connected")
    Row(Modifier.align(Alignment.CenterEnd).clearAndSetSemantics { contentDescription = status }.tap(onClick = actions.openBand), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) {
        s.battery?.let { LeftToRight { W("$it%", 15.0, FontWeight.Medium, Palette.text2, face = Face.NUMBER) } }
        LeftToRight {
            Box {
                BandGlyph()
                if (s.connected) Box(Modifier.align(Alignment.TopEnd).offset(2.6.dp, 1.4.dp).size(8.2.dp).background(hex(0x16D98A), CircleShape).border(1.2.dp, Palette.background.now, CircleShape))
            }
        }
    }
}

@Composable
private fun Arrow(icon: Icon, label: String, on: Boolean, move: () -> Unit) = Box(Modifier.size(28.dp, 30.dp).tap(label, on, onClick = move), Alignment.Center) { Glyph(icon, 12.dp, Palette.text, 2.2.dp, Modifier.offset(if (icon == Icon.BACK) 2.5.dp else (-2.5).dp)) }

@Composable
private fun Wordmark(modifier: Modifier) = LeftToRight {
    Row(modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "Wateen" }, Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        // The name alone, without the round mark.
        WateenName(14.0)
    }
}

@Composable
private fun Rings(s: HomeState, modifier: Modifier) = Row(modifier.fillMaxWidth()) {
    Ring(tr("Sleep"), "sleep") { if (s.hidden) HiddenDial() else Dial(s.sleep?.let { it / 100.0 }, Palette.sleep, 82.dp, 6.dp) { DialNumber(s.sleep?.toString(), "%", 27.0) } }
    Ring(tr("Recovery"), "recovery") {
        if (s.hidden) HiddenDial() else Dial(s.recovery?.let { it / 100.0 }, s.recovery?.let(Palette::recovery) ?: Palette.recoveryHigh, 82.dp, 6.dp) { DialNumber(s.recovery?.toString(), "%", 27.0) }
    }
    Ring(tr("Strain"), "strain") {
        Dial(s.strain?.let { it / 21 }, Palette.activity, 82.dp, 6.dp, s.target?.takeIf { !s.hidden }?.let { it.start / 21..it.endInclusive / 21 }, s.target?.takeIf { !s.hidden }?.let { (it.start + it.endInclusive) / 42 }) {
            DialNumber(s.strain?.let(::one), size = 27.0)
        }
    }
}

@Composable
internal fun HiddenDial(size: androidx.compose.ui.unit.Dp = 82.dp, line: androidx.compose.ui.unit.Dp = 6.dp) = Dial(null, Palette.text3, size, line) { val name = tr("Hidden"); Glyph(Icon.EYE_OFF, 25.dp, Palette.text3, 1.8.dp, Modifier.semantics { contentDescription = name }) }

@Composable
private fun RowScope.Ring(title: String, page: String, dial: @Composable () -> Unit) {
    val hint = tr("Opens %@", title)
    Column(Modifier.weight(1f).tap(hint, onClick = opens(page)), Arrangement.spacedBy(13.dp), Alignment.CenterHorizontally) {
        dial()
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Caps(title, 11.4)
            Glyph(Icon.FORWARD, 11.dp, weight = 1.3.dp, modifier = Modifier.offset((-2.5).dp))
        }
    }
}

/** Small rings that stay at the top once the big ones scroll away. */
@Composable
private fun PinnedRings(s: HomeState, modifier: Modifier) {
    val top = Palette.pageTop.now
    Row(modifier.fillMaxWidth().background(Brush.verticalGradient(0f to top, 0.78f to top, 1f to top.copy(alpha = 0f))).belowStatusBar().padding(start = 16.dp, end = 40.dp, bottom = 28.dp)) {
        PinnedRing(tr("Sleep"), "sleep", s.sleep?.takeIf { !s.hidden }?.let { it / 100.0 }, Palette.sleep)
        PinnedRing(tr("Recovery"), "recovery", s.recovery?.takeIf { !s.hidden }?.let { it / 100.0 }, s.recovery?.let(Palette::recovery) ?: Palette.recoveryHigh)
        PinnedRing(tr("Strain"), "strain", s.strain?.let { it / 21 }, Palette.activity)
    }
}

@Composable
private fun RowScope.PinnedRing(title: String, page: String, progress: Double?, color: Tone) =
    Row(Modifier.weight(1f).height(40.dp).tap(tr("Opens %@", title), onClick = opens(page)), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        Dial(progress, color, 24.dp, 2.5.dp)
        Caps(title, 11.0, lines = 1)
    }

/** Half of the row under the rings: a heading, then one line at the bottom. */
@Composable
private fun RowScope.HalfCard(title: String, page: String, corner: androidx.compose.ui.unit.Dp, content: @Composable RowScope.() -> Unit) =
    Column(Modifier.weight(1f).height(92.dp).tap(onClick = opens(page)).card(corner).padding(horizontal = 16.dp, vertical = 18.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Caps(title, 11.3, modifier = Modifier.weight(1f), lines = 1, shrinkTo = 0.7)
            Glyph(Icon.FORWARD, 14.dp)
        }
        Spacer(Modifier.weight(1f))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically, content = content)
    }

private val quiet = Tone(0xE2E5E8, 0x45494D)

@Composable
private fun NoReading() = Box(Modifier.size(24.dp).background(quiet.now, RoundedCornerShape(6.dp)), Alignment.Center) { Box(Modifier.size(7.dp).background(Palette.text2.now, CircleShape)) }

@Composable
private fun HealthReading(s: HomeState) {
    val ok = (s.health as? HealthCheck.Range)?.let { it.inRange == it.total } ?: false
    val (word, detail) = when (val h = s.health) {
        null -> { NoReading(); return W(tr(if (s.nightsLeft == 0) "No night yet" else "Calibrating"), 12.5, color = Palette.text2) }
        is HealthCheck.Flag -> tr(h.word) to tr(h.kind?.title ?: "Blood Oxygen").let { if (h.more > 0) tr("%@ +%lld", it, h.more) else it }
        is HealthCheck.Range -> tr(if (ok) "Within range" else "Outside range") to tr("%lld/%lld Metrics", h.inRange, h.total)
    }
    val tone = if (ok) Palette.recoveryHigh else if ((s.health as? HealthCheck.Flag)?.severe == true) Palette.alert else Palette.caution
    Box(Modifier.size(24.dp).background(tone.now.copy(alpha = 0.18f), RoundedCornerShape(6.dp)), Alignment.Center) { Glyph(if (ok) Icon.CHECK else Icon.ALERT, 13.dp, tone, 2.4.dp) }
    Column {
        Caps(word, 10.5, tone, lines = 1, shrinkTo = 0.8)
        W(detail, 12.5, lines = 1, shrinkTo = 0.8)
    }
}

@Composable
private fun StressReading(s: HomeState) {
    if (s.stress == null) { NoReading(); return W(tr("No reading yet"), 12.5, color = Palette.text2) }
    val (word, tone) = stressLook(s.stress)
    Box(Modifier.size(24.dp).background(tone.now.copy(alpha = 0.18f), RoundedCornerShape(6.dp)), Alignment.Center) { W(one(s.stress), 14.0, FontWeight.Bold, tone, face = Face.NUMBER, lines = 1) }
    Column {
        Caps(tr(word), 10.5, tone)
        s.stressTime?.let { W(it, 12.5) }
    }
}

@Composable
internal fun SectionTitle(title: String, modifier: Modifier, trailing: @Composable () -> Unit = {}) =
    Row(modifier.fillMaxWidth().height(36.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) { W(title, 21.0, FontWeight.SemiBold); trailing() }

private val outlookFrom = Tone(0xE9DCC6, 0x6E604E)
private val outlookTo = Tone(0xD5DCE3, 0x3A434B)

@Composable
private fun Outlook(s: HomeState, modifier: Modifier) {
    val night = s.night && s.past == null; val review = s.past != null || night; val ink = if (night) NightHome.white else Palette.text
    val ends = (if (review || s.outlookSeen) listOf(Palette.card.now, Palette.card.now) else listOf(outlookFrom.now, outlookTo.now)).let { if (isArabic) it.reversed() else it }
    val title = if (review) "Day In Review" else "Daily Outlook"
    Row(modifier.fillMaxWidth().height(46.dp).tap(onClick = opens("outlook")).background(if (night) NightHome.fill() else Brush.horizontalGradient(ends), RoundedCornerShape(12.dp)).then(if (night) Modifier.border(1.dp, NightHome.edge, RoundedCornerShape(12.dp)) else Modifier).padding(horizontal = 16.dp),
        Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        Glyph(if (night) Icon.MOON else if (review) Icon.MOON_LINE else Icon.SUN, if (review) 18.dp else 20.5.dp, ink, 1.4.dp)
        W(s.name?.let { tr("%@'s $title", it) } ?: tr(title), 15.5, FontWeight.Medium, ink, modifier = Modifier.weight(1f), lines = 1)
        Glyph(Icon.FORWARD, 16.dp, ink)
    }
}

private val rowFill = Tone(0xE9EBED, 0x3F4244)
private val buttonFill = Tone(0xE4E7E9, 0x3E4143)

@Composable
private fun Activities(s: HomeState, modifier: Modifier) =
    Column(modifier.fillMaxWidth().card().padding(start = 12.dp, end = 12.dp, top = 14.dp, bottom = 16.dp), Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 2.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Caps(tr(if (s.overMidnight || s.past != null) "Activities" else "Today's activities"), 11.3)
            Box(Modifier.size(30.dp, 16.dp).tap(tr("Strain"), onClick = opens("strain")), Alignment.Center) { Glyph(Icon.EXPAND, 19.dp, weight = 1.3.dp, modifier = Modifier.offset(y = (-1).dp)) }
        }
        s.activities.forEach { Activity(it) }
        if (s.past != null && s.past.measured == null) Box(Modifier.fillMaxWidth().height(56.dp), Alignment.Center) { Turning { WateenMark(20.dp, Palette.text3) } }
        else if (s.activities.isEmpty() && s.past != null) Box(Modifier.padding(horizontal = 4.dp)) {
            PendingNote(tr(if (s.past.measured == true) "No sleep or activities were recorded on this day." else "The band didn't record this day, so there's nothing to show."))
        }
        else if (s.activities.isEmpty()) Row(Modifier.padding(start = 4.dp, end = 4.dp, top = 8.dp), Arrangement.spacedBy(8.dp)) {
            Glyph(Icon.WAVES, 22.dp, weight = 1.2.dp)
            W(tr("Workouts are detected from heart rate and steps, and named by type. You can also add one or start one live."), 13.0, color = Palette.body)
        }
        Row(Modifier.padding(top = 8.dp), Arrangement.spacedBy(12.dp)) {
            HomeButton(Icon.PLUS, tr("Add activity"), Modifier.weight(1f), "addActivity")
            if (s.past == null) HomeButton(Icon.STOPWATCH, tr("Start activity"), Modifier.weight(1f), "live")
        }
    }

@Composable
private fun Activity(a: ActivityRow) =
    Row(Modifier.fillMaxWidth().then(if (a.open != null) Modifier.tap(onClick = opens(a.open)) else Modifier).height(56.dp).background(rowFill.now, RoundedCornerShape(10.dp)).padding(start = 8.dp, end = 12.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.size(95.dp, 38.dp).background(a.tint.now, RoundedCornerShape(8.dp)), Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
            Glyph(a.icon, if (a.icon == Icon.PERSON) 23.dp else 19.dp, Tone(Color.White, Color.White))
            W(a.value, 17.0, FontWeight.Bold, face = Face.NUMBER, tint = Color.White)
        }
        Column(Modifier.padding(start = 16.dp).weight(1f), Arrangement.spacedBy(2.dp)) {
            Caps(a.title, 12.0, lines = 1)
            a.tag?.let { Caps(it, 9.5, Palette.brand, lines = 1) }
        }
        W(a.start + "\n" + a.end, 12.0, FontWeight.SemiBold, Palette.text2, face = Face.NUMBER, align = TextAlign.End, lineSpacing = 4.0)
        Box(Modifier.padding(start = 8.dp).size(2.dp, 27.dp).background(a.tint.now, CircleShape))
    }

@Composable
fun HomeButton(icon: Icon, title: String, modifier: Modifier, page: String) =
    Row(modifier.height(40.dp).tap(onClick = opens(page)).background(buttonFill.now, RoundedCornerShape(8.dp)).padding(horizontal = 10.dp), Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
        Glyph(icon, when (icon) { Icon.PLUS -> 17.dp; Icon.PENCIL_SOLID -> 15.dp; Icon.BULB -> 20.dp; else -> 19.dp }, Palette.text, 1.4.dp)
        Caps(title, 11.0, lines = 1)
    }

internal fun one(v: Double) = String.format(Locale.ROOT, "%.1f", v)
