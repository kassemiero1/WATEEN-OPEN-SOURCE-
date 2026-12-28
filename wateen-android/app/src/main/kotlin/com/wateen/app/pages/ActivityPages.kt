package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.home.Turning
import com.wateen.app.settings.*
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import kotlin.math.abs

// ActivityDetailView.swift, WorkoutTypeGuess.swift, ActivityTypes.swift, ActivityViews.swift, LiveWorkout.swift (WorkoutDetailView).

/** Today's detected activities, then the ones you added. */
@Composable
fun ActivitiesCard(workouts: List<DetectedWorkout>, now: Moment) = Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(10.dp)) {
    val go = LocalGo.current
    val mine = LocalActivities.current
    val cal = remember { Cal() }
    val added = mine.manual.all.filter { cal.sameDay(it.start, now) }
    var held by remember { mutableStateOf<Any?>(null) }
    var naming by remember { mutableStateOf<DetectedWorkout?>(null) }
    var adding by remember { mutableStateOf(false) }
    if (workouts.isEmpty() && added.isEmpty()) PendingNote(tr("Workouts are detected from heart rate and movement. You can name them, or add one yourself."))
    for (w in workouts) ActivityLine(activityTitle(w), tr("%@ · %@ · avg %@", timeText(w.start, isArabic), lasting(w.minutes), bpm(w.avgHR)), decimal(w.strain), activityIcon(w), { held = w }) { go("activity/${w.start.t}") }
    for (m in added) ActivityLine(tr(m.name), tr(if (m.hr != null) "%@ · %@ · recorded live" else "%@ · %@ · added by you", timeText(m.start, isArabic), lasting(m.minutes)), m.strain?.let { decimal(it) },
        activityType(m.type)?.let { iconOf(it.symbol) } ?: Icon.PLUS, { held = m }) { go("workout/${m.id}") }
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
        Wide(Modifier.weight(1f)) { PrimaryButton("Start workout") { go("live") } }
        Wide(Modifier.weight(1f)) { SecondaryButton("Add activity") { adding = true } }
    }
    when (val h = held) {
        is DetectedWorkout -> FullSheet { Sheet({ held = null }) { MenuLine("Rename", Icon.PENCIL) { held = null; naming = h } } }
        is ManualActivity -> FullSheet { Sheet({ held = null }) { MenuLine("Delete", Icon.TRASH, Palette.alert) { held = null; mine.manual.change { all -> all.filter { it.id != h.id } } } } }
    }
    naming?.let { w ->
        val before = activityTitle(w)
        var text by remember(w) { mutableStateOf(before) }
        FullSheet { Question("Name this workout", null, "Save", false, { naming = null }, { Field(text, "e.g. Padel", Modifier.fillMaxWidth().background(settingsFill.now, RoundedCornerShape(10.dp)).padding(12.dp)) { text = it } }) { if (text.isNotBlank()) mine.rename(w, text.trim()); naming = null } }
    }
    if (adding) AddActivity({ mine.manual.change { all -> all + it } }) { adding = false }
}

