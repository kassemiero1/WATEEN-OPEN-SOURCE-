package com.wateen.app.profile

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.age.AgeOrb
import com.wateen.app.age.LocalAge
import com.wateen.app.age.OrbLook
import com.wateen.app.design.*
import com.wateen.app.design.monthYear
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.LocalProfile
import com.wateen.shared.age.WateenAge
import com.wateen.shared.health.Bests
import com.wateen.shared.health.TrendMetric
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.cos
import kotlin.math.sin

// ProfileView.swift and ProfileHighlights.swift.

private val barTop = Tone(0xEEF0F2, 0x2B3237)
private val barEnd = Tone(0xEFF1F3, 0x262E33)

@Composable
fun ProfilePage(now: Moment) {
    val a = LocalMedals.current; val me = LocalProfile.current; val choices = LocalChoices.current; val span = LocalAge.current; val go = LocalGo.current; val photo = LocalPhoto.current
    var removing by remember { mutableStateOf(false) }
    InnerPage("Profile", bar = barTop.now, trailing = { Box(Modifier.size(34.dp, 44.dp).tap(tr("Settings")) { go("settings") }, Alignment.Center) { Glyph(Icon.GEAR, 25.dp, Palette.text, 1.5.dp) } }) {
        AvatarButton(me.name, 100.dp, Modifier.padding(top = 4.dp)) { removing = true }
        Row(Modifier.fillMaxWidth().padding(top = 20.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                W(me.name.ifEmpty { tr("You") }, 28.0, FontWeight.SemiBold, lines = 1, shrinkTo = 0.7)
                val place = LocalConfiguration.current.locales[0].let { if (isArabic) it.getDisplayCountry(java.util.Locale("ar")) else it.country }
                W(listOf("${me.age(now)}", place).filter { it.isNotEmpty() }.joinToString(" • "), 14.5, color = Palette.text2)
            }
            Row(Modifier.heightIn(min = 38.dp).tap { go("settings/account") }.background(Tone(0xE8EAED, 0x2B3035).now, RoundedCornerShape(10.dp)).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(Icon.PENCIL, 16.dp, Palette.text); Caps(tr("Edit"), 12.5) }
        }
        a.firstNight?.let { first ->
            Row(Modifier.padding(top = 10.dp).fillMaxWidth().heightIn(min = 36.dp).background(Tone(0xF0F1F3, 0x16191D).now, RoundedCornerShape(8.dp)).padding(start = 12.dp, end = 6.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                WateenMark(16.dp)
                W(tr("Member since"), 14.0, color = Palette.text2, lines = 1); W(monthYear(first, isArabic), 14.0, FontWeight.SemiBold, lines = 1, modifier = Modifier.weight(1f))
                Box(Modifier.heightIn(min = 22.dp).background(Tone(0xE6E9EB, 0x252A2E).now, RoundedCornerShape(5.dp)).padding(horizontal = 8.dp), Alignment.Center) { Caps(tr(a.level.tier), 11.5, Palette.text2, spread = 0.17, lines = 1) }
            }
        }
        Row(Modifier.padding(top = 34.dp).fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(12.dp)) {
            BigTile(tr("Level %lld", a.level.number), tr(if (a.nights == 1) "%lld Recovery" else "%lld Recoveries", a.nights), "levels") { LevelPlate(a.level.number, 24.dp) }
            if (!choices.ageHidden) {
                val r = span?.age
                BigTile(tr("Wateen Age"), if (r == null) tr("%lld more days to unlock your personal Wateen Age.", maxOf(0, WateenAge.MIN_DAYS - (span?.averages?.days ?: 0))) else if (!choices.ageRevealed) tr("Ready to view") else tr("%@ years", decimal(r.age)), "age") {
                    AgeOrb(60.dp, if (r == null) OrbLook.locked else if (!choices.ageRevealed) OrbLook.hidden else OrbLook.of(r.gap))
                }
            }
        }
        Row(Modifier.padding(top = 13.dp).fillMaxWidth().heightIn(min = 50.dp).tap { go("streak") }.card(12.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Caps(tr("Day streak"), 13.0, modifier = Modifier.weight(1f))
            Flame(16.dp, a.streak > 0); W(tr(if (a.streak == 1) "%lld Day" else "%lld Days", a.streak), 16.0); Glyph(Icon.FORWARD, 15.dp, Palette.text2, 1.8.dp, Modifier.padding(start = 6.dp))
        }
        val memory = listOf(hex(0x262746), hex(0x1E2D3D)).let { if (isArabic) it.reversed() else it }
        Row(Modifier.padding(top = 13.dp).fillMaxWidth().heightIn(min = 55.dp).tap { go("memory") }.background(Brush.horizontalGradient(memory), RoundedCornerShape(12.dp)).padding(horizontal = 16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Glyph(Icon.BULB, 23.dp, always(0x7B86FF)); Caps(tr("My memory"), 13.0, always(0xFFFFFF), Modifier.weight(1f)); Glyph(Icon.FORWARD, 15.dp, always(0xFFFFFF, 0.7f), 1.8.dp)
        }
        Row(Modifier.padding(top = 34.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }) { W(tr("Achievements"), 24.0, FontWeight.SemiBold); W(" (${a.unique})", 24.0, FontWeight.SemiBold, Palette.text2) }
            Row(Modifier.heightIn(min = 44.dp).tap { go("achievements") }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Caps(tr("View all"), 12.0); Glyph(Icon.ARROW, 17.dp, Palette.text, 2.dp) }
        }
        // Past the page's edges.
        Box(Modifier.padding(top = 6.dp).bleed()) {
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 10.dp, vertical = 6.dp)) {
                for (b in a.badges.sortedWith(compareBy({ -it.times }, { -it.count })).take(6)) Box(Modifier.width(112.dp), Alignment.TopCenter) { BadgeCell(b, Modifier.tap(badgeTitle(b)) { go("achievement/${b.id}") }) }
            }
        }
        Highlights(now); Summary(now)
    }
    if (removing) Question("Profile picture", null, "Remove photo", true, { removing = false }) { photo?.remove() }
}

