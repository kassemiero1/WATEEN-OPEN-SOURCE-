package com.wateen.app.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.InnerPage
import com.wateen.shared.health.BandLevel
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

// LevelsKit.swift: thirty levels, each a band-shaped plate; from Bronze up in rings with stars.

private class LevelMetal(faceTop: Long, faceBottom: Long, lug: Long, claspLight: Long, claspDark: Long, strap: Long, ring: Long) {
    val faceTop = hex(faceTop); val faceBottom = hex(faceBottom); val lug = hex(lug); val claspLight = hex(claspLight); val claspDark = hex(claspDark); val strap = hex(strap); val ring = hex(ring)
    companion object {
        private fun flat(top: Long, bottom: Long, ring: Long) = LevelMetal(top, bottom, top, top, bottom, bottom, ring)
        fun of(l: BandLevel, locked: Boolean) = if (locked) when (l.tierIndex) {
            in 0..4 -> flat(0x32373C, 0x2A2E33, 0x2A2E33); 5 -> flat(0x342C28, 0x2E241F, 0x2D2928); 6 -> flat(0x25282E, 0x2C2F33, 0x2A2D31)
            7 -> flat(0x2E291D, 0x2A2518, 0x322D1D); 8 -> flat(0x353436, 0x313032, 0x35383C); else -> flat(0x27383F, 0x27383F, 0x27393F)
        } else when (l.tierIndex) {
            0 -> LevelMetal(0x2D2D2D, 0x222222, 0x3A3A39, 0x252525, 0x060606, 0x2B2B2B, 0x3A3A39)
            1 -> LevelMetal(0x353436, 0x303538, 0x8B8E92, 0x7A7B7D, 0x5D5D5D, 0x37383C, 0x8B8E92)
            2 -> LevelMetal(0x393738, 0x494546, 0x8D8E90, 0x7F7B7C, 0x5A5C5C, 0x51484D, 0x8D8E90)
            3 -> LevelMetal(0x444243, 0x575354, 0x908D8F, 0x878688, 0x5F5B5C, 0x554E4E, 0x908D8F)
            4 -> LevelMetal(0x5E6670, 0x48505A, 0xA9B0B8, 0x9AA1A9, 0x6C737B, 0x4A5058, 0xA9B0B8)
            5 -> LevelMetal(0x7A5540, 0x5A3B2A, 0xB08870, 0xA07A62, 0x6E4E3C, 0x5A4032, 0x8C6450)
            6 -> LevelMetal(0x8E949B, 0x6A7078, 0xC8CDD2, 0xB9BEC4, 0x878C92, 0x5E636A, 0xA9AFB6)
            7 -> LevelMetal(0x9C7F3E, 0x735C28, 0xD8BF7A, 0xCCB06A, 0x977C3C, 0x6A5528, 0xC9A859)
            8 -> LevelMetal(0x9A9CA2, 0x76787E, 0xDADDE2, 0xC9CCD2, 0x9A9DA3, 0x6E7076, 0xD5D8DD)
            else -> LevelMetal(0x5FB8CC, 0x2E7F93, 0x8FD6E4, 0x8FD6E4, 0x2E7F93, 0x2E7F93, 0x6FC6D8)
        }
    }
}

/** A padlock: a round body with a keyhole line and the shackle above it. */
private fun lock(at: Offset, w: Float, h: Float) = Path().apply {
    val cx = at.x + w / 2; val cy = at.y + h - w / 2; val s = w * 0.62f; val shoulder = cy - w * 0.42f
    addOval(Rect(Offset(cx, cy), w / 2))
    moveTo(cx - s / 2, shoulder); lineTo(cx - s / 2, at.y + s / 2); arcTo(Rect(Offset(cx, at.y + s / 2), s / 2), 180f, 180f, false); lineTo(cx + s / 2, shoulder)
    moveTo(cx, cy - w * 0.12f); lineTo(cx, cy + w * 0.1f)
}

private fun DrawScope.box(brush: Brush, x: Float, y: Float, w: Float, h: Float, top: Float = 0f, bottom: Float = 0f) =
    drawPath(Path().apply { addRoundRect(RoundRect(Rect(Offset(x, y), Size(w, h)), CornerRadius(top), CornerRadius(top), CornerRadius(bottom), CornerRadius(bottom))) }, brush)