/** One choice of a small menu. */
@Composable
fun MenuLine(title: String, icon: Icon, color: Tone = Palette.text, tap: () -> Unit) =
    Row(Modifier.fillMaxWidth().tap(onClick = tap).heightIn(min = 54.dp).padding(vertical = 8.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) { Glyph(icon, 19.dp, color, 1.8.dp); W(tr(title), 17.0, color = color) }

@Composable
private fun ActivityLine(title: String, detail: String, strain: String?, icon: Icon, hold: () -> Unit, open: () -> Unit) =
    Row(Modifier.fillMaxWidth().tap(title, hold = hold, onClick = open).padding(vertical = 4.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        IconTile(icon, Palette.activity)
        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(title, 15.0, FontWeight.SemiBold); W(detail, 12.0, color = Palette.text2) }
        if (strain != null) Column(horizontalAlignment = Alignment.End) { W(strain, 20.0, FontWeight.Bold, face = Face.NUMBER, lines = 1); W(tr("strain"), 11.0, color = Palette.text2, lines = 1) }
    }

// One detected activity

/** What the page works out from the band's records. Zones 0-5, 0 below zone 1. */
data class ActivityStats(val heart: List<HeartPoint> = emptyList(), val zoneSeconds: List<Double> = List(6) { 0.0 }, val kcal: Double? = null, val month: List<LoggedActivity> = emptyList(), val loaded: Boolean = false) {
    val total get() = zoneSeconds.sum()
    companion object {
        fun of(w: DetectedWorkout, epochs: List<Epoch>, zones: HeartZones, model: BurnModel, month: List<LoggedActivity>): ActivityStats {
            val e = epochs.filter { it.bpm != null && it.start >= w.start && it.start < w.end }
            val seconds = DoubleArray(6)
            for (x in e) seconds[(zones.zone(x.bpm!!) ?: -1) + 1] += Epoch.LENGTH
            return ActivityStats(e.map { HeartPoint(it.start, it.bpm!!) }, seconds.toList(), kcalOf(w, epochs, model), month, true)
        }
    }
}
fun logged(w: DetectedWorkout, epochs: List<Epoch>, zones: HeartZones, model: BurnModel): LoggedActivity = ActivityStats.of(w, epochs, zones, model, emptyList()).let { s ->
    LoggedActivity(w.start, w.minutes, w.strain, s.kcal ?: 0.0, w.avgHR, w.maxHR, if (s.total > 0) s.zoneSeconds.map { it / s.total } else null)
}

@Composable
fun ActivityPage(w: DetectedWorkout, zones: HeartZones, stats: ActivityStats, now: Moment) {
    val go = LocalGo.current
    val mine = LocalActivities.current
    var naming by remember { mutableStateOf(false) }
    val cal = remember { Cal() }
    val blue = Palette.activity
    val day = if (cal.sameDay(w.start, now)) tr("Today") else if (cal.sameDay(w.start, cal.addingDays(now, -1))) tr("Yesterday") else dayTitle(w.start, isArabic)
    InnerPage("", trailing = { Box(Modifier.size(44.dp).tap(tr("Change activity type")) { naming = true }, Alignment.Center) { Glyph(Icon.MORE, 19.dp, Palette.text, 3.dp) } }, titleView = {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Glyph(activityIcon(w), 26.dp, Palette.text, 1.8.dp)
            Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Caps(activityTitle(w), 13.0, lines = 1, shrinkTo = 0.7)
                W(tr("%@ %@ to %@", day, timeText(w.start, isArabic), timeText(w.end, isArabic)), 12.5, color = Palette.text2, lines = 1, shrinkTo = 0.8)
            }
        }
    }) {
        if (mine.nameOf(w)?.type == null) Row(Modifier.padding(top = 4.dp).tap(tr("Name this activity")) { naming = true }.border(1.dp, Palette.text3.now, CircleShape).height(24.dp).padding(horizontal = 10.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
            Glyph(Icon.SPARKLES, 13.dp, Palette.text2, 1.6.dp); W(tr("Auto-detected"), 12.5, FontWeight.Medium, Palette.text2, lines = 1)
        }
        val m = stats.month
        fun usual(f: (LoggedActivity) -> Double) = Stats.mean(m.map(f))
        Row(Modifier.padding(top = 14.dp), Arrangement.spacedBy(8.dp)) {
            W(decimal(w.strain), 44.0, FontWeight.Bold, blue, Modifier.alignByBaseline(), Face.NUMBER, lines = 1)
            usual { it.strain }?.let { Box(Modifier.alignByBaseline()) { AverageChip(decimal(it), w.strain >= it) } }
        }
        Caps(tr("Activity strain"), 12.0, Palette.text2, Modifier.padding(top = 2.dp))
        Box(Modifier.padding(top = 22.dp).fillMaxWidth().height(210.dp)) { HeartLine(w, stats) }
        Zones(w, zones, stats)
        W(tr("Zones come from your resting and max heart rate.") + " " + tr("View HR settings"), 13.0, color = Palette.text2, modifier = Modifier.padding(top = 12.dp).tap { go("heartZones") })
        Row(Modifier.padding(top = 30.dp, bottom = 12.dp).fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) { Caps(tr("Key statistics"), 12.0); Caps(tr("Vs. 30 day average"), 11.0, Palette.text2) }
        Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(10.dp)) {
            val cals = tr("cals"); val beats = tr("bpm")
            @Composable fun stat(icon: Icon, name: String, v: Double?, unit: String, avg: Double?) = Column(Modifier.width(150.dp).semantics(mergeDescendants = true) {}.card(10.dp).padding(14.dp), Arrangement.spacedBy(10.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { Glyph(icon, 15.dp, Palette.text2, 1.6.dp); Caps(tr(name), 10.5, Palette.text2, lines = 1) }
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { W(v?.let(::grouped) ?: "—", 30.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1); W(unit, 14.0, color = Palette.text2, modifier = Modifier.alignByBaseline(), lines = 1) }
                if (avg != null && v != null) AverageChip(grouped(avg) + " " + unit, v >= avg) else W(tr("No average yet"), 11.0, color = Palette.text3)
            }
            stat(Icon.FLAME_LINE, "Calories", stats.kcal, cals, usual { it.kcal })
            stat(Icon.HEART_LINE, "Avg HR", w.avgHR, beats, usual { it.avgHR })
            stat(Icon.HEART, "Max HR", w.maxHR, beats, usual { it.maxHR })
        }
        Spacer(Modifier.height(24.dp))
        Claimed(Claim.ESTIMATE, tr("Strain and calories are estimated from your heart rate."), 12.0, Palette.text3)
    }
    if (naming) ConfirmSheet(w) { naming = false }
}

