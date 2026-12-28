package com.wateen.app.ai

import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.LinearGradientShader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.toClipEntry
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wateen.app.design.*
import com.wateen.app.settings.LocalChoices
import com.wateen.shared.ai.Coach
import com.wateen.shared.ai.CoachBlock
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.sin

// How Coach writes: CoachStreaming.swift and CoachBubble.

val standardLines = listOf("Reviewing your latest numbers…", "Sifting for relevant signals…", "Bringing in what I remember about you…", "Checking your sleep and recovery…", "Putting it together…")
val outlookLines = standardLines.dropLast(1) + "Writing your outlook…"

/** One line painted with a gradient. */
@Composable
fun Painted(text: String, size: Double, weight: FontWeight, brush: Brush) {
    val scale = LocalDensity.current.fontScale
    BasicText(if (LocalWords.current.arabicDigits) arabicIndic(text) else text, style = TextStyle(brush = brush, fontSize = (size / scale).sp, fontWeight = weight, fontFamily = if (isArabic) FontFamily.Default else LocalFonts.current.text))
}

/** Seconds since it came on screen, every frame. */
@Composable
private fun seconds(): State<Double> {
    val t = remember { mutableDoubleStateOf(0.0) }
    LaunchedEffect(Unit) { var from = 0L; while (true) withInfiniteAnimationFrameNanos { if (from == 0L) from = it; t.doubleValue = (it - from) / 1e9 } }
    return t
}

/** Dots, then what Coach is doing, typed in with a light passing over it. */
@Composable
fun ThinkingStatus(lines: List<String> = standardLines, centred: Boolean = false) {
    val name = tr("Thinking…"); val words = lines.map { tr(it) }
    Box(Modifier.fillMaxWidth().heightIn(min = 22.dp).clearAndSetSemantics { contentDescription = name }, if (centred) Alignment.Center else Alignment.CenterStart) {
        if (LocalStill.current) return@Box W(words.first(), 15.0, color = Palette.text2)
        val t by seconds()
        if (t < 1.3) Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            for (i in 0..2) Box(Modifier.size(6.dp).alpha((0.3 + 0.7 * maxOf(0.0, sin((t * 2.4 - i * 0.35) * PI))).toFloat()).background(Palette.text2.now, CircleShape))
        } else {
            val u = t - 1.3; val i = minOf(words.size - 1, (u / 3.6).toInt())
            Sheen(words[i].take(maxOf(1, ((u - i * 3.6) * 42).toInt())), t)
        }
    }
}

/** One line with a light crossing it again and again. */
@Composable
fun Shimmer(text: String) { if (LocalStill.current) W(text, 15.0, color = Palette.text2, lines = 1) else { val t by seconds(); Sheen(text, t) } }

@Composable
private fun Sheen(text: String, t: Double) {
    val s = ((t / 1.8) % 1 * 1.6 - 0.3).toFloat().let { if (isArabic) 1 - it else it }
    val dim = Palette.text2.now; val lit = Palette.text.now
    val brush = object : ShaderBrush() {
        override fun createShader(size: Size) = LinearGradientShader(Offset(size.width * (s - 0.25f), 0f), Offset(size.width * (s + 0.25f), 0f), listOf(dim, lit, dim))
    }
    BasicText(text, style = TextStyle(brush = brush, fontSize = 15.sp, fontFamily = if (isArabic) FontFamily.Default else LocalFonts.current.text), maxLines = 1)
}

/**
 * The answer as it arrives, shown at a steady pace a little behind what has come in; the newest words fade up.
 * [whole]: the model has finished, so the rest comes quicker.
 */
@Composable
fun StreamingReply(text: String, whole: Boolean) {
    val new = LocalChoices.current.newDesign
    if (LocalStill.current) return Laid(text, new)
    val now by rememberUpdatedState(text); val end by rememberUpdatedState(whole)
    var shown by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) {
        var at = 0.0; var last = 0L
        while (true) withInfiniteAnimationFrameNanos {
            val dt = if (last == 0L) 0.0 else minOf(0.1, (it - last) / 1e9); last = it
            at = minOf(now.length.toDouble(), at + maxOf(if (end) 160.0 else 70.0, (now.length - at) * 2.5) * dt); shown = at.toInt()
        }
    }
    val n = minOf(shown, text.length)
    Laid(text.take(n), new, if (n < text.length || !whole) 28 else 0)
}
@Composable
private fun Laid(text: String, new: Boolean, fade: Int = 0) = if (new) NewAnswer(text, false, fade) else CoachText(text, fade)

/** The answer laid out: headings, paragraphs with bold figures, bullets. [fade]: how many of the last letters are still coming up. */
@Composable
fun CoachText(text: String, fade: Int = 0) = CoachBlocks(remember(text) { CoachBlock.parse(text) }, fade)

