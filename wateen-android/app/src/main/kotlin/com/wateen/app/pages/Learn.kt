package com.wateen.app.pages

import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

// MetricInfo.swift, LearnMoreRow.swift. The words come from the iPhone's tables (learn.json, made when the app is built).

@Serializable data class Explainer(val title: String, val line: String, val science: String, val method: String, val evidence: String, val sources: List<String>)
@Serializable data class Article(val title: String, val publisher: String, val address: String, val art: String)
@Serializable data class Topic(val title: String, val items: List<String>)
@Serializable data class ActivityType(val id: String, val name: String, val symbol: String, val group: String, val outdoor: Boolean)
@Serializable data class Learn(val metrics: Map<String, Explainer>, val items: Map<String, Article>, val of: Map<String, List<String>>, val topics: List<Topic>, val types: List<ActivityType>) {
    fun reading(id: String) = of.getValue(id).map { items.getValue(it) }
    /** A different article each day. */
    fun today(now: com.wateen.shared.time.Moment): Article? = topics.take(4).flatMap { it.items }.let { all -> if (all.isEmpty()) null else items[all[((now.t / 86400).toInt()) * 7 % all.size]] }

    companion object {
        @Volatile private var known: Learn? = null
        fun of(c: Context): Learn = known ?: Json.decodeFromString<Learn>(c.assets.open("learn.json").reader().use { it.readText() }).also { known = it }
    }
}

enum class Evidence(val key: String, val title: String, val dots: Int, val note: String) {
    ESTABLISHED("established", "Established", 4, "Consistent findings across many studies or official guidelines."),
    GOOD("good", "Good evidence", 3, "Several solid studies agree, with some open questions."),
    EMERGING("emerging", "Emerging", 2, "Early or mixed studies. Treat it as likely, not certain."),
    HYPOTHESIS("hypothesis", "Hypothesis", 1, "A reasonable idea that hasn't been properly tested yet."),
}

/** The (i) that opens a feature's explainer. [personal]: what it means today, already in words. */
@Composable
fun InfoButton(id: String, personal: String? = null) {
    var open by remember { mutableStateOf(false) }
    InfoMark(tr("About %@", tr(Learn.of(LocalContext.current).metrics.getValue(id).title))) { open = true }
    if (open) FullSheet { MetricSheet(id, personal) { open = false } }
}

/** Sheets opened from inside a card still cover the whole screen. */
@Composable
fun FullSheet(content: @Composable () -> Unit) = androidx.compose.ui.window.Popup(properties = androidx.compose.ui.window.PopupProperties(focusable = true, clippingEnabled = false)) {
    val c = LocalContext.current.resources.displayMetrics
    Box(Modifier.size((c.widthPixels / c.density).dp, (c.heightPixels / c.density).dp)) { content() }
}

@Composable
fun MetricSheet(id: String, personal: String? = null, close: () -> Unit) = TallSheet(close, page = true) {
    val learn = Learn.of(LocalContext.current)
    val info = learn.metrics.getValue(id)
    val name = tr(info.title)
    @Composable fun heading(t: String) = W(tr(t), 24.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 20.dp).semantics { heading() })
    @Composable fun text(t: String) = W(tr(t), 15.0, color = Palette.body, lineSpacing = 3.0)
    Row(Modifier.fillMaxWidth().padding(bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        BarButton(Icon.CLOSE, tr("Close"), tap = close)
        Box(Modifier.weight(1f).padding(end = 44.dp), Alignment.Center) { W(name, 17.0, FontWeight.SemiBold, lines = 1, shrinkTo = 0.7) }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Caps(tr("%@ 101", name), 11.0, Palette.text2)
        W(tr("What is %@?", name), 28.0, FontWeight.SemiBold)
        W(tr(info.line), 15.0, color = Palette.body)
        if (personal != null) Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(6.dp)) { Caps(tr("For you today"), 11.0, Palette.ai); W(personal, 15.0) }
        heading(if (id == "recovery") "How is Recovery measured?" else "How it works")
        if (id == "recovery") {
            Box(Modifier.fillMaxWidth(), Alignment.Center) { RecoveryScale() }
            W(tr("Recovery is reported on a 0–100% scale:"), 16.0, color = Palette.text2)
            Band(Palette.recoveryHigh, "Green", "67–100%", "Your body is well recovered and ready to perform. A good day for a hard session.")
            Band(Palette.recoveryMid, "Yellow", "34–66%", "Your body is holding steady. Moderate effort is fine.")
            Band(Palette.recoveryLow, "Red", "0–33%", "Your body is working hard to recover. Favour rest and easy movement.")
        }
        text(info.science)
        val e = Evidence.entries.first { it.key == info.evidence }
        Row(Modifier.clearAndSetSemantics { contentDescription = e.title }, Arrangement.spacedBy(8.dp)) {
            Row(Modifier.padding(top = 6.dp), Arrangement.spacedBy(3.dp)) { for (i in 1..4) Box(Modifier.size(12.dp, 5.dp).background((if (i <= e.dots) Palette.ai else Palette.track).now, CircleShape)) }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { W(tr(e.title), 13.0, FontWeight.SemiBold); W(tr(e.note), 12.0, color = Palette.text2) }
        }
        heading("How Wateen measures it")
        text(info.method)
        Caps(tr("Read more"), 12.0, Palette.text2, Modifier.padding(top = 18.dp))
        ArticleList(learn.reading(id))
        Caps(tr("Sources"), 12.0, Palette.text2, Modifier.padding(top = 14.dp))
        Column(Modifier.fillMaxWidth().card(14.dp).padding(14.dp), Arrangement.spacedBy(10.dp)) { info.sources.forEach { Source(it) } }
        W(tr("Wateen is not a medical device. Talk to a doctor about anything that worries you."), 12.0, color = Palette.text3, modifier = Modifier.padding(top = 8.dp))
    }
}

