package com.wateen.app.lab

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.food.LocalFood
import com.wateen.app.home.PendingNote
import com.wateen.app.pages.*
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.bakeoff.iso
import com.wateen.shared.bakeoff.significant
import com.wateen.shared.health.Baseline
import com.wateen.shared.health.SleepNight
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.time.roundedInt
import java.io.File
import kotlin.math.abs
import kotlin.math.exp

// The raw data room (LabView.swift): trends, patterns with their evidence, and the data itself. No glow here on purpose.

/** The last 30 days' nights and recovery, and the lines about the band. */
class LabNumbers(val nights: List<SleepNight> = emptyList(), val baseline: Baseline? = null, val recoveries: List<Double> = emptyList(), val stored: String? = null, val band: String = "")

val LocalLab = staticCompositionLocalOf<Lab> { error("no lab") }

@Composable
fun LabPage(n: LabNumbers, start: Int = 0) {
    var tab by rememberSaveable { mutableIntStateOf(start) }
    val entries = LocalFood.current.entries.all; val context = LocalContext.current
    val share = { shareLog(context, entries) }
    if (LocalChoices.current.newDesign) return NewLab(n, share)
    TabPage("Lab", trailing = { BarButton(Icon.SHARE, tr("Export your log as CSV"), tap = share) }, gap = 10.dp, side = 20.dp, top = 8.dp) {
        W(tr("Your raw data, trends and patterns"), 15.0, color = Palette.text2)
        LabTabs(tab) { tab = it }
        when (tab) {
            0 -> LabTrends(n)
            1 -> PatternsSection()
            2 -> LearnSection()
            3 -> Scoreboard()
            else -> LabData(n, entries.size, share)
        }
    }
}

@Composable
private fun LabTabs(tab: Int, pick: (Int) -> Unit) = Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(bottom = 6.dp), Arrangement.spacedBy(22.dp)) {
    listOf("Trends", "Patterns", "Learn", "Scores", "Data").forEachIndexed { i, name ->
        val on = i == tab
        Column(Modifier.width(IntrinsicSize.Max).heightIn(min = 40.dp).semantics { selected = on }.tap { pick(i) }, Arrangement.spacedBy(8.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            Caps(tr(name), 13.0, if (on) Palette.text else Palette.text2, lines = 1)
            Box(Modifier.fillMaxWidth().height(2.5.dp).background(if (on) Palette.text.now else Color.Transparent, CircleShape))
        }
    }
}

@Composable
private fun LabTrends(n: LabNumbers) {
    val go = LocalGo.current
    val hrvs = n.nights.mapNotNull { it.rmssd }; val hearts = n.nights.mapNotNull { it.restingHR }; val usual = n.baseline?.lnRMSSD
    LinkRow("All trends", "Every metric by week, month or 6 months, with highlights", Icon.CHART, Palette.ai, "") { go("trends") }
    Card(8.dp) {
        CardTitle("HRV, 30 days", Icon.PULSE, Palette.hrv)
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Big(hrvs.lastOrNull(), Modifier.alignByBaseline()); W(tr("ms"), 12.0, color = Palette.text2, modifier = Modifier.alignByBaseline())
            if (usual != null) W(tr("usual %lld–%lld", exp(usual.mean - usual.sd).toInt(), exp(usual.mean + usual.sd).toInt()), 12.0, color = Palette.text2, modifier = Modifier.alignByBaseline())
        }
        if (hrvs.size >= 2) {
            HrvMonth(n.nights.filter { it.rmssd != null }, usual?.let { exp(it.mean - it.sd)..exp(it.mean + it.sd) })
            if (n.nights.any { it.isImported }) W(tr("Grey dots are nights imported from Whoop."), 11.0, color = Palette.text3)
        } else PendingNote(tr("Your HRV line, baseline and normal range appear after the first nights with the band."))
    }
    Row(Modifier.height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
        @Composable fun half(title: String, icon: Icon, color: Tone, note: String, value: @Composable () -> Unit) =
            Column(Modifier.weight(1f).fillMaxHeight().card().padding(16.dp), Arrangement.spacedBy(4.dp)) { CardTitle(title, icon, color); value(); W(note, 12.0, color = Palette.text2) }
        half("Resting HR", Icon.HEART, Palette.heartRate, if (hearts.size >= 2) tr("bpm · 30-day avg %lld", hearts.average().roundedInt()) else tr("bpm")) { Big(hearts.lastOrNull()) }
        half("Recovery", Icon.GAUGE, Palette.recoveryHigh, if (n.recoveries.isEmpty()) tr("30-day average") else tr("30-day average, %lld days", n.recoveries.size)) { Big(n.recoveries.takeIf { it.isNotEmpty() }?.average(), unit = "%") }
    }
}

