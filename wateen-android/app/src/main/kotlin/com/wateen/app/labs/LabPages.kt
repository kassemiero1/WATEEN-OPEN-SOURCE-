package com.wateen.app.labs

import android.content.Context
import android.graphics.Bitmap
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.wateen.app.ai.LocalAI
import com.wateen.app.ai.aiErrorText
import com.wateen.app.design.*
import com.wateen.app.food.WhitePill
import com.wateen.app.food.jpeg
import com.wateen.app.food.rememberPictures
import com.wateen.app.home.PendingNote
import com.wateen.app.home.Turning
import com.wateen.app.pages.*
import com.wateen.app.settings.Field
import com.wateen.shared.ai.AIError
import com.wateen.shared.ai.AIMessage
import com.wateen.shared.intake.typedNumber
import com.wateen.shared.labs.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Blood tests, laid out like WHOOP's Advanced Labs (LabResults.swift).

val LocalLabs = staticCompositionLocalOf<Kept<LabReport>> { error("no labs") }

private fun two(v: Double) = decimal(v, 2)
fun LabMarker.range(): String { val l = low; val h = high; return when { l != null && h != null -> "${two(l)}–${two(h)}"; l != null -> "≥ ${two(l)}"; h != null -> "≤ ${two(h)}"; else -> "—" } }

@Composable
fun LabResultsPage() {
    val go = LocalGo.current; val labs = LocalLabs.current; val arabic = isArabic
    var adding by remember { mutableStateOf(false) }
    @Composable fun reports() { for (r in labs.all.sortedByDescending { it.date }) key(r.id) { Report(r, longDate(r.date, arabic)) { labs.change { all -> all.filter { it.id != r.id } } } } }
    if (com.wateen.app.settings.LocalChoices.current.newDesign) NewLabResults({ reports() }) { adding = true } else InnerPage("Lab results", side = 20.dp, behind = { Box(Modifier.fillMaxWidth().height(480.dp).background(Brush.verticalGradient(listOf(hex(0x2E6B52).copy(alpha = 0.75f), Color.Transparent)))) }) {
        Column(verticalArrangement = Arrangement.spacedBy(26.dp)) {
            val tick = Palette.text.now.copy(alpha = 0.16f)
            Box(Modifier.padding(top = 8.dp).fillMaxWidth().height(300.dp), Alignment.Center) {
                Canvas(Modifier.size(280.dp)) { for (i in 0 until 72) rotate(i * 5f) { drawRoundRect(tick, Offset(center.x - 3.5.dp.toPx(), 0f), Size(7.dp.toPx(), 24.dp.toPx()), CornerRadius(3.5.dp.toPx())) } }
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    WateenMark(54.dp)
                    Caps(tr("Lab results"), 17.0)
                    Row(Modifier.padding(top = 10.dp).tap { go("biomarkers") }.background(Palette.text.now.copy(alpha = 0.12f), RoundedCornerShape(14.dp)).heightIn(min = 48.dp).padding(horizontal = 22.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) { Caps(tr("Biomarkers"), 13.0); Glyph(Icon.FORWARD, 15.dp, Palette.text2, 2.4.dp) }
                }
            }
            Column(Modifier.fillMaxWidth().card(20.dp).border(1.dp, Palette.text.now.copy(alpha = 0.08f), RoundedCornerShape(20.dp)).padding(22.dp), Arrangement.spacedBy(20.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp)) {
                        W(tr("Add lab results"), 20.0, FontWeight.SemiBold)
                        W(tr("Upload a blood test as a photo or PDF to follow slow, meaningful change in your biomarkers over time. Your AI reads the values and the lab's own ranges."), 15.0, color = Palette.body)
                    }
                    Glyph(Icon.CLIPBOARD, 68.dp, always(0x5DE0A0), 1.6.dp, Modifier.padding(top = 6.dp))
                }
                WhitePill("Upload results") { adding = true }
            }
            reports()
            Column(Modifier.fillMaxWidth().card(20.dp).padding(22.dp), Arrangement.spacedBy(10.dp)) {
                W(tr("Your privacy comes first"), 20.0, FontWeight.SemiBold)
                W(tr("Reports stay on this iPhone. Only the photo or PDF you add goes to your own AI to be read. Values are the lab's, read by AI, so check them against the report and talk to your doctor about anything flagged."), 15.0, color = Palette.body)
            }
        }
    }
    if (adding) FullSheet { AddLab({ adding = false }) }
}
private fun longDate(m: Moment, arabic: Boolean) = weekday(m, arabic, true) + (if (arabic) "، " else ", ") + dayMonthYear(m, arabic)