/** The band seen from the front, with the level's number. [size] is its width; it is 1.6 times as tall. */
@Composable
fun LevelPlate(level: Int, size: Dp = 28.dp, locked: Boolean = false, modifier: Modifier = Modifier) = LeftToRight {
    val m = remember(level, locked) { LevelMetal.of(BandLevel(level), locked) }
    Box(modifier.size(size, size * 1.6f).clearAndSetSemantics {}, Alignment.TopCenter) {
        Canvas(Modifier.fillMaxSize()) {
            val w = this.size.width; val h = this.size.height
            fun down(a: Color, b: Color, y: Float, tall: Float) = Brush.verticalGradient(listOf(a, b), y, y + tall)
            if (!locked) for (i in 1..5) { val g = w * 0.022f * i; drawRoundRect(Color.Black.copy(alpha = 0.05f), Offset(-g, w * 0.05f - g + h * 0.02f), Size(w + 2 * g, h * 0.96f + 2 * g), CornerRadius(w * 0.09f + g)) }
            // The metal edges, a little wider than the face; the strap; the face; the clasp.
            box(down(m.lug, m.lug.copy(alpha = 0.7f), h * 0.06f, h * 0.68f), 0f, h * 0.06f, w, h * 0.68f, w * 0.07f, w * 0.07f)
            box(SolidColor(m.strap), w * 0.05f, h * 0.84f, w * 0.9f, h * 0.16f, 0f, w * 0.12f)
            box(down(m.faceTop, m.faceBottom, 0f, h * 0.76f), w * 0.06f, 0f, w * 0.88f, h * 0.76f, w * 0.09f)
            val clasp = Rect(Offset(w * 0.02f, h * 0.7f), Size(w * 0.96f, h * 0.15f))
            drawRect(Brush.linearGradient(0f to m.claspLight, 0.45f to m.claspDark, 0.55f to m.claspLight, 1f to m.claspDark, start = clasp.topLeft, end = clasp.bottomRight), clasp.topLeft, clasp.size)
            if (locked) drawPath(lock(Offset(w * 0.19f, h * 0.42f - w * 0.4f), w * 0.62f, w * 0.8f), Color.White, style = Stroke(maxOf(1.dp.toPx(), w * 0.045f), cap = StrokeCap.Round))
        }
        if (!locked) {
            Box(Modifier.offset(y = size * (1.6f * 0.37f - 0.4f)).height(size * 0.8f), Alignment.Center) { W("$level", size.value * 0.68, FontWeight.Bold, always(0xFFFFFF), Modifier.wrapContentSize(unbounded = true), lines = 1) }
            if (size >= 22.dp) Box(Modifier.offset(y = size * 1.6f * 0.7f).height(size * 1.6f * 0.15f), Alignment.Center) { W("WATEEN", size.value * 0.17, FontWeight.SemiBold, always(0x000000, 0.28f), Modifier.wrapContentSize(unbounded = true), lines = 1) }
        }
    }
}

private fun star(c: Offset, r: Float) = Path().apply {
    for (i in 0 until 10) { val a = i * Math.PI / 5 - Math.PI / 2; val d = if (i % 2 == 0) r else r * 0.42f; val x = c.x + cos(a).toFloat() * d; val y = c.y + r * 0.1f + sin(a).toFloat() * d; if (i == 0) moveTo(x, y) else lineTo(x, y) }
    close()
}

private val behindStars = Tone(0xFFFFFF, 0x111214)

/** The plate, or Diamond's gem, in its rings and stars. */
@Composable
fun LevelBadge(level: Int, locked: Boolean) = LeftToRight {
    val tier = BandLevel(level).tierIndex; val m = remember(level, locked) { LevelMetal.of(BandLevel(level), locked) }
    val edge = behindStars.now
    Box(Modifier.size(86.dp).clearAndSetSemantics {}, Alignment.Center) {
        if (tier >= 5) Canvas(Modifier.fillMaxSize()) {
            val stars = tier - 4; val line = 1.2.dp.toPx()
            fun ring(d: Dp, width: Float = line, alpha: Float = 1f) = drawCircle(m.ring, d.toPx() / 2, alpha = alpha, style = Stroke(width))
            if (tier <= 6) {
                // Open at the bottom, where the stars sit.
                val gap = 360 * (stars * 0.075f + 0.05f); val d = 67.dp.toPx()
                drawArc(m.ring, 90 + gap / 2, 360 - gap, false, center - Offset(d / 2, d / 2), Size(d, d), style = Stroke(line))
            } else { ring(81.dp); if (tier == 9) ring(85.dp, line * 0.8f, 0.7f); ring(59.dp) }
            for (i in 0 until stars) {
                val off = i - (stars - 1) / 2.0
                val r = (if (stars <= 2) 7.5.dp else if (abs(off) < 1) 9.5.dp else 7.dp).toPx() / 2
                val a = Math.PI / 2 - off * 0.27
                val s = star(center + Offset(cos(a).toFloat(), sin(a).toFloat()) * 34.dp.toPx(), r)
                drawPath(s, edge, style = Stroke(2.5.dp.toPx())); drawPath(s, m.ring)
            }
            if (tier == 9) {
                val w = 50.dp.toPx(); val h = 42.dp.toPx(); val x = center.x - w / 2; val y = center.y - h / 2
                drawPath(Path().apply { moveTo(x + w * 0.15f, y); lineTo(x + w * 0.85f, y); lineTo(x + w, y + h * 0.34f); lineTo(x + w / 2, y + h); lineTo(x, y + h * 0.34f); close() }, if (locked) m.faceTop else m.ring)
                if (locked) drawPath(lock(center + Offset(-8.75.dp.toPx(), -9.25.dp.toPx()), 17.5.dp.toPx(), 22.5.dp.toPx()), Color.White, style = Stroke(1.3.dp.toPx(), cap = StrokeCap.Round))
            }
        }
        if (tier < 9) LevelPlate(level, 28.dp, locked) else if (!locked) W("$level", 20.0, FontWeight.Bold, always(0xFFFFFF), Modifier.offset(y = (-4).dp), lines = 1)
    }
}