@Composable
private fun Big(v: Double?, modifier: Modifier = Modifier, unit: String = "") = W(v?.let { "${it.roundedInt()}$unit" } ?: "—", 28.0, FontWeight.Bold, if (v == null) Palette.text3 else Palette.text, modifier, face = Face.NUMBER, lines = 1)

/** Thirty nights of HRV with the usual range behind them (HRVMonthChart). */
@Composable
private fun HrvMonth(nights: List<SleepNight>, usual: ClosedFloatingPointRange<Double>?) = LeftToRight {
    val ar = isArabic; val line = Palette.hrv.now; val grey = Palette.text3.now; val grid = Palette.text.now.copy(alpha = 0.1f)
    val values = nights.map { it.rmssd!! }
    val top = roundStep(maxOf(values.max(), usual?.endInclusive ?: 0.0) / 4).let { s -> kotlin.math.ceil(maxOf(values.max(), usual?.endInclusive ?: 0.0) / s) * s }
    val step = roundStep(top / 4)
    val about = tr("HRV for the last 30 nights") + "، " + tr("Last night %@", "${values.last().roundedInt()} " + tr("ms"))
    val from = nights.first().outOfBed; val whole = maxOf(1.0, nights.last().outOfBed.since(from))
    BoxWithConstraints(Modifier.fillMaxWidth().height(140.dp).semantics { contentDescription = about }) {
        val plot = 116.dp; val wide = maxWidth - 30.dp
        fun x(i: Int): Dp = wide * (nights[i].outOfBed.since(from) / whole).toFloat()
        fun y(v: Double): Dp = plot * (1 - v / top).toFloat()
        val dots = nights.indices.map { x(it) to y(values[it]) }
        Canvas(Modifier.matchParentSize()) {
            var g = 0.0; while (g <= top + 0.01) { drawLine(grid, Offset(0f, y(g).toPx()), Offset(wide.toPx(), y(g).toPx()), 1.dp.toPx()); g += step }
            usual?.let { drawRect(line.copy(alpha = 0.12f), Offset(0f, y(it.endInclusive).toPx()), Size(wide.toPx(), (y(it.start) - y(it.endInclusive)).toPx())) }
            val p = dots.map { Offset(it.first.toPx(), it.second.toPx()) }
            val path = Path().apply { moveTo(p[0].x, p[0].y); for (i in 1 until p.size) { val a = p[maxOf(0, i - 2)]; val b = p[i - 1]; val c = p[i]; val d = p[minOf(p.lastIndex, i + 1)]
                cubicTo(b.x + (c.x - a.x) / 6, b.y + (c.y - a.y) / 6, c.x - (d.x - b.x) / 6, c.y - (d.y - b.y) / 6, c.x, c.y) } }
            drawPath(path, line, style = Stroke(2.dp.toPx()))
            p.forEachIndexed { i, o -> drawCircle(if (nights[i].isImported) grey else line, 2.6.dp.toPx(), o) }
        }
        var g = 0.0; while (g <= top + 0.01) { val v = g; At(wide + 5.dp, y(v), 0f) { W("${v.roundedInt()}", 10.0, color = Palette.text2, lines = 1) }; g += step }
        var last = -100.dp
        for (i in nights.indices) if (i % 7 == 0 && x(i) - last > 52.dp) { last = x(i); At(x(i), plot + 13.dp, if (i == 0) 0f else 0.5f) { W((if (ar) "\u200F" else "") + dayMonth(nights[i].outOfBed, ar), 10.0, color = Palette.text2, lines = 1) } }
        Scrub(dots, plot, color = { line }) { i -> Reading("${values[i].roundedInt()} " + tr("ms"), dayTitle(nights[i].outOfBed, ar)) }
    }
}