@Composable
private fun Band(c: Tone, name: String, range: String, text: String) = Row(Modifier.height(IntrinsicSize.Min).padding(vertical = 8.dp), Arrangement.spacedBy(12.dp)) {
    Box(Modifier.width(4.dp).fillMaxHeight().background(c.now, CircleShape))
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { W(tr(name), 15.0, FontWeight.Bold, c); W(range, 13.0, FontWeight.SemiBold, Palette.text2) }
        W(tr(text), 14.0, color = Palette.body)
    }
}

/** A study; opens a search for it. */
@Composable
private fun Source(citation: String) {
    val open = LocalUriHandler.current
    LeftToRight {
        Row(Modifier.fillMaxWidth().tap { runCatching { open.openUri("https://scholar.google.com/scholar?q=" + Uri.encode(citation)) } }, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
            Glyph(Icon.BOOK, 14.dp, Palette.ai); W(citation, 13.0, color = Palette.ai, modifier = Modifier.weight(1f), asTyped = true); Glyph(Icon.ARROW_OUT, 11.dp, Palette.ai, 2.4.dp)
        }
    }
}

/** Articles as rows; they open in the browser. */
@Composable
fun ArticleList(items: List<Article>) = Column(Modifier.fillMaxWidth().card(14.dp)) {
    val open = LocalUriHandler.current
    items.forEachIndexed { i, a ->
        if (i > 0) Rule()
        Row(Modifier.fillMaxWidth().tap { runCatching { open.openUri(a.address) } }.heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 10.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) { W(tr(a.title), 15.0, FontWeight.Medium); W(tr(a.publisher), 12.5, color = Palette.text2) }
            Glyph(Icon.OPEN_OUT, 17.dp, Palette.text2)
        }
    }
}

/** LEARN MORE with VIEW ALL, then a row of cards. */
@Composable
fun LearnMore(id: String) = LearnMoreRow(Learn.of(LocalContext.current).reading(id))

@Composable
fun LearnMoreRow(items: List<Article>) = Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
    val open = LocalUriHandler.current
    val go = LocalGo.current
    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        Caps(tr("Learn more"), 12.0, Palette.text2, Modifier.semantics { heading() })
        Row(Modifier.tap { go("articles") }.heightIn(min = 36.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) { Caps(tr("View all"), 12.0); Glyph(Icon.ARROW, 14.dp, Palette.text, 1.8.dp) }
    }
    Row(Modifier.horizontalScroll(rememberScrollState()).height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
        for (a in items) Column(Modifier.width(168.dp).fillMaxHeight().tap { runCatching { open.openUri(a.address) } }.card(14.dp)) {
            Art(a.art, 168.dp, 112.dp)
            Column(Modifier.heightIn(min = 106.dp).padding(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 14.dp), Arrangement.spacedBy(6.dp)) {
                W(tr(a.publisher), 12.0, color = Palette.text2, lines = 1); W(tr(a.title), 14.5, FontWeight.SemiBold, lines = 3)
            }
        }
    }
}

/** A drawing from the app's own pictures. */
@Composable
fun picture(name: String): ImageBitmap? {
    val c = LocalContext.current
    return remember(name) {
        val file = c.assets.list("art").orEmpty().firstOrNull { it.substringBeforeLast('.') == name } ?: return@remember null
        c.assets.open("art/$file").use { BitmapFactory.decodeStream(it) }?.asImageBitmap()
    }
}

/** The middle of a full-height drawing, cropped to a small tile: its centre sits 800 down on a 1000 × 2164 picture. */
@Composable
fun Art(name: String, width: Dp, height: Dp) {
    val p = picture(name) ?: return Spacer(Modifier.size(width, height))
    Canvas(Modifier.size(width, height).clipToBounds()) {
        val w = size.width
        drawImage(p, dstOffset = IntOffset(0, (size.height / 2 - w * 0.8f).toInt()), dstSize = IntSize(w.toInt(), (w * 2.164f).toInt()), filterQuality = FilterQuality.Medium)
    }
}

/** Every article, by topic. */
@Composable
fun Articles() = InnerPage("Articles", closes = true, side = 18.dp) {
    val learn = Learn.of(LocalContext.current)
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (t in learn.topics) { Caps(tr(t.title), 12.0, Palette.text2, Modifier.padding(top = 14.dp).semantics { heading() }); ArticleList(t.items.map { learn.items.getValue(it) }) }
    }
}