@Composable
private fun AverageChip(text: String, up: Boolean) {
    val about = tr(if (up) "Above your 30-day average of %@" else "Below your 30-day average of %@", text)
    Row(Modifier.clearAndSetSemantics { contentDescription = about }.background(Tone(0xE2E5E8, 0x3A3F43).now, RoundedCornerShape(4.dp)).height(18.dp).padding(horizontal = 6.dp), Arrangement.spacedBy(3.dp), Alignment.CenterVertically) {
        Glyph(if (up) Icon.UP else Icon.DOWN, 7.dp, Palette.text); W(text, 11.0, FontWeight.SemiBold, lines = 1)
    }
}

@Composable
private fun HeartLine(w: DetectedWorkout, s: ActivityStats) = LeftToRight {
    val pts = s.heart
    val lo = maxOf(30.0, (pts.minOfOrNull { it.bpm } ?: 100.0) - 10); val hi = (pts.maxOfOrNull { it.bpm } ?: 154.0) + 6
    val blue = Palette.activity.now; val grid = Palette.text3.now.copy(alpha = 0.25f)
    val about = tr("Heart rate") + ", " + tr("Average %@, peak %@", bpm(w.avgHR), bpm(w.maxHR))
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().semantics { contentDescription = about }) {
            val h = maxHeight; val wide = maxWidth - 28.dp
            fun x(t: Moment) = 28.dp + wide * (t.since(w.start) / maxOf(1.0, w.end.since(w.start))).toFloat()
            fun y(v: Double) = h * (1 - (v - lo) / (hi - lo)).toFloat()
            val step = if (hi - lo > 80) 40 else 20
            val marks = generateSequence((kotlin.math.ceil(lo / step) * step).toInt()) { it + step }.takeWhile { it <= hi }.toList()
            Canvas(Modifier.matchParentSize()) {
                for (m in marks) drawLine(grid, Offset(28.dp.toPx(), y(m.toDouble()).toPx()), Offset(size.width, y(m.toDouble()).toPx()), 0.6.dp.toPx())
                val line = Path(); pts.forEachIndexed { i, p -> if (i == 0) line.moveTo(x(p.time).toPx(), y(p.bpm).toPx()) else line.lineTo(x(p.time).toPx(), y(p.bpm).toPx()) }
                drawPath(line, blue, style = Stroke(1.6.dp.toPx(), join = StrokeJoin.Round))
            }
            for (m in marks) At(10.dp, y(m.toDouble())) { W("$m", 10.5, color = Palette.text2, face = Face.NUMBER, lines = 1) }
            if (!s.loaded) Box(Modifier.matchParentSize(), Alignment.Center) { Turning { Glyph(Icon.SYNC, 22.dp, Palette.text2) } }
            Scrub(pts.map { x(it.time) to y(it.bpm) }, h, color = { blue }, ticks = false) { Reading(bpm(pts[it].bpm), timeText(pts[it].time, isArabic)) }
        }
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { W(timeText(w.start, isArabic), 12.0, FontWeight.SemiBold, lines = 1); W(timeText(w.end, isArabic), 12.0, FontWeight.SemiBold, lines = 1) }
    }
}

