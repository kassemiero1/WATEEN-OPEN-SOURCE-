package com.wateen.app.home

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.health.TrendMetric

// NewHome.swift: the new design (Settings, App settings, New design). A big Recovery ring over a glow in its
// colour, one sentence about the day, My Day as a short timeline, and a dashboard of tiles.

/** One day of a tile's small line: how many days ago, and its value. */
data class WeekPoint(val back: Int, val value: Double)

/** The soft light behind the rings, in Recovery's colour. It scrolls away with them. */
@Composable
internal fun Modifier.glow(s: HomeState): Modifier {
    val tone = s.recovery?.takeIf { !s.hidden }?.let(Palette::recovery) ?: return this
    val color = tone.now.copy(alpha = if (LocalDark.current) 0.32f else 0.16f)
    return drawBehind {
        val r = 255.dp.toPx(); val at = Offset(size.width / 2, 237.dp.toPx())
        drawCircle(Brush.radialGradient(listOf(color, color.copy(alpha = 0f)), at, r), r, at)
    }
}

/** What to say about today under the rings: a title and a line. The target is the Strain ring's own. */
internal fun sentence(s: HomeState, w: Words): Pair<String, String> {
    val r = s.recovery ?: return if (s.nightsLeft == 0) w.tr("No night yet") to w.tr("Sleep with the band on to see your Recovery.")
        else w.tr("Getting to know you") to w.tr("Your scores appear after a few nights with the band.")
    val title = w.tr(if (r >= 67) "You're recovered." else if (r >= 34) "You're partly recovered." else "Your body needs rest.")
    val t = s.target ?: return title to w.tr(if (r >= 67) "A good day to push yourself." else if (r >= 34) "A normal day suits you." else "Take it easy today.")
    val now = s.strain ?: 0.0
    return title to w.tr(if (now < t.start) "Aim for a Strain of %@ to %@ today." else if (now <= t.endInclusive) "You reached today's Strain target, %@ to %@." else "You passed today's Strain target, %@ to %@.", one(t.start), one(t.endInclusive))
}

/**
 * From 8 in the evening to 5 in the morning Home looks back on the day instead of ahead:
 * "Day In Review" with a crescent on black, as WHOOP does.
 */
object NightHome {
    fun isNight(now: Moment, cal: Cal = Cal()) = cal.minuteOfDay(now) / 60 !in 5..19
    val white = Tone(0xFFFFFF, 0xFFFFFF)
    private val ends = listOf(Color(0xFF1C1430), Color(0xFF05070A), Color(0xFF0A2529))
    @Composable fun fill() = Brush.horizontalGradient(if (isArabic) ends.reversed() else ends)
    val edge = Color.White.copy(alpha = 0.16f)
}

/** The sentence, and Coach's look at the day under it: ahead with a sun, back with a crescent at night. */
@Composable
internal fun Sentence(s: HomeState, modifier: Modifier) = Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
    if (!s.hidden) {
        val (title, line) = sentence(s, LocalWords.current)
        W(title, 22.0, FontWeight.SemiBold, modifier = Modifier.semantics { heading() }, align = TextAlign.Center)
        W(line, 15.5, color = Palette.body, modifier = Modifier.padding(top = 6.dp), align = TextAlign.Center)
    }
    Box(Modifier.padding(top = 6.dp).heightIn(min = 48.dp).tap(onClick = opens("outlook")), Alignment.Center) {
        val ink = if (s.night) NightHome.white else Palette.text
        Row((if (s.night) Modifier.background(NightHome.fill(), CircleShape).border(1.dp, NightHome.edge, CircleShape) else Modifier.background(Palette.text.now.copy(alpha = 0.08f), CircleShape)).heightIn(min = 34.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) {
            Glyph(if (s.night) Icon.MOON else Icon.SUN, if (s.night) 14.dp else 16.dp, ink, 1.7.dp)
            Caps(tr(if (s.night) "Day In Review" else "Daily Outlook"), 11.0, ink)
            Glyph(Icon.FORWARD, 10.dp, ink, 2.4.dp)
        }
    }
}