/** The 0-100% recovery scale: three glowing arcs, a dashed ring with markers and its labels. */
@Composable
internal fun RecoveryScale() {
    val ink = Palette.text.now
    val about = tr("Recovery scale: red 0 to 33, yellow 34 to 66, green 67 to 100")
    val colors = listOf(hex(0xFF3B3B), hex(0xFFD93B), hex(0x4DEA3B))
    LeftToRight {
        Box(Modifier.size(270.dp).clearAndSetSemantics { contentDescription = about }) {
            Canvas(Modifier.matchParentSize()) {
                val s = size.width / 300
                fun arc(r: Float, a: Float, b: Float, c: Color, w: Float, cap: StrokeCap = StrokeCap.Butt, dash: Boolean = false) =
                    drawArc(c, a - 90, b - a, false, Offset(center.x - r * s, center.y - r * s), Size(2 * r * s, 2 * r * s), style = Stroke(w * s, cap = cap, pathEffect = if (dash) dashes(4 * s, 4 * s) else null))
                colors.forEachIndexed { i, c ->
                    val a = 3f + 120 * i; val b = a + 114
                    arc(112f, a, b, c.copy(alpha = 0.10f), 22f); arc(116f, a, b, c.copy(alpha = 0.28f), 10f); arc(121f, a, b, c, 2.6f, StrokeCap.Round)
                }
                arc(88f, 8f, 118f, hex(0x8A9097), 1.6f, dash = true); arc(88f, 122f, 352f, ink, 1.6f, dash = true)
                for ((a, white) in listOf(4 to false, 356 to true, 124 to false, 118 to true, 236 to true, 242 to false)) {
                    val rad = (a - 90) * PI.toFloat() / 180
                    drawCircle(if (white) ink else hex(0x5B6168), 4.2f * s, Offset(center.x + 88 * s * cos(rad), center.y + 88 * s * sin(rad)))
                }
            }
            val k = 0.9f
            At(135.dp, (135 - 56 * k).dp) { W("100%", 17.1, FontWeight.Bold, tint = colors[2], lines = 1) }
            At((135 - 36 * k).dp, (135 + 40 * k).dp) { W("66%", 17.1, FontWeight.Bold, tint = colors[1], lines = 1) }
            At((135 + 36 * k).dp, (135 + 40 * k).dp) { W("33%", 17.1, FontWeight.Bold, tint = colors[0], lines = 1) }
        }
    }
}

private val groups = listOf(
    "Recovery and heart" to listOf("recovery", "hrv", "restingHR", "respiratoryRate", "skinTemp", "vitals", "stress", "breathing"),
    "Sleep" to listOf("sleep", "sleepStages", "sleepScore", "sleepNeed", "naps", "sleepGoal", "alarm"),
    "Training" to listOf("strain", "strainTarget", "zones", "activities", "calories", "steps", "vo2max", "longevity"),
    "Habits and food" to listOf("nutrition", "hydration", "caffeine", "journal", "patterns", "achievements", "ramadan"),
    "Women's health" to listOf("cycle"), "Coach, labs and limits" to listOf("coach", "labs", "limits"),
)

/** Every explainer, with a search (LearnView.swift). */
@Composable
fun LearnSection() = Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
    val learn = Learn.of(LocalContext.current); val go = LocalGo.current; val words = LocalWords.current
    var typed by rememberSaveable { mutableStateOf("") }
    var open by remember { mutableStateOf<String?>(null) }
    val q = typed.trim().lowercase()
    fun has(vararg texts: String) = q.isEmpty() || texts.any { words.tr(it).lowercase().contains(q) || it.lowercase().contains(q) }
    Row(Modifier.fillMaxWidth().card(14.dp).padding(10.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Glyph(Icon.SEARCH, 18.dp, Palette.text3, 2.dp); com.wateen.app.settings.Field(typed, "Search topics", Modifier.weight(1f)) { typed = it } }
    W(tr("Short explanations of every number in Wateen, the science behind it with sources, and how sure that science is."), 13.0, color = Palette.text2)
    if (has("Strain and recovery")) LinkRow("Strain and recovery", "How the two work together, and your training zones", Icon.SYNC, Palette.activity) { go("guide/together") }
    for ((title, ids) in groups) {
        val shown = ids.filter { learn.metrics.getValue(it).let { i -> has(i.title, i.line, i.science) } }
        if (shown.isEmpty()) continue
        Title(title)
        Column(Modifier.fillMaxWidth().card(20.dp)) {
            for (id in shown) { val i = learn.metrics.getValue(id)
                Row(Modifier.fillMaxWidth().tap { open = id }.padding(16.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { W(tr(i.title), 15.0, FontWeight.SemiBold); W(tr(i.line), 12.0, color = Palette.text2, lines = 2) }
                    Glyph(Icon.FORWARD, 13.dp, Palette.text3, 2.dp)
                }
            }
        }
    }
    open?.let { id -> FullSheet { MetricSheet(id) { open = null } } }
}