@Composable
private fun Report(r: LabReport, date: String, delete: () -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
    val go = LocalGo.current; var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Caps(date + if (r.lab.isEmpty()) "" else " · " + r.lab, 12.5, Palette.text2, Modifier.weight(1f))
        Box { Box(Modifier.size(44.dp, 32.dp).tap(tr("More")) { menu = true }, Alignment.Center) { Glyph(Icon.MORE, 22.dp, Palette.text, 2.2.dp) }; if (menu) DropMenu({ menu = false }, listOf(Line(tr("Delete"), danger = true, tap = delete))) }
    }
    Column(Modifier.fillMaxWidth().card(20.dp).padding(18.dp), Arrangement.spacedBy(6.dp)) {
        val off = r.markers.count { it.flagged }
        if (off > 0) W(tr("%lld outside the lab's range", off), 14.0, FontWeight.SemiBold, Palette.caution)
        for (m in r.markers.sortedBy { if (it.flagged) 0 else 1 }) Box(Modifier.tap { go("marker/${m.id}") }) { MarkerRow(m) }
    }
}

@Composable
private fun MarkerRow(m: LabMarker) = Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(vertical = 4.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
    val color = if (m.flagged) Palette.caution else if (m.flag == LabMarker.Flag.NORMAL) Palette.recoveryHigh else Palette.text
    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(m.name, 15.0, FontWeight.SemiBold); W(tr("Range %@", m.range()), 12.0, color = Palette.text3) }
    W("${two(m.value)} ${m.unit}", 15.0, FontWeight.SemiBold, color, lines = 1)
    if (m.flagged) Box(Modifier.background(color.now.copy(alpha = 0.15f), CircleShape).padding(horizontal = 6.dp, vertical = 2.dp)) { W(tr(if (m.flag == LabMarker.Flag.LOW) "Low" else "High"), 11.0, FontWeight.Bold, color, lines = 1) }
}

/** Every marker you've had tested, with its latest value. */
@Composable
fun BiomarkersPage() = if (com.wateen.app.settings.LocalChoices.current.newDesign) LabsSummary() else InnerPage("Biomarkers", side = 20.dp) {
    val go = LocalGo.current; val list = Labs.latest(LocalLabs.current.all)
    Column(Modifier.padding(top = 10.dp), Arrangement.spacedBy(10.dp)) {
        if (list.isEmpty()) W(tr("Upload a lab report and its biomarkers show here."), 16.0, color = Palette.text2) else {
            Caps(tr(if (list.size == 1) "%lld biomarker" else "%lld biomarkers", list.size), 12.5, Palette.text2)
            Column(Modifier.fillMaxWidth().card(20.dp).padding(18.dp), Arrangement.spacedBy(6.dp)) { for (m in list) Box(Modifier.tap { go("marker/${m.id}") }) { MarkerRow(m) } }
        }
    }
}

@Composable
fun MarkerPage(id: String) {
    val all = LocalLabs.current.all; val go = LocalGo.current; val words = LocalWords.current
    val m = all.firstNotNullOfOrNull { r -> r.markers.firstOrNull { it.id == id } } ?: return InnerPage("") {}
    InnerPage(m.name) { Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(22.dp)) {
        Card(12.dp) {
            MarkerRow(m); val points = Labs.history(all, m.name)
            if (points.size >= 2) MarkerChart(m, points) else PendingNote(tr("Add another report with this marker to see how it changes."))
        }
        WideButton("Ask Coach about this", Icon.SPARKLES) { go("coach/" + Uri.encode(words.tr("Explain my %@ result: %@ %@ (lab range %@). What could affect it, and what should I ask my doctor?", m.name, two(m.value), m.unit, m.range()))) }
    } }
}