@Composable
internal fun BigRings(s: HomeState, modifier: Modifier) = Row(modifier.fillMaxWidth().padding(horizontal = 6.dp), Arrangement.SpaceBetween, Alignment.Bottom) {
    BigRing(tr("Sleep"), "sleep") { if (s.hidden) HiddenDial(92.dp, 8.dp) else Dial(s.sleep?.let { it / 100.0 }, Palette.sleep, 92.dp, 8.dp) { DialNumber(s.sleep?.toString(), size = 27.0) } }
    BigRing(tr("Recovery"), "recovery") {
        if (s.hidden) HiddenDial(128.dp, 11.dp) else Dial(s.recovery?.let { it / 100.0 }, s.recovery?.let(Palette::recovery) ?: Palette.recoveryHigh, 128.dp, 11.dp) { DialNumber(s.recovery?.toString(), size = 38.0) }
    }
    BigRing(tr("Strain"), "strain") {
        val goal = s.target?.takeIf { !s.hidden }
        Dial(s.strain?.let { it / 21 }, Palette.activity, 92.dp, 8.dp, goal?.let { it.start / 21..it.endInclusive / 21 }, goal?.let { (it.start + it.endInclusive) / 42 }) { DialNumber(s.strain?.let(::one), size = 27.0) }
    }
}

@Composable
private fun BigRing(title: String, page: String, dial: @Composable () -> Unit) {
    val hint = tr("Opens %@", title)
    Column(Modifier.tap(hint, onClick = opens(page)), Arrangement.spacedBy(13.dp), Alignment.CenterHorizontally) { dial(); Caps(title, 11.4) }
}

