package com.wateen.app.lab

import android.graphics.Bitmap
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.ai.LocalAI
import com.wateen.app.ai.aiErrorText
import com.wateen.app.design.*
import com.wateen.app.food.jpeg
import com.wateen.app.food.rememberPictures
import com.wateen.app.home.PendingNote
import com.wateen.app.pages.*
import com.wateen.app.settings.TimeSheet
import com.wateen.shared.ai.AIMessage
import com.wateen.shared.bakeoff.*
import com.wateen.shared.bakeoff.BakeoffMetric.*
import com.wateen.shared.health.SleepStage
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Every number, every way of working it out, against WHOOP's (ScoreboardView.swift).

internal val BakeoffMetric.tint get() = when (this) {
    recovery, respiratoryRate, spo2 -> Palette.recoveryHigh
    hrv -> Palette.hrv
    restingHR, skinTemp, dayAvgHR, dayMaxHR, workoutAvgHR, workoutMaxHR, workoutZones -> Palette.heartRate
    strain, calories, workoutFound, workoutStrain, workoutCalories -> Palette.activity
    else -> Palette.sleep
}
private val BakeoffMetric.icon get() = when (this) {
    recovery -> Icon.BOLT_HEART; hrv -> Icon.PULSE; restingHR, dayAvgHR, dayMaxHR, workoutAvgHR, workoutMaxHR -> Icon.HEART
    respiratoryRate -> Icon.LUNGS; skinTemp -> Icon.THERMOMETER; spo2 -> Icon.DROP_FILL; stages, workoutZones -> Icon.BARS
    sleepNeed, sleepDebt, sleepPerformance -> Icon.BED; strain -> Icon.BOLT; calories, workoutCalories -> Icon.FLAME; workoutFound, workoutStrain -> Icon.RUN
    else -> Icon.MOON
}
private val finds = setOf(workoutZones, workoutFound)

internal object BoardText {
    fun value(v: Double, m: BakeoffMetric) = decimal(v, if (m == skinTemp || m == respiratoryRate || m == strain || m == workoutStrain) 1 else 0)
    /** A miss alone. */
    fun plain(miss: Double, m: BakeoffMetric, w: Words) = when (m) {
        stages -> w.tr("%@%% agree", decimal(100 - miss, 0)); workoutZones -> w.tr("%@ min apart", decimal(miss, 0)); workoutFound -> w.tr("%@%% missed", decimal(miss, 0))
        // The mark keeps the sign before the number in Arabic.
        else -> (if (w.arabic) "\u200E" else "") + "±" + value(miss, m) + if (m.unit.isEmpty()) "" else " " + w.tr(m.unit)
    }
    fun miss(s: VersionScore, m: BakeoffMetric, w: Words): String {
        val miss = s.miss ?: return w.tr("no pairs yet")
        val bias = s.bias
        return plain(miss, m, w) + if (m == stages) s.kappa?.let { " · κ " + decimal(it, 2) }.orEmpty() else if (m in finds || bias == null || abs(bias) < 0.05) "" else " " + w.tr(if (bias > 0) "(reads high)" else "(reads low)")
    }
    /** The honest check, on nights that choosing never saw. */
    fun test(s: VersionScore, m: BakeoffMetric, w: Words): String? = s.testMiss?.takeIf { s.testPairs > 0 }?.let { w.tr("Held-out %lld nights: %@", s.testPairs, plain(it, m, w)) }
}