/** [numbered]: points stand beside a number. [first]: the answer starts here, so its heading is the larger one. */
@Composable
internal fun CoachBlocks(blocks: List<CoachBlock>, fade: Int, numbered: Boolean = false, first: Boolean = true) = SelectionContainer {
    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(16.dp)) {
        for ((i, b) in blocks.withIndex()) {
            val tail = if (i == blocks.lastIndex) fade else 0
            when (b) {
                is CoachBlock.Heading -> Rich(b.text, if (i == 0 && first) (if (numbered) 24.0 else 22.0) else 19.0, FontWeight.SemiBold, 0.0, tail, Modifier.padding(top = if (i == 0) 0.dp else 6.dp))
                is CoachBlock.Paragraph -> Rich(b.text, 17.0, FontWeight.Normal, 8.0, tail)
                is CoachBlock.Bullet -> if (numbered) Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { PointNumber(b.mark); Rich(b.text, 17.0, FontWeight.Normal, 6.0, tail, Modifier.weight(1f).padding(top = 1.dp)) } else Row(Modifier.padding(start = 18.dp), Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.widthIn(min = 14.dp).alignByBaseline(), Alignment.CenterEnd) { W(b.mark, 17.0, FontWeight.Bold) }
                    Rich(b.text, 17.0, FontWeight.Normal, 8.0, tail, Modifier.weight(1f).alignByBaseline())
                }
            }
        }
    }
}

@Composable
private fun Rich(text: String, size: Double, weight: FontWeight, spacing: Double, fade: Int, modifier: Modifier = Modifier) {
    val ink = Palette.text.now; val digits = LocalWords.current.arabicDigits
    val line = remember(text, fade, ink, digits) {
        buildAnnotatedString {
            for (s in CoachBlock.spans(if (digits) arabicIndic(text) else text)) withStyle(SpanStyle(fontWeight = if (s.bold) FontWeight.Bold else null, fontStyle = if (s.italic) FontStyle.Italic else null)) { append(s.text) }
            val k = minOf(fade, length)
            for (j in 0 until k) addStyle(SpanStyle(ink.copy(alpha = 1 - 0.85f * (j + 1) / k)), length - k + j, length - k + j + 1)
        }
    }
    val scale = LocalDensity.current.fontScale
    BasicText(line, modifier, TextStyle(ink, (size / scale).sp, weight, fontFamily = if (isArabic) FontFamily.Default else LocalFonts.current.text, lineHeight = ((size * 1.2 + spacing) / scale).sp, textDirection = TextDirection.Content))
}

/** A message: yours in a bubble, Coach's as large plain text with copy and thumbs. [live]: still arriving. */
@Composable
fun Bubble(m: Said, live: Boolean = false, whole: Boolean = true, numbers: Boolean = false) {
    val new = LocalChoices.current.newDesign
    if (m.mine) return Row(Modifier.fillMaxWidth().padding(start = 48.dp), Arrangement.End) {
        SelectionContainer { Box(Modifier.background(Palette.text.now.copy(alpha = 0.12f), if (new) RoundedCornerShape(20.dp, 20.dp, 6.dp, 20.dp) else RoundedCornerShape(20.dp)).padding(horizontal = 16.dp, vertical = 11.dp)) { W(m.text, 16.0) } }
    }
    val coach = LocalCoach.current; val clip = LocalClipboard.current; val scope = rememberCoroutineScope()
    val feel = LocalHapticFeedback.current
    fun rate(good: Boolean) { feel.performHapticFeedback(HapticFeedbackType.SegmentTick); coach.rate(good) }
    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) {
        if (live) { StreamingReply(m.text, whole); if (numbers && whole) AnswerNumbers(m.text) } else if (new) NewAnswer(m.text, numbers) else CoachText(m.text)
        if (!live || whole) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            @Composable fun key(icon: Icon, name: String, tap: () -> Unit) = Box(Modifier.size(32.dp).offset(x = (-7).dp).tap(tr(name), onClick = tap), Alignment.Center) { Glyph(icon, 17.dp, Palette.text2, 1.5.dp) }
            key(Icon.COPY, "Copy") { scope.launch { clip.setClipEntry(android.content.ClipData.newPlainText("Coach", m.text).toClipEntry()) } }
            key(Icon.THUMB_UP, "Good answer") { rate(true) }
            key(Icon.THUMB_DOWN, "Bad answer") { rate(false) }
        }
        if (Coach.foreign(m.text)) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Glyph(Icon.BUBBLE, 15.dp, Palette.caution); W(tr("This model mixed in another language. For better Arabic, pick another model in Settings > AI."), 12.0, color = Palette.caution)
        }
    }
}

/** The memory pages' colours: indigo-to-slate cards with a blue-violet accent. */
object MemoryLook {
    private val from = Tone(0xE6E7F5, 0x262743); private val to = Tone(0xE3EBF0, 0x1F2A36)
    val card: Brush @Composable get() = Brush.linearGradient(listOf(from.now, to.now).let { if (isArabic) it.reversed() else it })
    val accent = Tone(0x5B57C8, 0x8C9BFF)
    val chip = Tone(0xD5D8F2, 0x2E3A66)
}

private val panelTop = Tone(0xF3F2F8, 0x171A24); private val panelEnd = Tone(0xF7F8F9, 0x080A0C); private val panelLight = Tone(0xDCD3F4, 0x3B2F70)
/** The panel's ground: a soft violet light from the corner. */
@Composable
fun Modifier.panelGround(): Modifier {
    val a = panelTop.now; val b = panelEnd.now; val c = panelLight.now; val right = isArabic
    return drawBehind {
        drawRect(Brush.verticalGradient(listOf(a, b)))
        drawRect(Brush.radialGradient(listOf(c.copy(alpha = 0.75f), c.copy(alpha = 0f)), Offset(if (right) size.width else 0f, 0f), 460.dp.toPx()))
    }
}