@Composable
private fun MarkerChart(m: LabMarker, points: List<Pair<Moment, Double>>) = LeftToRight {
    val arabic = isArabic; val ink = Palette.text.now; val line = Palette.ai.now; val band = Palette.recoveryHigh.now.copy(alpha = 0.12f); val about = m.name
    val values = points.map { it.second } + listOfNotNull(m.low.takeIf { m.high != null }, m.high.takeIf { m.low != null })
    val step = roundStep((values.max() - values.min()).coerceAtLeast(values.max() * 0.02).coerceAtLeast(1e-6) / 4)
    val low = kotlin.math.floor(values.min() / step) * step; val high = (kotlin.math.ceil(values.max() / step) * step).coerceAtLeast(low + step)
    val from = points.first().first; val long = points.last().first.since(from).coerceAtLeast(1.0)
    BoxWithConstraints(Modifier.padding(top = 34.dp).fillMaxWidth().height(180.dp).semantics { contentDescription = about }) {
        val wide = maxWidth - 46.dp; val tall = 156.dp
        fun x(p: Moment) = 6.dp + (wide - 12.dp) * (p.since(from) / long).toFloat()
        fun y(v: Double) = tall * (1 - ((v - low) / (high - low)).toFloat())
        val ticks = generateSequence(low) { it + step }.takeWhile { it <= high + step * 0.01 }.toList()
        Canvas(Modifier.matchParentSize()) {
            for (t in ticks) drawLine(ink.copy(alpha = 0.12f), Offset(0f, y(t).toPx()), Offset(wide.toPx(), y(t).toPx()), 0.5.dp.toPx())
            val l = m.low; val h = m.high
            if (l != null && h != null) drawRect(band, Offset(0f, y(h).toPx()), Size(wide.toPx(), (y(l) - y(h)).toPx()))
            points.zipWithNext { a, b -> drawLine(line, Offset(x(a.first).toPx(), y(a.second).toPx()), Offset(x(b.first).toPx(), y(b.second).toPx()), 2.dp.toPx(), StrokeCap.Round) }
            for (p in points) drawCircle(line, 4.dp.toPx(), Offset(x(p.first).toPx(), y(p.second).toPx()))
        }
        for (t in ticks) At(wide + 6.dp, y(t), 0f) { W(numberText(Math.round(t * 1000) / 1000.0), 11.0, color = Palette.text2, lines = 1) }
        At(x(points.first().first), tall + 14.dp, 0f) { W((if (arabic) "\u200F" else "") + dayMonthShortYear(points.first().first, arabic), 11.0, color = Palette.text2, lines = 1) }
        At(x(points.last().first), tall + 14.dp, 1f) { W((if (arabic) "\u200F" else "") + dayMonthShortYear(points.last().first, arabic), 11.0, color = Palette.text2, lines = 1) }
        Scrub(points.map { x(it.first) to y(it.second) }, tall, color = { line }) { i -> Reading(two(points[i].second) + " " + m.unit, dayMonthYear(points[i].first, arabic)) }
    }
}

/** The first pages of a PDF as pictures, longest side 1600. */
private fun pages(c: Context, uri: Uri): List<Bitmap>? = runCatching {
    c.contentResolver.openFileDescriptor(uri, "r")!!.use { f -> PdfRenderer(f).use { pdf -> (0 until minOf(4, pdf.pageCount)).map { i -> pdf.openPage(i).use { p ->
        val k = 1600f / maxOf(p.width, p.height)
        Bitmap.createBitmap((p.width * k).toInt().coerceAtLeast(1), (p.height * k).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888).also { it.eraseColor(android.graphics.Color.WHITE); p.render(it, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY) }
    } } } }
}.getOrNull()

@Composable
private fun rememberPdf(then: (Uri) -> Unit): () -> Unit {
    if (LocalStill.current) return {}
    val open = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { it?.let(then) }
    return { open.launch(arrayOf("application/pdf")) }
}