@Composable
private fun RowScope.BigTile(title: String, detail: String, page: String, art: @Composable () -> Unit) {
    val go = LocalGo.current
    Column(Modifier.weight(1f).fillMaxHeight().heightIn(min = 205.dp).tap(title) { go(page) }.card().padding(14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Glyph(Icon.FORWARD, 15.dp, Palette.text2, 1.8.dp, Modifier.align(Alignment.End))
        Box(Modifier.padding(top = 2.dp).height(64.dp), Alignment.Center) { art() }
        Caps(title, 13.0, modifier = Modifier.padding(top = 18.dp), align = TextAlign.Center)
        W(detail, 14.5, color = Palette.text2, modifier = Modifier.padding(top = 4.dp), align = TextAlign.Center)
    }
}

private enum class Span(val days: Int, val title: String) { MONTH(30, "1M"), QUARTER(91, "3M"), ALL(3650, "All time") }

@Composable
private fun SpanPicker(picked: Span, pick: (Span) -> Unit) = Row(Modifier.fillMaxWidth().background(Tone(0xE6E9EB, 0x161A1D).now, RoundedCornerShape(11.dp)).padding(4.dp)) {
    for (s in Span.entries) Box(Modifier.weight(1f).height(34.dp).semantics { selected = s == picked }.tap { pick(s) }.background(if (s == picked) Tone(0xFFFFFF, 0x30363B).now else Color.Transparent, RoundedCornerShape(8.dp)), Alignment.Center) {
        Caps(tr(s.title), 11.5, if (s == picked) Palette.text else Palette.text2, lines = 1)
    }
}

private val gold = Tone(0x9C7A2A, 0xC9A859)

/** A wavy seal of twelve scallops with a symbol; highs and lows get an arrow. */
@Composable
private fun Seal(icon: Icon, color: Tone, size: Dp, arrow: Icon? = null) = LeftToRight {
    val c = color.now
    Box(Modifier.size(size).clearAndSetSemantics {}, Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val r = this.size.minDimension / 2
            val p = Path().apply { for (i in 0..240) { val a = i / 240f * 2 * Math.PI.toFloat(); val d = r * 0.95f + r * 0.05f * cos(12 * a); val x = center.x + d * cos(a); val y = center.y + d * sin(a); if (i == 0) moveTo(x, y) else lineTo(x, y) }; close() }
            drawPath(p, Brush.verticalGradient(listOf(c.copy(alpha = 0.95f), c.copy(alpha = 0.55f))), style = Stroke(maxOf(1.dp.toPx(), r * 0.09f)))
        }
        Glyph(icon, size * if (arrow == null) 0.5f else 0.44f, color, 1.4.dp, if (arrow == null) Modifier else Modifier.offset(size * -0.07f, size * -0.03f))
        if (arrow != null) Glyph(Icon.ARROW, size * 0.3f, color, 1.4.dp, Modifier.offset(size * 0.19f, size * 0.06f).graphicsLayer { rotationZ = if (arrow == Icon.UP) -90f else 90f })
    }
}