private val below = Tone(0x9AA0A5, 0x6B7075)

@Composable
private fun Zones(w: DetectedWorkout, z: HeartZones, s: ActivityStats) = Column(Modifier.padding(top = 26.dp), Arrangement.spacedBy(10.dp)) {
    val dash = Palette.text3.now
    Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Canvas(Modifier.size(12.dp)) { drawRoundRect(dash, cornerRadius = CornerRadius(2.dp.toPx()), style = Stroke(1.dp.toPx(), pathEffect = dashes(2.dp.toPx(), 2.dp.toPx()))) }
        Caps(tr("Typical range"), 11.0, Palette.text2, Modifier.weight(1f), lines = 1); Caps(tr("Duration"), 11.0, Palette.text2, lines = 1); W(clockSeconds(w.minutes * 60), 14.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
    }
    val before = s.month.mapNotNull { it.zoneShare }.filter { it.size == 6 }
    for (i in 5 downTo 0) {
        val seconds = s.zoneSeconds[i]
        val share = if (s.total > 0) seconds / s.total else 0.0
        val typical = if (before.size >= 3) before.map { it[i] }.sorted().let { (Stats.percentile(it, 25.0) ?: 0.0)..(Stats.percentile(it, 75.0) ?: 0.0) } else null
        val color = if (i == 0) below.now else zoneTints[i - 1]
        val range = when (i) { 0 -> "<${z.lowerBounds[0].toInt()}"; 5 -> "${z.lowerBounds[4].toInt()}+"; else -> "${z.lowerBounds[i - 1].toInt()}-${z.upperBounds[i - 1].toInt()}" }
        val faded = if (seconds == 0.0) 0.55f else 1f
        Column(Modifier.graphicsAlpha(faded).semantics(mergeDescendants = true) {}.card(10.dp).padding(12.dp), Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Caps(tr("Zone %lld", i), 11.0, lines = 1); W(range + " " + tr("bpm").uppercase(), 11.0, FontWeight.SemiBold, Palette.text2, face = Face.NUMBER, lines = 1)
                W(percent(share * 100), 11.0, FontWeight.SemiBold, tint = if (i == 0) Palette.text.now else color, face = Face.NUMBER, modifier = Modifier.weight(1f), lines = 1)
                val t = seconds.roundedInt()
                LeftToRight { Row { W(clock((t / 60).toDouble()), 15.0, FontWeight.Bold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1); W(":%02d".format(java.util.Locale.ROOT, t % 60), 11.0, FontWeight.SemiBold, modifier = Modifier.alignByBaseline(), face = Face.NUMBER, lines = 1) } }
            }
            val ink = Palette.text3.now; val edge = Palette.text2.now
            LeftToRight {
                Canvas(Modifier.fillMaxWidth().height(14.dp)) {
                    val r = CornerRadius(3.dp.toPx())
                    hatch(ink, r.x, 5.dp.toPx(), 1.dp.toPx(), 0.35f)
                    typical?.let { drawRoundRect(edge, Offset(size.width * it.start.toFloat(), 0f), Size(maxOf(4.dp.toPx(), size.width * (it.endInclusive - it.start).toFloat()), size.height), r, Stroke(1.dp.toPx(), pathEffect = dashes(2.dp.toPx(), 2.dp.toPx()))) }
                    if (share > 0) drawRoundRect(color, size = Size(maxOf(4.dp.toPx(), size.width * share.toFloat()), size.height), cornerRadius = r)
                }
            }
        }
    }
}