private val header = Tone(0xF3F4F6, 0x181D22)
private val grid = Tone(0xFFFFFF, 0x111214)
private val dim = always(0x595C60)
private val soft = always(0x888B8F)

@Composable
fun LevelsPage() {
    val a = LocalMedals.current; val level = a.level
    var info by remember { mutableStateOf(false) }
    val top = header.now
    InnerPage("Levels", side = 0.dp, behind = { Box(Modifier.matchParentSize().background(grid.now)) }, bar = top, titleView = {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { Caps(tr("Levels"), 13.0); Glyph(Icon.HELP, 19.dp, soft, 1.6.dp, Modifier.tap(tr("About levels")) { info = true }) }
    }) {
        // The header's colour carries on above it.
        Column(Modifier.fillMaxWidth().drawBehind { drawRect(top, Offset(0f, -2000.dp.toPx()), Size(size.width, size.height + 2000.dp.toPx())) }.padding(bottom = 14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            LevelPlate(level.number, 57.dp, modifier = Modifier.padding(top = 49.dp))
            Caps(tr(level.tier), 12.0, dim, Modifier.padding(top = 49.dp))
            Caps(tr("Level %lld", level.number), 17.0, modifier = Modifier.padding(top = 6.dp))
            level.nextNeeded?.let { next ->
                Row(Modifier.padding(horizontal = 49.dp).padding(top = 4.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                    LevelPlate(level.number, 13.dp)
                    Box(Modifier.weight(1f).height(8.dp).background(Tone(0xD9DCE0, 0x14171B).now, CircleShape).border(0.5.dp, Tone(0xC4C8CD, 0x000000).now, CircleShape)) {
                        Box(Modifier.fillMaxWidth(((a.nights - level.needed).toFloat() / maxOf(1, next - level.needed)).coerceAtMost(1f)).fillMaxHeight().background(Palette.text.now, CircleShape))
                    }
                    LevelPlate(level.number + 1, 13.dp)
                }
                val left = next - a.nights
                W(tr(if (left == 1) "%lld more Recovery to Level %lld" else "%lld more Recoveries to Level %lld", left, level.number + 1), 13.0, color = soft, modifier = Modifier.padding(top = 3.dp))
            }
        }
        Column(Modifier.fillMaxWidth().padding(top = 11.dp, bottom = 20.dp), Arrangement.spacedBy(18.dp)) {
            for (row in (1..30).chunked(3)) Row(Modifier.fillMaxWidth(), Arrangement.Center) {
                for (n in row) {
                    val l = BandLevel(n); val done = n <= level.number
                    Column(Modifier.width(123.5.dp).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
                        Box(Modifier.height(84.dp), Alignment.Center) { LevelBadge(n, !done) }
                        Caps(tr(l.tier), 10.0, dim, Modifier.padding(top = 9.dp), lines = 1)
                        Caps(tr("Level %lld", n), 12.5, if (done) Palette.text else dim, Modifier.padding(top = 5.dp), lines = 1)
                        W(if (n == 1) tr("From day one") else tr("%lld Recoveries", l.needed), 12.5, color = if (done) soft else dim, modifier = Modifier.padding(top = 5.dp), lines = 1)
                    }
                }
            }
        }
    }
    if (info) Question("Levels", "Every night you sleep with the band is a Recovery, and Recoveries raise your level. Levels reward wearing the band, not hard training.", "OK", false, { info = false }, single = true) {}
}