/** My Day as a line from last night through today's activities. */
@Composable
internal fun NewDayCard(s: HomeState, modifier: Modifier) = Column(modifier.fillMaxWidth().card(18.dp).padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 8.dp)) {
    Row(Modifier.fillMaxWidth().padding(bottom = 6.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        Caps(tr("My Day"), 12.0, modifier = Modifier.semantics { heading() })
        AddButton()
    }
    val lines = s.activities.map { a -> Triple(a, a.minutes?.let { listOfNotNull(a.start, duration(it, isArabic), a.tag).joinToString(" · ") } ?: tr("%@ to %@", a.start, a.end), a.tint as Tone?) }
    lines.forEachIndexed { i, (a, detail, tint) -> DayLine(a.title, detail, a.value, tint, i == 0, i == lines.lastIndex, a.open) }
    if (lines.isEmpty()) W(tr("Nothing yet."), 15.0, color = Palette.text2, modifier = Modifier.heightIn(min = 40.dp))
}

@Composable
private fun DayLine(title: String, detail: String, value: String, tint: Tone?, first: Boolean, last: Boolean, open: String?) {
    val rule = Palette.text.now.copy(alpha = 0.13f); val rtl = isArabic
    Row(Modifier.fillMaxWidth().then(open?.let { Modifier.tap(onClick = opens(it)) } ?: Modifier).drawBehind {
        // Joins the dots, broken around each of them.
        val x = 6.dp.toPx().let { if (rtl) size.width - it else it }; val gap = 10.dp.toPx(); val mid = size.height / 2
        if (!first) drawLine(rule, Offset(x, 0f), Offset(x, mid - gap), 2.dp.toPx())
        if (!last) drawLine(rule, Offset(x, mid + gap), Offset(x, size.height), 2.dp.toPx())
    }.heightIn(min = 48.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(13.dp), Alignment.CenterVertically) {
        Box(Modifier.size(12.dp).then(if (tint != null) Modifier.background(tint.now, CircleShape) else Modifier.border(2.dp, Palette.text2.now, CircleShape)))
        FlowRow(Modifier.weight(1f), Arrangement.spacedBy(10.dp)) {
            W(title, 16.0, FontWeight.SemiBold, modifier = Modifier.alignByBaseline(), lines = 1)
            W(detail, 13.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1, shrinkTo = 0.8)
        }
        W(value, 19.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
    }
}

/** Asks about yesterday until it is answered; then it leads to what the habits do to you. */
@Composable
internal fun NewJournalCard(done: Boolean, modifier: Modifier) {
    val go = opens(if (done) "journal" else "journal/morning")
    Row(modifier.fillMaxWidth().tap(onClick = go).card(18.dp).padding(16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            W(tr(if (done) "Yesterday is logged" else "How was yesterday?"), 17.0, FontWeight.SemiBold)
            W(tr(if (done) "Tap to open your journal" else "A few quick questions"), 13.0, color = Palette.text2)
        }
        if (done) Pill(tr("Insights"), false, Modifier.tap(tr("Behavior insights"), onClick = opens("impacts"))) else Pill(tr("Start"), true)
    }
}

@Composable
private fun Pill(title: String, filled: Boolean, modifier: Modifier = Modifier) =
    Box(modifier.background(if (filled) Palette.ink.now else Palette.text.now.copy(alpha = 0.1f), CircleShape).heightIn(min = 40.dp).padding(horizontal = 19.dp), Alignment.Center) { Caps(title, 11.5, if (filled) Palette.onInk else Palette.text, lines = 1) }

private val DashMetric.tileTitle get() = when (this) {
    DashMetric.HRV -> "HRV"; DashMetric.RESTING_HR -> "Resting HR"; DashMetric.ZONES_LOW -> "Zones 1-3 this week"; DashMetric.ZONES_HIGH -> "Zones 4-5 this week"
    DashMetric.ZONES_ALL -> "All zones this week"; DashMetric.STRENGTH -> "Strength this week"; else -> title
}
private val DashMetric.unit get() = when (this) { DashMetric.HRV -> "ms"; DashMetric.RESTING_HR, DashMetric.AVG_HR -> "bpm"; else -> null }
private val DashMetric.tint get() = when (this) {
    DashMetric.HRV, DashMetric.VO2 -> Palette.hrv
    DashMetric.RESTING_HR, DashMetric.AVG_HR, DashMetric.SKIN_TEMP -> Palette.heartRate
    DashMetric.RECOVERY -> Palette.recoveryHigh
    DashMetric.BREATHING, DashMetric.WATER -> Palette.water
    DashMetric.CAFFEINE, DashMetric.PROTEIN, DashMetric.WEIGHT -> Palette.nutrition
    else -> if (sleepy) Palette.sleep else Palette.activity
}
/** The trend a tile's small line shows. */
val DashMetric.trend: TrendMetric? get() = page?.removePrefix("trend/")?.let { n -> TrendMetric.entries.firstOrNull { it.name == n } }

/** Tiles in pairs, charts on their own, in the order chosen in Customize. */
internal fun tileRows(items: List<DashItem>): List<List<DashItem>> = items.fold(mutableListOf<List<DashItem>>()) { rows, item ->
    val last = rows.lastOrNull()
    if (!item.metric.chart && last?.size == 1 && !last[0].metric.chart) rows[rows.lastIndex] = last + item else rows += listOf(item)
    rows
}

@Composable
internal fun Tiles(s: HomeState) = Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(12.dp)) {
    for (row in tileRows(s.dashboard)) when (row[0].metric) {
        DashMetric.STRESS_CHART -> s.stressChart?.let { Box(Modifier.tap(onClick = opens("stress"))) { StressCard(it, s.nightsLeft) } }
        DashMetric.WEEK_CHART -> if (s.days.isNotEmpty()) WeekBars(s.days)
        else -> Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), Arrangement.spacedBy(12.dp)) { for (item in row) Tile(item, s.weeks[item.metric].orEmpty(), Modifier.weight(1f).fillMaxHeight()) }
    }
}

/** Today's value, your usual, and the last seven days as a small line. */
@Composable
private fun Tile(d: DashItem, week: List<WeekPoint>, modifier: Modifier) =
    Column(modifier.then(d.metric.page?.let { Modifier.tap(onClick = opens(it)) } ?: Modifier).card(18.dp).padding(15.dp).semantics(mergeDescendants = true) {}) {
        W(tr(d.metric.tileTitle), 14.0, FontWeight.SemiBold, Palette.text2, lines = 1, shrinkTo = 0.75)
        Row(Modifier.padding(top = 3.dp), Arrangement.spacedBy(4.dp)) {
            W(d.value ?: "—", 31.0, FontWeight.Bold, if (d.value == null) Palette.text3 else Palette.text, Modifier.alignByBaseline(), Face.NUMBER, lines = 1, shrinkTo = 0.6)
            if (d.value != null) d.metric.unit?.let { W(tr(it), 13.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1) }
            if (d.trend != Trend.FLAT) Box(Modifier.padding(start = 3.dp).align(Alignment.CenterVertically)) { Glyph(if (d.trend == Trend.UP) Icon.UP else Icon.DOWN, 9.dp, if (d.good == null) Palette.text3 else if (d.good) Palette.recoveryHigh else Palette.heartRate) }
        }
        // Weekly totals have no usual: the old row repeats the total there.
        if (d.metric.trend != null) d.normal?.let { W(tr("Usually %@", it), 12.5, color = Palette.text2, modifier = Modifier.padding(top = 1.dp), lines = 1) }
        if (week.size >= 2) { Spacer(Modifier.weight(1f)); Spark(week, d.metric.tint.now) }
    }