@Composable
fun AddLab(close: () -> Unit, start: LabReport? = null) {
    val labs = LocalLabs.current; val ai = LocalAI.current; val words = LocalWords.current; val context = LocalContext.current; val scope = rememberCoroutineScope()
    var ready by remember { mutableStateOf(emptyList<Bitmap>()) }; var working by remember { mutableStateOf(false) }; var error by remember { mutableStateOf<String?>(null) }
    var draft by remember { mutableStateOf(start) }
    val (take, pick) = rememberPictures(1600) { ready = listOf(it); error = null }
    val pdf = rememberPdf { uri -> scope.launch { val p = withContext(Dispatchers.IO) { pages(context, uri) }; if (p == null) error = words.tr("That PDF couldn't be opened.") else { ready = p; error = null } } }
    fun read() {
        if (working) return
        if (!ai.connected) { error = aiErrorText(AIError.NotConfigured(), words); return }
        working = true; error = null
        scope.launch {
            try {
                var r = LabReport(Moment.now())
                ready.forEachIndexed { i, page ->
                    val reply = ai.ask(Labs.instructions, listOf(AIMessage(true, "Page ${i + 1} of a lab report. Extract the results.", withContext(Dispatchers.IO) { page.jpeg(80) })), 12000, "low")
                    Labs.parse(reply, Cal())?.let { r = r.plus(it, i == 0) }
                }
                if (r.markers.isEmpty()) error = words.tr("No results could be read. Try a sharper photo.") else draft = r
            } catch (e: CancellationException) { throw e } catch (e: Exception) { error = aiErrorText(e, words) } finally { working = false }
        }
    }
    val d = draft
    FormSheet("Add lab report", close, action = if (d == null) null else "Save", enabled = d?.markers?.isNotEmpty() == true, onAction = { d?.let { r -> if (labs.change { (it + r).sortedByDescending { x -> x.date } }) close() } }) {
        if (d != null) {
            FormSection(rows = arrayOf({ FormDate("Test date", d.date, timed = false) { draft = d.copy(date = it) } }, { FormText(d.lab, "Lab") { draft = d.copy(lab = it) } }))
            fun edit(m: LabMarker) { draft = draft?.let { x -> x.copy(markers = x.markers.map { if (it.id == m.id) m else it }) } }
            if (d.markers.isNotEmpty()) FormSection(tr("%lld results found", d.markers.size), rows = d.markers.map<LabMarker, @Composable () -> Unit> { m -> { key(m.id) { SwipeAway({ draft = draft?.let { x -> x.copy(markers = x.markers.filter { it.id != m.id }) } }) { Found(m, ::edit) } } } }.toTypedArray())
        } else {
            FormSection(footer = if (ready.isEmpty()) "Photos or the first 4 pages of a PDF go to your AI provider to read the values." else tr("%lld pages ready.", ready.size),
                rows = arrayOf({ Way(Icon.CAMERA, "Take a photo", take) }, { Way(Icon.PICTURE, "Choose a photo", pick) }, { Way(Icon.DOCUMENT, "Choose a PDF", pdf) }))
            if (ready.isNotEmpty()) FormSection(rows = arrayOf({ FormRow(Modifier.tap(enabled = !working) { read() }) { if (working) Turning { Glyph(Icon.SYNC, 18.dp, Palette.text2) }; W(tr(if (working) "Reading…" else "Read results"), 17.0, color = if (working) Palette.text3 else Palette.brand) } }))
            error?.let { e -> FormSection(rows = arrayOf({ FormRow { W(e, 13.0, color = Palette.alert) } })) }
        }
    }
}
@Composable private fun Way(icon: Icon, title: String, tap: () -> Unit) = FormRow(Modifier.tap(onClick = tap)) { Box(Modifier.width(34.dp)) { Glyph(icon, 23.dp, Palette.brand, 1.8.dp) }; W(tr(title), 17.0, color = Palette.brand) }

@Composable
private fun Found(m: LabMarker, change: (LabMarker) -> Unit) = Column(Modifier.fillMaxWidth().background(formCell.now).padding(horizontal = 16.dp, vertical = 10.dp), Arrangement.spacedBy(8.dp)) {
    Field(m.name, "Name", Modifier.fillMaxWidth(), 15.0) { change(m.copy(name = it)) }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        var text by remember { mutableStateOf(numberText(m.value)) }
        Field(text, "Value", Modifier.weight(1f), keyboard = KeyboardType.Decimal) { text = it; typedNumber(it)?.let { v -> change(m.copy(value = v)) } }
        Field(m.unit, "Unit", Modifier.weight(1f)) { change(m.copy(unit = it)) }
        W(tr("Range %@", m.range()), 12.0, color = Palette.text3, lines = 1)
    }
}