/** "Was this a run?" */
@Composable
private fun ConfirmSheet(w: DetectedWorkout, close: () -> Unit) {
    val mine = LocalActivities.current
    val id = mine.typeId(w); val unknown = id == "other"
    val name = tr(activityType(id)?.name ?: "Activity")
    var picking by remember { mutableStateOf(false) }
    if (picking) return TypePicker(id, { picking = false }) { mine.confirm(w, it); close() }
    TallSheet(close, 0.6f) {
        Row(Modifier.padding(top = 10.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
            Box(Modifier.size(52.dp).background(Palette.activity.now.copy(alpha = 0.15f), CircleShape), Alignment.Center) { Glyph(activityIcon(w), 28.dp, Palette.activity, 1.8.dp) }
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) { Caps(tr("AUTO-DETECTED"), 11.0, Palette.text2); W(if (unknown) tr("What was this activity?") else tr("Was this %@?", name), 20.0, FontWeight.SemiBold) }
        }
        W(tr("%@ to %@ · %@ · avg %@ · strain %@", timeText(w.start, isArabic), timeText(w.end, isArabic), lasting(w.minutes), bpm(w.avgHR), decimal(w.strain)), 15.0, color = Palette.text2, modifier = Modifier.padding(vertical = 18.dp))
        W(tr(if (unknown) "Your steps don't show what this was. Pick the type so the right name stays on your history." else "Wateen names a walk or a run from your steps per minute. Confirming keeps the right name on your history."), 13.0, color = Palette.text3)
        Column(Modifier.padding(top = 26.dp), Arrangement.spacedBy(12.dp)) {
            if (unknown) SolidButton("Choose the type") { picking = true }
            else { SolidButton(tr("Yes, %@", name)) { mine.confirm(w, id); close() }; WellButton("Choose another type") { picking = true } }
        }
    }
}

/** White, the main choice of a sheet. */
@Composable
fun SolidButton(title: String, enabled: Boolean = true, tap: () -> Unit) = Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).tap(enabled = enabled, onClick = tap).background(if (enabled) Palette.ink.now else settingsFill.now, CircleShape).padding(horizontal = 16.dp), Alignment.Center) { Caps(tr(title), 14.0, if (enabled) Palette.onInk else Palette.text3) }
/** A quieter key in a soft fill. */
@Composable
fun WellButton(title: String, tap: () -> Unit) = Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).tap(onClick = tap).background(settingsFill.now, CircleShape).padding(horizontal = 16.dp), Alignment.Center) { Caps(tr(title), 13.0) }

private val recoveryKinds = setOf("breathwork", "stretch", "mobility", "meditation", "sauna", "coldplunge", "coldshower", "massage", "hotbath", "physio")
private fun ActivityType.kind() = if (id == "nap") "Sleep" else if (id in recoveryKinds) "Recovery" else "Strain"

/** Select activity: a search field, tabs, and caps rows from A to Z. Covers the page. */
@Composable
fun TypePicker(picked: String?, close: () -> Unit, pick: (String) -> Unit) = FixedSheet(close, 1f) {
    var search by remember { mutableStateOf("") }
    var kind by remember { mutableStateOf<String?>(null) }
    val words = LocalWords.current
    val order = remember(words) { java.text.Collator.getInstance(java.util.Locale.forLanguageTag(if (words.arabic) "ar" else "en")) }
    val found = activityTypes().filter { (kind == null || it.kind() == kind) && (search.isBlank() || words.tr(it.name).contains(search.trim(), true) || it.name.contains(search.trim(), true)) }.sortedWith { a, b -> order.compare(words.tr(a.name), words.tr(b.name)) }
    Box(Modifier.belowStatusBar().fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) { BarButton(Icon.BACK, tr("Back"), tap = close); Box(Modifier.align(Alignment.Center)) { Caps(tr("Select activity"), 15.0, lines = 1) } }
    Column(Modifier.padding(horizontal = 20.dp).padding(top = 12.dp, bottom = 18.dp), Arrangement.spacedBy(18.dp)) {
        val shape = RoundedCornerShape(14.dp)
        Row(Modifier.fillMaxWidth().background(Color.Black.copy(alpha = if (LocalDark.current) 0.25f else 0.05f), shape).border(1.dp, Palette.text.now.copy(alpha = 0.12f), shape).heightIn(min = 54.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Glyph(Icon.SEARCH, 20.dp, Palette.text2, 1.8.dp); Field(search, "Search for activities", Modifier.weight(1f)) { search = it }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(30.dp)) {
            for (k in listOf(null, "Strain", "Recovery", "Sleep")) Column(Modifier.width(IntrinsicSize.Max).semantics { selected = k == kind }.tap { kind = k }, Arrangement.spacedBy(8.dp)) {
                Caps(tr(k ?: "All"), 13.0, if (k == kind) Palette.text else Palette.text2, lines = 1); Box(Modifier.fillMaxWidth().height(3.dp).background(if (k == kind) Palette.text.now else Color.Transparent))
            }
        }
        SectionLine(kind ?: "All A-Z", 12.0)
        if (found.isEmpty()) W(tr("No activity by that name."), 16.0, color = Palette.text2)
    }
    LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 40.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        items(found, { it.id }) { t ->
            Row(Modifier.fillMaxWidth().semantics { selected = t.id == picked }.tap { pick(t.id) }.background(settingsFill.now, RoundedCornerShape(14.dp)).heightIn(min = 64.dp).padding(horizontal = 20.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) {
                Box(Modifier.width(34.dp), Alignment.Center) { Glyph(iconOf(t.symbol), 27.dp, Palette.text2, 1.6.dp) }
                Caps(tr(t.name), 14.0, modifier = Modifier.weight(1f)); if (t.id == picked) Glyph(Icon.CHECK, 15.dp, Palette.recoveryHigh, 2.8.dp)
            }
        }
    }
}

/** Caps, then a thin line to the edge. */
@Composable
fun SectionLine(title: String, size: Double = 13.0) = Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) { Caps(tr(title), size, Palette.text2, Modifier.semantics { heading() }, lines = 1); Box(Modifier.weight(1f).height(1.dp).background(Palette.separator.now)) }