@Composable
private fun SmallHead(title: String, modifier: Modifier) = Row(modifier.fillMaxWidth().semantics { heading() }, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Caps(tr(title), 11.5, Palette.text2, lines = 1); Box(Modifier.weight(1f).height(1.dp).background(Palette.separator.now)) }

/** Best sleep, peak recovery, most strain, then streaks and notable numbers. */
@Composable
private fun Highlights(now: Moment) {
    var span by remember { mutableStateOf(Span.ALL) }
    val trends = LocalTrends.current; val mine = LocalActivities.current
    val s by produceState<Bests?>(null, span, trends) {
        val cal = Cal(); val from = cal.startOfDay(now, -(span.days - 1))
        val top = (mine.log.all.filter { it.start >= from }.map { it.maxHR } + mine.manual.all.filter { it.start >= from }.mapNotNull { it.maxHR }).maxOrNull()
        val all = Bests.metrics.associateWith { trends.series(it, span.days, now) }
        value = Bests.of(top, cal) { all.getValue(it) }
    }
    W(tr("Data Highlights"), 20.5, FontWeight.SemiBold, modifier = Modifier.padding(top = 34.dp).semantics { heading() })
    Column(Modifier.padding(top = 16.dp).fillMaxWidth().card(14.dp).padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        SpanPicker(span) { span = it }
        val b = s
        if (b == null || b.empty) return@Column W(if (b == null) "" else tr("Your bests and lows appear after a few days with the band."), 15.0, color = Palette.text2, modifier = Modifier.padding(vertical = 30.dp), align = TextAlign.Center)
        Row(Modifier.padding(top = 26.dp).fillMaxWidth()) {
            Best(b.sleep?.let { it / 100 }, Palette.sleep, b.sleep?.let(::percent), "Best Sleep")
            Best(b.recovery?.let { it / 100 }, b.recovery?.let { Palette.recovery(Math.round(it).toInt()) } ?: Palette.recoveryHigh, b.recovery?.let(::percent), "Peak Recovery")
            Best(b.strain?.let { it / 21 }, Palette.activity, b.strain?.let { decimal(it) }, "Max Strain")
        }
        SmallHead("Streaks", Modifier.padding(top = 30.dp))
        Row(Modifier.padding(top = 18.dp).fillMaxWidth()) {
            Run(b.sleepStreak, "70%+ Sleep", Icon.MOON_LINE, Palette.sleep); Run(b.greenStreak, "Green Recovery", Icon.MEDITATE, Palette.recoveryHigh); Run(b.strainStreak, "10+ Strain", Icon.LIFTING, Palette.activity)
        }
        SmallHead("Notable stats", Modifier.padding(top = 30.dp))
        val bpm = tr("bpm"); val ms = tr("ms")
        Column(Modifier.padding(top = 6.dp)) {
            Notable("Lowest RHR", Icon.HEART_LINE, Icon.DOWN, b.lowestRHR, bpm); Notable("Highest RHR", Icon.HEART_LINE, Icon.UP, b.highestRHR, bpm)
            Notable("Lowest HRV", Icon.WAVEFORM, Icon.DOWN, b.lowestHRV, ms); Notable("Highest HRV", Icon.WAVEFORM, Icon.UP, b.highestHRV, ms)
            Notable("Max Heart Rate", Icon.HEART_LINE, Icon.UP, b.maxHR, bpm); Notable("Longest Sleep", Icon.MOON_LINE, null, b.longestSleep, tr("hr"), hours = true)
            Notable("Lowest Recovery", Icon.MEDITATE, null, b.lowestRecovery, "%", last = true)
        }
    }
}

@Composable
private fun RowScope.Best(share: Double?, color: Tone, value: String?, label: String) = Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
    Dial(share, color, 70.dp, 3.5.dp) { W(value ?: "–", 19.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }
    W(tr(label), 14.5, align = TextAlign.Center)
}

@Composable
private fun RowScope.Run(days: Int, label: String, icon: Icon, color: Tone) = Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
    Seal(icon, color, 34.dp)
    W(tr(if (days == 1) "%lld Day" else "%lld Days", days), 17.0, FontWeight.Medium, modifier = Modifier.padding(top = 4.dp)); W(tr(label), 13.0, color = Palette.text2, align = TextAlign.Center)
}