@Composable
fun Scoreboard(only: BakeoffMetric.Group? = null) {
    val lab = LocalLab.current; val go = LocalGo.current; val words = LocalWords.current; val context = LocalContext.current
    var group by rememberSaveable { mutableStateOf(only ?: BakeoffMetric.Group.RECOVERY) }
    var reading by remember { mutableStateOf(false) }
    val boards = lab.boards
    LaunchedEffect(Unit) { if (boards.isEmpty()) lab.score() }
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        if (only == null) W(tr("Each metric is worked out many ways (Wateen's own, published methods and their variations) on the same recorded nights, then checked against Whoop's numbers from your exports. After %lld nights with both, the closest one is used.", MetricBoard.AUTO_PICK_NIGHTS), 13.0, color = Palette.text2)
        if (only == null) Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { WideButton("Whoop sleep screenshot", Icon.PICTURE) { reading = true } }
            Box(Modifier.weight(1f)) { WideButton(if (lab.scoring) "Scoring…" else "Score again", Icon.SYNC, enabled = !lab.scoring) { lab.score() } }
        }
        if (only != null && lab.scoring && boards.isEmpty()) PendingNote(tr("Scoring…"))
        if (only == null && boards.isNotEmpty()) {
            WideButton("Share results", Icon.SHARE) { shareFile(context, File(context.cacheDir, "shared").apply { mkdirs() }.let { File(it, "wateen-scores.csv") }.apply { writeText(ScoresExport.csv(boards, lab.inUse())) }, "text/csv") }
            LockCard()
        }
        if (only == null) Segments(BakeoffMetric.Group.entries.map { it to it.title }, group) { group = it }
        for (b in boards) if (b.metric.group == group) BoardCard(b) { go("board/${b.metric.name}") }
        if (boards.none { only == null || it.metric.group == only } && !lab.scoring) PendingNote(tr("Nothing to score yet. It fills in once the band has recorded nights and you've imported a Whoop export (Settings > Import from Whoop)."))
        lab.scoredAt?.let { W(tr("Scored %@. Whoop's numbers come from its data export, Apple Health and your screenshots.", timeText(it, words.arabic)), 12.0, color = Palette.text3) }
    }
    if (reading) FullSheet { ScreenshotImport({ reading = false }) { s -> lab.save(s); reading = false; lab.score() } }
}

@Composable
private fun BoardCard(b: MetricBoard, open: () -> Unit) {
    val lab = LocalLab.current; val w = LocalWords.current; val m = b.metric; val pick = lab.manual(m); val used = b.inUse(pick)?.id
    Column(Modifier.fillMaxWidth().tap(onClick = open).card().padding(16.dp), Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { CardTitle(m.title, m.icon, m.tint, Modifier.weight(1f)); W(tr("%lld with Whoop", b.whoopNights), 12.0, color = Palette.text2); Glyph(Icon.FORWARD, 11.dp, Palette.text3, 2.dp) }
        if (b.versions.isEmpty()) W(tr("Wateen doesn't measure this yet; Whoop's numbers are kept for later."), 12.0, color = Palette.text2)
        val inUse = tr("in use")
        for (v in b.top(3, pick)) { val on = v.info.id == used; val name = MethodNames.display(v.info.name, w); val miss = BoardText.miss(v, m, w)
            Row(Modifier.semantics(mergeDescendants = true) { contentDescription = listOfNotNull(name, inUse.takeIf { on }, miss, w.tr("%lld nights", v.pairs)).joinToString("، ") }, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                if (on) Box(Modifier.size(13.dp).background(m.tint.now, CircleShape), Alignment.Center) { Glyph(Icon.CHECK, 8.dp, Palette.onInk, 1.8.dp) } else Canvas(Modifier.size(13.dp)) { drawCircle(androidx.compose.ui.graphics.Color.Gray, size.width / 2 - 1.dp.toPx(), style = androidx.compose.ui.graphics.drawscope.Stroke(1.2.dp.toPx())) }
                W(name, 12.0, FontWeight.SemiBold, modifier = Modifier.weight(1f)); W(miss, 12.0, color = Palette.text2, lines = 1)
            }
        }
        b.versions.firstOrNull { it.info.id == used }?.let { BoardText.test(it, m, w) }?.let { W(it, 11.0, color = Palette.text2) }
        if (b.versions.size > 3) W(tr("%lld versions tested", b.versions.size), 11.0, color = Palette.text3)
    }
}

/** Freezes the picks at the end of the WHOOP month. */
@Composable
private fun LockCard() {
    val lab = LocalLab.current; val on = lab.picks.lockedOn
    Card {
        CardTitle(if (on == null) "Picks update automatically" else "Picks locked in", Icon.LOCK, Palette.ai)
        W(if (on == null) tr("They lock in by themselves 3 days after your Whoop membership ends, so they don't drift once there's nothing to check against.")
            else tr("Locked on %@. With no new Whoop numbers to check against, the versions in use stay as they were. Your own picks still apply.", dayMonthYear(on, isArabic)), 12.0, color = Palette.text2)
        SecondaryButton(if (on == null) "Lock in now" else "Unlock") { if (on == null) lab.lock(Moment.now()) else lab.unlock(); lab.score() }
    }
}