/** Days with no value are left out, in their own place. */
@Composable
internal fun Spark(week: List<WeekPoint>, color: Color) = LeftToRight {
    Canvas(Modifier.padding(top = 10.dp).fillMaxWidth().height(30.dp)) {
        val lo = week.minOf { it.value }; val hi = week.maxOf { it.value }; val side = 5.dp.toPx()
        val at = week.map { Offset(side + (size.width - 2 * side) * (6 - it.back) / 6, if (hi > lo) size.height - side - (size.height - 2 * side) * ((it.value - lo) / (hi - lo)).toFloat() else size.height / 2) }
        at.zipWithNext { a, b -> drawLine(color, a, b, 2.2.dp.toPx(), StrokeCap.Round) }
        drawCircle(color, 4.dp.toPx(), at.last())
    }
}

/** Recovery as a bar for each day with Strain marked across it. */
@Composable
private fun WeekBars(days: List<WeekDay>) = Column(Modifier.fillMaxWidth().tap(onClick = opens("strain")).card(18.dp).padding(16.dp), Arrangement.spacedBy(14.dp)) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Caps(tr("This week"), 12.0, modifier = Modifier.weight(1f), lines = 1)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(9.dp).background(Palette.recoveryHigh.now, CircleShape)); W(tr("Recovery"), 12.5, color = Palette.text2, modifier = Modifier.padding(end = 6.dp), lines = 1)
            Box(Modifier.size(14.dp, 4.dp).background(Palette.activity.now, CircleShape)); W(tr("Strain"), 12.5, color = Palette.text2, lines = 1)
        }
    }
    if (days.all { it.strain == null && it.recovery == null }) return@Column PendingNote(tr("Your week of strain and recovery fills in as you wear the band."))
    LeftToRight { Row { for (d in days) DayBar(d, Modifier.weight(1f)) } }
}

@Composable
private fun DayBar(d: WeekDay, modifier: Modifier) {
    val about = listOfNotNull(d.recovery?.let { tr("Recovery") + " $it%" }, d.strain?.let { tr("Strain") + " " + one(it) }).joinToString(", ")
    val well = Palette.text.now.copy(alpha = 0.06f); val bar = d.recovery?.let { Palette.recovery(it).now.copy(alpha = if (d.today) 1f else 0.8f) }; val blue = Palette.activity.now; val edge = Palette.background.now
    Column(modifier.clearAndSetSemantics { contentDescription = d.name; stateDescription = about }, Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) {
        W(d.recovery?.let { "$it%" } ?: "—", 12.0, FontWeight.Bold, if (d.recovery == null) Palette.text3 else Palette.text, face = Face.NUMBER, lines = 1)
        Canvas(Modifier.size(30.dp, 112.dp).clip(RoundedCornerShape(8.dp))) {
            drawRect(well)
            if (bar != null) { val h = maxOf(8.dp.toPx(), size.height * d.recovery / 100); drawRoundRect(bar, Offset(0f, size.height - h), Size(size.width, h), CornerRadius(8.dp.toPx())) }
            d.strain?.let {
                val y = (size.height * (1 - it / 21).toFloat()).coerceIn(3.5.dp.toPx(), size.height - 3.5.dp.toPx())
                fun mark(w: Dp, h: Dp, c: Color) = drawRoundRect(c, Offset((size.width - w.toPx()) / 2, y - h.toPx() / 2), Size(w.toPx(), h.toPx()), CornerRadius(h.toPx() / 2))
                mark(25.dp, 7.dp, edge); mark(22.dp, 4.dp, blue)
            }
        }
        W(d.strain?.let(::one) ?: " ", 12.0, FontWeight.Bold, Palette.activity, face = Face.NUMBER, lines = 1)
        W(d.name, 11.0, if (d.today) FontWeight.Bold else FontWeight.Normal, if (d.today) Palette.text else Palette.text2, lines = 1, shrinkTo = 0.7)
    }
}