val wearPlaces = listOf(Triple("wrist", "Wrist", "Fine for most activities. Grip-heavy sessions (weights, padel) can disturb wrist heart rate."), Triple("bicep", "Upper arm", "Usually steadier during weights and racket sports."), Triple("other", "Other (body garment)", "Chest or waist garments read well too."))

/** Strain of a past stretch from the band's saved seconds; null without enough. Slow. */
val LocalPastStrain = staticCompositionLocalOf<suspend (Moment, Double) -> Double?> { { _, _ -> null } }

private val hint = Tone(0x2F6FA8, 0x6FA8DC)

@Composable
fun AddActivity(save: (ManualActivity) -> Unit, close: () -> Unit) = FullSheet {
    var name by remember { mutableStateOf("") }
    var type by remember { mutableStateOf<String?>(null) }
    var wear by remember { mutableStateOf("wrist") }
    var start by remember { mutableStateOf(Moment.now() - 3600.0) }
    var minutes by remember { mutableDoubleStateOf(60.0) }
    var picking by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf<ManualActivity?>(null) }
    val strain = LocalPastStrain.current
    val chosen = activityType(type)
    val title = name.trim().ifEmpty { chosen?.let { tr(it.name) } ?: "" }
    LaunchedEffect(saving) { saving?.let { save(it.copy(strain = strain(it.start, it.minutes))); close() } }
    FixedSheet(close) {
        Box(Modifier.padding(top = 14.dp).fillMaxWidth().height(44.dp).padding(horizontal = 16.dp)) { BarButton(Icon.CLOSE, tr("Close"), tap = close); Box(Modifier.align(Alignment.Center)) { Caps(tr("Add activity"), 15.0, lines = 1) } }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(top = 12.dp, bottom = 24.dp), Arrangement.spacedBy(22.dp)) {
            val shape = RoundedCornerShape(14.dp)
            Row(Modifier.fillMaxWidth().background(hint.now.copy(alpha = 0.14f), shape).padding(18.dp), Arrangement.spacedBy(14.dp)) { Glyph(Icon.ECG_CARD, 23.dp, hint, 1.7.dp); W(tr("Wateen works out this activity's Strain from your band's heart rate for that time."), 15.0, color = hint) }
            Row(Modifier.fillMaxWidth().tap { picking = true }.background(settingsFill.now, shape).heightIn(min = 64.dp).padding(horizontal = 20.dp), Arrangement.spacedBy(18.dp), Alignment.CenterVertically) {
                Box(Modifier.width(34.dp), Alignment.Center) { Glyph(iconOf(chosen?.symbol), 27.dp, Palette.text2, 1.6.dp) }; Caps(tr(chosen?.name ?: "Select activity"), 14.0, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 15.dp, Palette.text, 2.2.dp)
            }
            FieldRow("Name (optional)", name) { name = it }
            SectionLine("Time")
            Column(Modifier.padding(horizontal = 4.dp), Arrangement.spacedBy(14.dp)) {
                DateTimeField("Start time", start, 60) { start = if (it > Moment.now()) Moment.now() else it }
                // Kept 5 minutes to 5 hours after the start.
                DateTimeField("End time", start + minutes * 60, 60) { minutes = (it.since(start) / 60).rounded().coerceIn(5.0, 300.0) }
                W(lasting(minutes), 14.0, color = Palette.text2, modifier = Modifier.align(Alignment.End), lines = 1)
            }
            SectionLine("Location")
            Column(Modifier.padding(horizontal = 4.dp), Arrangement.spacedBy(12.dp)) {
                W(tr("Where did you wear your band?"), 17.0)
                MenuRow("Band worn on", wear, wearPlaces.map { it.first to it.second }) { wear = it }
                SettingsNote(wearPlaces.first { it.first == wear }.third)
            }
        }
        Box(Modifier.padding(horizontal = 24.dp).padding(bottom = 8.dp)) { SolidButton("Save", title.isNotEmpty() && saving == null) { saving = ManualActivity(title, start, minutes, type, wear) } }
        Spacer(Modifier.aboveNavigation())
    }
    if (picking) TypePicker(type, { picking = false }) { type = it; picking = false }
}