@Composable
private fun LabData(n: LabNumbers, count: Int, share: () -> Unit) {
    val go = LocalGo.current; val lab = LocalLab.current; val half = LocalChoices.current.halfLife
    Column(Modifier.fillMaxWidth().card(28.dp).padding(horizontal = 16.dp)) {
        DataRow("Export as CSV", tr("%lld entries", count), Icon.DOCUMENT, share); Rule()
        DataRow("Raw band data", n.stored ?: tr("None yet"), Icon.FORWARD) { go("device") }; Rule()
        DataRow("Wateen vs Whoop", tr(if (lab.imported == null) "Needs a Whoop export" else "Compare"), Icon.FORWARD) { go("comparison") }; Rule()
        DataRow("Algorithms", tr("Caffeine model v1 · %@ h half-life", decimal(half)) + "\n" + tr("Sleep, recovery and strain v1 (open methods, estimates)")); Rule()
        DataRow("Band", n.band.ifEmpty { tr("Whoop 5.0, not paired") })
    }
    W(tr("Everything stays on this iPhone unless you export it."), 12.0, color = Palette.text3)
}

@Composable
private fun DataRow(title: String, value: String, icon: Icon? = null, tap: (() -> Unit)? = null) = Row((if (tap == null) Modifier else Modifier.tap(onClick = tap)).fillMaxWidth().padding(vertical = 14.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
    W(tr(title), 15.0); W(value, 13.0, color = Palette.text2, modifier = Modifier.weight(1f), align = TextAlign.End); if (icon != null) Glyph(icon, 15.dp, Palette.text2, 2.dp)
}

/** Your log, the same columns as the iPhone's. */
fun logCsv(entries: List<IntakeEntry>): String = (listOf("time,kind,label,amount,unit,protein_g,carbs_g,fat_g") + entries.sortedBy { it.date.t }.map { e ->
    fun n(v: Double?) = v?.let { significant(it, 6) }.orEmpty()
    listOf(iso(e.date), e.kind, "\"" + e.label.replace("\"", "\"\"") + "\"", n(e.amount), if (e.kind == IntakeEntry.CAFFEINE) "mg" else if (e.kind == IntakeEntry.WATER) "ml" else "kcal", n(e.protein), n(e.carbs), n(e.fat)).joinToString(",")
}).joinToString("\n")

/** The page behind the new design's Your data. */
@Composable
fun LabDataPage(n: LabNumbers) = InnerPage("Your data") {
    val entries = LocalFood.current.entries.all; val context = LocalContext.current
    Column(Modifier.padding(top = 12.dp), Arrangement.spacedBy(10.dp)) { LabData(n, entries.size) { shareLog(context, entries) } }
}

private fun shareLog(context: android.content.Context, entries: List<IntakeEntry>) =
    shareFile(context, File(context.cacheDir, "shared").apply { mkdirs() }.let { File(it, "wateen-log.csv") }.apply { writeText(logCsv(entries)) }, "text/csv")

val labPages = setOf("close", "closeRule", "methods", "learn", "impacts", "board", "comparison", "whoopImport", "appleImport")

@Composable
fun LabPageOf(route: String) = when (route.substringBefore('/')) {
    "close" -> ClosePage(); "closeRule" -> CloseRulePage(); "methods" -> MethodsPage(); "learn" -> LearnPage()
    "impacts" -> ImpactsPage(); "board" -> BoardPage(route.substringAfter('/')); "comparison" -> ComparePage()
    "appleImport" -> AppleImportPage()
    else -> { WhoopImportPage(); com.wateen.app.intro.FeatureIntro(com.wateen.app.intro.IntroSet.IX) }
}