/** One number's versions, closest first, then night by night. */
@Composable
fun BoardPage(name: String) {
    val lab = LocalLab.current; val w = LocalWords.current; val ar = w.arabic
    val b = lab.boards.firstOrNull { it.metric.name == name } ?: return GroupPage("Scores") {}
    val m = b.metric; val pick = lab.manual(m); val shown = b.top(3, pick); val own = m in MetricBoard.MANUAL_ONLY
    GroupPage(m.title) {
        if (b.versions.isNotEmpty()) FormSection(footer = if (own) "Automatic keeps Wateen's own, tuned to your Whoop numbers. Pick a version to use it instead."
            else (b.winner?.let { tr("Closest after %lld nights: %@.", it.allPairs, MethodNames.display(it.info.name, w)) } ?: tr("Automatic keeps Wateen's own until one version has %lld nights to compare.", MetricBoard.AUTO_PICK_NIGHTS)) + " " + tr("Every 4th night is held out to check the pick, and when versions are within noise the simplest one wins."),
            rows = arrayOf({ FormPick("Use", pick, listOf<Pair<String?, String>>(null to if (own) "Automatic (Wateen's own)" else "Automatic (closest to Whoop)") + b.ranked.map { it.info.id to MethodNames.versioned(it.info.name, it.info.version, w) }) { lab.pick(m, it); lab.score() } }))
        // Long lists open in part, so the page stays quick.
        var all by remember { mutableStateOf(false) }
        val rows = if (all) b.ranked else b.ranked.take(12)
        FormSection(tr("Versions, closest first (%lld)", b.versions.size), rows = (rows.map<VersionScore, @Composable () -> Unit> { v -> {
            Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 11.dp), Arrangement.spacedBy(2.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { W(MethodNames.versioned(v.info.name, v.info.version, w), 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f).alignByBaseline()); W(BoardText.miss(v, m, w), 12.0, modifier = Modifier.alignByBaseline(), lines = 1) }
                W(tr(v.info.note), 12.0, color = Palette.text2)
                W(tr(if (v.pairs == 1) "%lld night compared" else "%lld nights compared", v.pairs), 11.0, color = Palette.text3)
                BoardText.test(v, m, w)?.let { W(it, 11.0, FontWeight.SemiBold, Palette.text2) }
            } } } + if (rows.size < b.ranked.size) listOf<@Composable () -> Unit>({ FormRow(Modifier.tap { all = true }) { W(tr("Show all"), 17.0, color = Palette.brand) } }) else emptyList()).toTypedArray())
        val pairs = b.nights.filter { it.reference != null }.sortedBy { it.day.t }
        if (pairs.size >= 2 && m !in finds) FormSection("Against Whoop", rows = arrayOf({ BoardChart(m, pairs, shown) }))
        FormSection(if (m.group == BakeoffMetric.Group.WORKOUTS) "Workout by workout" else "Night by night", rows = b.nights.map<NightValues, @Composable () -> Unit> { n -> {
            Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 11.dp), Arrangement.spacedBy(2.dp)) {
                Row { W(n.label?.let { "$it, " }.orEmpty() + dayTitle(n.day, ar), 12.0, FontWeight.SemiBold, modifier = Modifier.weight(1f)); if (m !in finds && m != stages) W("Whoop " + (n.reference?.let { BoardText.value(it, m) } ?: "—"), 12.0, FontWeight.SemiBold, Palette.text2) }
                for (v in shown) n.values[v.info.id]?.let { x -> Row { W(MethodNames.display(v.info.name, w), 12.0, color = Palette.text2, modifier = Modifier.weight(1f)); W(BoardText.value(x, m), 12.0) } }
            } } }.toTypedArray())
    }
}