/** A day and time in a pill; tapping opens wheels for the last [days] days. */
@Composable
fun DateTimeField(title: String, at: Moment, days: Int, change: (Moment) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val cal = remember { Cal() }
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        W(tr(title), 17.0, modifier = Modifier.weight(1f))
        Box(Modifier.tap(tr(title)) { open = true }.background(Palette.raised.now, CircleShape).padding(horizontal = 12.dp, vertical = 7.dp)) { W(dayMonth(at, isArabic) + (if (isArabic) "، " else ", ") + timeText(at, isArabic), 16.0, lines = 1) }
    }
    if (open) DateTimeSheet(title, at, days, change) { open = false }
}

@Composable
fun DateTimeSheet(title: String, at: Moment, days: Int, change: (Moment) -> Unit, close: () -> Unit) = FullSheet { Sheet(close) {
    val cal = remember { Cal() }
    Column(Modifier.fillMaxWidth().padding(bottom = 12.dp)) {
        SheetTitle(title, close)
        val today = cal.startOfDay(Moment.now())
        val list = remember { (days - 1 downTo 0).map { cal.startOfDay(today, -it) } }
        val latest by rememberUpdatedState(at)
        fun put(day: Moment, minutes: Int) = change(cal.startOfDay(day) + minutes * 60.0)
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            val arabic = isArabic
            Wheel(list.map { dayTitle(it, arabic) }, list.indexOfFirst { cal.sameDay(it, at) }.coerceAtLeast(0), Modifier.weight(1f)) { put(list[it], cal.minuteOfDay(latest)) }
            Box(Modifier.weight(1.2f)) { TimeWheels(cal.minuteOfDay(at)) { put(latest, it) } }
        }
    }
} }

// An activity you recorded or added

@Composable
fun WorkoutPage(m: ManualActivity, kcal: Double?) = InnerPage(m.name) {
    val inner = Arrangement.spacedBy(22.dp)
    Column(Modifier.padding(top = 16.dp), inner) {
        W(tr("%@ · %@", dateTimeText(m.start, isArabic), lasting(m.minutes)), 13.0, FontWeight.SemiBold, Palette.text2)
        Tiles(m.strain?.let { decimal(it) } to "Strain", m.avgHR?.let { bpm(it) } to "Avg HR", m.maxHR?.let { bpm(it) } to "Max HR")
        Tiles((m.kcal ?: kcal)?.let { grouped(it) + " " + tr("kcal") } to "Calories", m.distanceKm?.let { tr("%@ km", decimal(it, 2)) } to "Distance", wearPlaces.firstOrNull { it.first == m.wear }?.let { tr(it.second) } to "Worn on")
        m.hr?.takeIf { it.size > 1 }?.let { hr -> Title("Heart rate", Modifier.padding(top = 8.dp)); Column(Modifier.fillMaxWidth().card().padding(16.dp)) { Beats(hr, m.start) } }
        m.zoneMinutes?.takeIf { z -> z.any { it > 0 } }?.let { z ->
            Title("Time in zones", Modifier.padding(top = 8.dp))
            Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(8.dp)) {
                z.forEachIndexed { i, v -> Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Box(Modifier.size(8.dp).background(zoneTints[i], CircleShape)); W(tr("Zone %lld", i + 1), 15.0, modifier = Modifier.weight(1f)); W(minutesText(v), 15.0, FontWeight.SemiBold, lines = 1) } }
            }
        }
        m.route?.takeIf { it.size > 1 }?.let { Title("Route", Modifier.padding(top = 8.dp)); Box(Modifier.fillMaxWidth().height(240.dp).card()) { RouteLine(it) } }
        Claimed(Claim.ESTIMATE, tr("Strain and calories are estimated from your heart rate."), 12.0, Palette.text3)
    }
}