@Composable
private fun Notable(label: String, icon: Icon, arrow: Icon?, value: Double?, unit: String, hours: Boolean = false, last: Boolean = false) = Column(Modifier.semantics(mergeDescendants = true) {}) {
    Row(Modifier.fillMaxWidth().heightIn(min = 68.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Seal(icon, gold, 30.dp, arrow)
        W(tr(label), 15.0, FontWeight.Medium, modifier = Modifier.weight(1f))
        if (value == null) W("–", 22.0, FontWeight.SemiBold, Palette.text3, face = Face.NUMBER)
        else Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { W(if (hours) clock(value * 60) else decimal(value, 0), 22.0, FontWeight.SemiBold, face = Face.NUMBER, modifier = Modifier.alignByBaseline()); W(unit, 13.0, color = Palette.text2, modifier = Modifier.alignByBaseline()) }
    }
    if (!last) Box(Modifier.fillMaxWidth().height(1.dp).background(Palette.separator.now))
}

private class Kind(val name: String, val symbol: String?, val count: Int, val strain: Double?)

/** How many activities, and each kind with its average strain and a bar against the most common one. */
@Composable
private fun Summary(now: Moment) {
    var span by remember { mutableStateOf(Span.ALL) }
    val mine = LocalActivities.current; val types = activityTypes()
    val found = mine.log.all; val named = mine.names.all; val added = mine.manual.all
    val rows = remember(span, found, named, added) {
        val from = Cal().startOfDay(now, -(span.days - 1))
        val all = found.filter { it.start >= from }.map { e ->
            val n = named.firstOrNull { it.minute == (e.start.t / 60).toLong() }
            Triple(n?.name ?: types.firstOrNull { it.id == n?.type }?.name ?: "Activity", "figure.walk", e.strain as Double?)
        } + added.filter { it.start >= from }.map { m -> val t = types.firstOrNull { it.id == m.type }; Triple(t?.name ?: m.name, t?.symbol ?: "figure.walk", m.strain) }
        all.groupBy { it.first }.map { (name, g) -> Kind(name, g[0].second, g.size, g.mapNotNull { it.third }.takeIf { it.isNotEmpty() }?.average()) }.sortedWith(compareBy({ -it.count }, { it.name }))
    }
    W(tr("Activity Summary"), 20.5, FontWeight.SemiBold, modifier = Modifier.padding(top = 40.dp).semantics { heading() })
    Column(Modifier.padding(top = 16.dp).fillMaxWidth().card(14.dp).padding(16.dp)) {
        SpanPicker(span) { span = it }
        W(grouped(rows.sumOf { it.count }.toDouble()) + "x", 30.0, FontWeight.Bold, face = Face.NUMBER, modifier = Modifier.padding(top = 26.dp))
        Caps(tr("Total activities"), 11.5, Palette.text2)
        if (rows.isEmpty()) return@Column W(tr("Activities the band finds, and ones you log, are counted here."), 15.0, color = Palette.text2, modifier = Modifier.padding(top = 18.dp))
        Row(Modifier.fillMaxWidth().padding(top = 30.dp), Arrangement.SpaceBetween) { Caps(tr("Activity | Avg. strain"), 11.5, Palette.text2); Caps(tr("Total"), 11.5, Palette.text2) }
        rows.forEachIndexed { i, r ->
            Column(Modifier.padding(vertical = 18.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(14.dp)) {
                Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                    Box(Modifier.width(22.dp), Alignment.Center) { Glyph(iconOf(r.symbol), 21.dp) }
                    Caps(tr(r.name), 12.5); r.strain?.let { W(decimal(it), 14.0, color = Palette.text2, face = Face.NUMBER) }
                    Spacer(Modifier.weight(1f))
                    W(grouped(r.count.toDouble()) + "x", 20.0, FontWeight.SemiBold, Palette.activity, face = Face.NUMBER)
                }
                val share = r.count.toFloat() / rows[0].count; val fill = Palette.activity.now; val dash = Tone(0xD5D9DC, 0x3A4045).now
                Canvas(Modifier.fillMaxWidth().height(7.dp)) {
                    val rtl = layoutDirection == androidx.compose.ui.unit.LayoutDirection.Rtl
                    drawLine(dash, Offset(0f, center.y), Offset(size.width, center.y), 6.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 3.dp.toPx())))
                    val w = maxOf(12.dp.toPx(), size.width * share)
                    drawRoundRect(fill, Offset(if (rtl) size.width - w else 0f, 0f), Size(w, size.height), CornerRadius(size.height / 2))
                }
            }
            if (i < rows.lastIndex) Box(Modifier.fillMaxWidth().height(1.dp).background(Palette.separator.now))
        }
    }
}