@Composable
private fun BoardChart(m: BakeoffMetric, nights: List<NightValues>, shown: List<VersionScore>) = Column(Modifier.padding(16.dp), Arrangement.spacedBy(8.dp)) {
    val w = LocalWords.current; val tints = listOf(m.tint, Palette.ai, Palette.caution, Palette.text3)
    val lines = listOf<Triple<String, Tone, List<Double?>>>(Triple("Whoop", Palette.text, nights.map { it.reference })) + shown.mapIndexed { i, v -> Triple(MethodNames.display(v.info.name, w), tints[i % 4], nights.map { it.values[v.info.id] }) }
    val values = lines.flatMap { it.third }.filterNotNull(); val lo = values.min(); val hi = maxOf(values.max(), lo + 0.1)
    val from = nights.first().day; val whole = maxOf(1.0, nights.last().day.since(from)); val grid = Palette.text.now.copy(alpha = 0.1f); val inks = lines.map { it.second.now }
    LeftToRight { BoxWithConstraints(Modifier.fillMaxWidth().height(170.dp)) {
        val plot = 148.dp; val wide = maxWidth - 34.dp
        fun x(i: Int) = wide * (nights[i].day.since(from) / whole).toFloat()
        fun y(v: Double) = 4.dp + (plot - 8.dp) * (1 - (v - lo) / (hi - lo)).toFloat()
        Canvas(Modifier.matchParentSize()) {
            for (k in 0..4) { val at = y(lo + (hi - lo) * k / 4).toPx(); drawLine(grid, Offset(0f, at), Offset(wide.toPx(), at), 1.dp.toPx()) }
            lines.indices.reversed().forEach { l -> lines[l].third.mapIndexedNotNull { i, v -> v?.let { Offset(x(i).toPx(), y(it).toPx()) } }.zipWithNext { a, b -> drawLine(inks[l], a, b, (if (l == 0) 3.dp else 2.dp).toPx(), androidx.compose.ui.graphics.StrokeCap.Round) } }
        }
        for (k in 0..4 step 2) { val v = lo + (hi - lo) * k / 4; At(wide + 5.dp, y(v), 0f) { W(BoardText.value(v, m), 10.0, color = Palette.text2, lines = 1) } }
        At(0.dp, plot + 13.dp, 0f) { W("\u200F".takeIf { w.arabic }.orEmpty() + dayMonth(from, w.arabic), 10.0, color = Palette.text2, lines = 1) }; At(wide, plot + 13.dp, 1f) { W("\u200F".takeIf { w.arabic }.orEmpty() + dayMonth(nights.last().day, w.arabic), 10.0, color = Palette.text2, lines = 1) }
        Scrub(nights.mapIndexed { i, n -> x(i) to y(n.reference!!) }, plot, color = { inks[0] }) { i -> Reading("Whoop " + BoardText.value(nights[i].reference!!, m) + (shown.firstOrNull()?.let { nights[i].values[it.info.id] }?.let { " · " + BoardText.value(it, m) } ?: ""), dayTitle(nights[i].day, w.arabic)) }
    } }
    for ((name, tone, _) in lines) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) { Box(Modifier.size(8.dp).background(tone.now, CircleShape)); W(name, 11.0, color = Palette.text2) }
}

private val SleepStage.word get() = when (this) { SleepStage.AWAKE -> "Awake"; SleepStage.LIGHT -> "Light"; SleepStage.DEEP -> "Deep"; SleepStage.REM -> "REM" }