/** A reading every 10 seconds, over minutes. */
@Composable
private fun Beats(hr: List<Double>, start: Moment) = LeftToRight {
    val lo = hr.min() - 5; val hi = hr.max() + 5
    val c = Palette.heartRate.now; val grid = Palette.text3.now.copy(alpha = 0.25f)
    BoxWithConstraints(Modifier.fillMaxWidth().height(160.dp)) {
        val h = 140.dp; val wide = maxWidth - 32.dp
        fun x(i: Int) = wide * (i / (hr.size - 1f))
        fun y(v: Double) = h * (1 - (v - lo) / (hi - lo)).toFloat()
        Canvas(Modifier.matchParentSize()) {
            for (i in 0..3) drawLine(grid, Offset(0f, h.toPx() * i / 3), Offset(wide.toPx(), h.toPx() * i / 3), 0.6.dp.toPx())
            val line = Path(); hr.forEachIndexed { i, v -> if (i == 0) line.moveTo(x(i).toPx(), y(v).toPx()) else line.lineTo(x(i).toPx(), y(v).toPx()) }
            drawPath(line, c, style = Stroke(2.dp.toPx(), join = StrokeJoin.Round))
        }
        for (i in 0..3) At(maxWidth - 12.dp, h * (i / 3f)) { W("${(hi - (hi - lo) * i / 3).roundedInt()}", 10.5, color = Palette.text2, face = Face.NUMBER, lines = 1) }
        val minutes = (hr.size - 1) / 6.0
        for (i in 0..3) At(wide * (i / 3f), 152.dp, if (i == 0) 0f else if (i == 3) 1f else 0.5f) { W("${(minutes * i / 3).roundedInt()}" + if (i == 3) " " + tr("minutes") else "", 10.5, color = Palette.text2, lines = 1) }
        Scrub(hr.indices.map { x(it) to y(hr[it]) }, h, color = { c }, ticks = false) { Reading(bpm(hr[it]), timeText(start + it * 10.0, isArabic)) }
    }
}

/** The way you went, north up, on a plain card (no map: a map would send your route to a map service). */
@Composable
fun RouteLine(route: List<List<Double>>) {
    val c = Palette.activity.now
    LeftToRight {
        Canvas(Modifier.fillMaxSize().padding(20.dp)) {
            if (route.isEmpty()) return@Canvas
            val lat = route.map { it[0] }; val lon = route.map { it[1] }
            val squash = kotlin.math.cos(Math.toRadians(lat.average()))
            val w = maxOf(1e-6, (lon.max() - lon.min()) * squash); val h = maxOf(1e-6, lat.max() - lat.min())
            val s = minOf(size.width / w, size.height / h)
            fun at(p: List<Double>) = Offset(((p[1] - (lon.max() + lon.min()) / 2) * squash * s + size.width / 2).toFloat(), (size.height / 2 - (p[0] - (lat.max() + lat.min()) / 2) * s).toFloat())
            val line = Path(); route.forEachIndexed { i, p -> at(p).let { if (i == 0) line.moveTo(it.x, it.y) else line.lineTo(it.x, it.y) } }
            drawPath(line, c, style = Stroke(4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            drawCircle(Color.White, 8.dp.toPx(), at(route.last())); drawCircle(c, 6.dp.toPx(), at(route.last()))
        }
    }
}