/** Reads WHOOP's stage chart with your own AI; you check every segment before it is saved. */
@Composable
fun ScreenshotImport(close: () -> Unit, start: List<StageSegment> = emptyList(), save: (ReferenceStages) -> Unit) {
    val ai = LocalAI.current; val w = LocalWords.current; val scope = rememberCoroutineScope(); val cal = remember { Cal() }
    var image by remember { mutableStateOf<Bitmap?>(null) }; var day by remember { mutableStateOf(cal.startOfDay(Moment.now())) }
    var segments by remember { mutableStateOf(start) }; var busy by remember { mutableStateOf(false) }; var error by remember { mutableStateOf<String?>(null) }
    val (_, pick) = rememberPictures(2048) { image = it; segments = emptyList() }
    // Only the clock time is edited: each end stays after its start.
    fun fixed() = segments.map { s -> var e = s.end; while (e <= s.start) e += 86400.0; while (e.since(s.start) > 86400) e -= 86400.0; s.copy(end = e) }
    FormSheet("Whoop sleep screenshot", close, action = "Save", enabled = segments.isNotEmpty(), onAction = { save(ReferenceStages.of(day, fixed(), "screenshot", true)) }) {
        FormSection(footer = if (!ai.connected) "Connect your AI in Settings first. The image goes only to your own AI provider." else "In the Whoop app, open last night's sleep and screenshot the stage chart with its time axis. The image goes only to your own AI provider.",
            rows = arrayOf({ FormDate("Night ending", day, timed = false) { new -> val d = cal.startOfDay(new); val moved = cal.daysBetween(day, d); segments = segments.map { it.copy(start = cal.addingDays(it.start, moved), end = cal.addingDays(it.end, moved)) }; day = d } },
                { FormRow(Modifier.tap { pick() }) { Glyph(Icon.PICTURE, 20.dp, Palette.brand, 1.8.dp); W(tr(if (image == null) "Choose the screenshot" else "Choose another"), 17.0, color = Palette.brand) } },
                image?.let { i -> { Image(i.asImageBitmap(), tr("The chosen screenshot"), Modifier.fillMaxWidth().padding(12.dp).heightIn(max = 220.dp)) } },
                { val can = image != null && !busy && ai.connected; FormRow(Modifier.alpha(if (can) 1f else 0.4f).tap(enabled = can) {
                    busy = true; error = null
                    scope.launch {
                        try {
                            val reply = ai.ask(ReferenceStages.INSTRUCTIONS, listOf(AIMessage(true, "Read the sleep stages from this chart.", withContext(Dispatchers.IO) { image!!.jpeg(80) })), 12000)
                            val r = ReferenceStages.parse(reply, day, cal)
                            if (r == null) error = w.tr("The AI couldn't read a stage chart from that image. Try a clearer screenshot with the time axis.") else segments = r.segments
                        } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { error = aiErrorText(e, w) } finally { busy = false }
                    }
                }) { W(tr(if (busy) "Reading the chart…" else "Read the stages with AI"), 17.0, color = Palette.brand) } }))
        error?.let { e -> FormSection(rows = arrayOf({ FormRow { Glyph(Icon.WARNING, 18.dp, Palette.alert); W(e, 15.0, color = Palette.alert) } })) }
        if (segments.isNotEmpty()) {
            val r = ReferenceStages.of(day, fixed(), "screenshot"); fun d(v: Double) = duration(v, w.arabic)
            FormSection("Check against the screenshot", tr("Asleep %@: light %@, deep %@, REM %@. Awake %@.", d(r.asleepMinutes), d(r.minutes(SleepStage.LIGHT)), d(r.minutes(SleepStage.DEEP)), d(r.minutes(SleepStage.REM)), d(r.minutes(SleepStage.AWAKE))),
                rows = segments.mapIndexed<StageSegment, @Composable () -> Unit> { i, s -> { SegmentRow(s, cal, { new -> segments = segments.mapIndexed { k, o -> if (k == i) new else o } }) { segments = segments.filterIndexed { k, _ -> k != i } } } }.toTypedArray())
        }
    }
}

@Composable
private fun SegmentRow(s: StageSegment, cal: Cal, change: (StageSegment) -> Unit, delete: () -> Unit) = SwipeAway(delete) { Column(Modifier.background(formCell.now)) {
    FormPick("Stage", s.stage, SleepStage.entries.map { it to it.word }) { change(s.copy(stage = it)) }
    FormRow { ClockChip("From", s.start, cal) { change(s.copy(start = it)) }; W(tr("to"), 17.0); ClockChip("To", s.end, cal) { change(s.copy(end = it)) } }
} }

@Composable
private fun ClockChip(title: String, at: Moment, cal: Cal, change: (Moment) -> Unit) {
    var open by remember { mutableStateOf(false) }; val minutes = cal.minuteOfDay(at).toInt()
    Box(Modifier.tap(tr(title)) { open = true }.background(Palette.raised.now, CircleShape).padding(horizontal = 11.dp, vertical = 6.dp)) { W(timeText(at, isArabic), 17.0, lines = 1) }
    if (open) FullSheet { TimeSheet(title, minutes, { change(cal.at(at, 0, it / 60, it % 60)) }) { open = false } }
}
