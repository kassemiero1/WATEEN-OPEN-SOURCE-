package com.wateen.app.profile

import androidx.compose.animation.core.*
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.InnerPage
import com.wateen.app.pages.LocalGo
import com.wateen.shared.health.Achievements
import com.wateen.shared.health.Badge
import com.wateen.shared.health.Badge.Kind
import kotlinx.coroutines.delay

/** Levels, streak and achievements as they are now. */
val LocalMedals = staticCompositionLocalOf { Achievements.NONE }
/** Shares an achievement's picture. */
val LocalShareBadge = staticCompositionLocalOf<(Badge) -> Unit> { {} }

private val pageStops = arrayOf(0f to Tone(0xEEF0F2, 0x20292D), .16f to Tone(0xEFF1F3, 0x1D262A), .33f to Tone(0xF2F4F5, 0x1A1D23), .55f to Tone(0xF6F7F8, 0x13161C), .78f to Tone(0xF8F9FA, 0x101319), 1f to Tone(0xF9FAFB, 0x0E1113))

@Composable
fun AchievementsPage() {
    val a = LocalMedals.current; val go = LocalGo.current
    var picked by remember { mutableStateOf<Badge.Category?>(null) }
    val stops = pageStops.map { it.first to it.second.now }.toTypedArray()
    InnerPage("Achievements", side = 0.dp, behind = { Box(Modifier.matchParentSize().background(Brush.verticalGradient(*stops))) }) {
        Row(Modifier.padding(horizontal = 16.dp).padding(top = 12.7.dp), verticalAlignment = Alignment.CenterVertically) {
            Stat(a.total, "Total"); Box(Modifier.size(1.dp, 50.dp).background(Tone(0xD5D9DC, 0x2F363B).now)); Stat(a.unique, "Unique")
        }
        val categories = Badge.Category.entries.filter { c -> a.badges.any { it.category == c } }
        Row(Modifier.fillMaxWidth().padding(top = 24.9.dp, bottom = 8.dp).horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(9.dp)) {
            for (c in listOf(null) + categories) {
                val on = c == picked
                Box(Modifier.semantics { selected = on }.tap { picked = c }.height(33.5.dp).background(if (on) Color.White else Tone(0xE4E7EA, 0x2E3338).now, RoundedCornerShape(9.5.dp)).padding(horizontal = 12.dp), Alignment.Center) {
                    W(tr(c?.title ?: "All"), 14.5, FontWeight.Medium, if (on) always(0x000000) else Palette.text, lines = 1)
                }
            }
        }
        for (c in categories.filter { picked == null || it == picked }) {
            Row(Modifier.padding(horizontal = 16.dp).padding(top = 33.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
                Caps(tr(c.title), 10.5, Tone(0x6B7076, 0x8C8F94), Modifier.semantics { heading() }, lines = 1)
                Box(Modifier.weight(1f).height(1.dp).background(Tone(0xDADDE0, 0x262A2E).now))
            }
            val rows = a.badges.filter { it.category == c }.chunked(3)
            Column(Modifier.padding(horizontal = 15.dp).padding(top = 30.dp)) {
                rows.forEachIndexed { i, row ->
                    // Rows stand 156 apart, whatever the names' length.
                    Row(Modifier.fillMaxWidth().then(if (i < rows.lastIndex) Modifier.height(156.dp) else Modifier)) {
                        for (b in row) Box(Modifier.weight(1f), Alignment.TopCenter) { BadgeCell(b, Modifier.tap(badgeTitle(b)) { go("achievement/${b.id}") }) }
                        repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
        }
    }
}

@Composable
private fun RowScope.Stat(n: Int, label: String) = Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.4.dp), Alignment.CenterHorizontally) {
    W(grouped(n.toDouble()), 27.5, FontWeight.Bold, face = Face.NUMBER); W(tr(label), 12.0, color = Tone(0x5B6168, 0xBDC4C9))
}

@Composable
fun AchievementPage(b: Badge?, close: (() -> Unit)? = null) {
    if (b == null) return InnerPage("Achievement") {}
    val share = LocalShareBadge.current; val still = LocalStill.current
    var cheer by remember { mutableIntStateOf(0) }
    val jump = remember { Animatable(1f) }
    LaunchedEffect(cheer) { if (cheer > 0) { jump.animateTo(1.12f, spring(0.5f, 430f)); jump.animateTo(1f, spring(0.5f, 430f)) } }
    val fill = remember { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(b.id) { if (!still) { delay(150); fill.animateTo(1f, tween(900, easing = EaseOut)) } }
    val glow = BadgeLook.glow(b.category, b.active)
    InnerPage("Achievement", close, closes = close != null, blurs = false, behind = { Box(Modifier.matchParentSize().background(BadgeLook.ground.now).badgeGlow(glow)) }, trailing = {
        if (b.active) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (b.earned) Box(Modifier.size(34.dp, 44.dp).tap(tr("Celebrate")) { cheer++ }, Alignment.Center) { Glyph(Icon.SPARKLES, 22.dp, Palette.text) }
            Box(Modifier.size(34.dp, 44.dp).tap(tr("Share achievement")) { share(b) }, Alignment.Center) { Glyph(Icon.SHARE, 22.dp, Palette.text, 1.7.dp) }
        }
    }) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.padding(top = 29.6.dp).fillMaxWidth().height(245.dp), Alignment.Center) {
                BadgePicture(b, 3.4f, modifier = Modifier.graphicsLayer { scaleX = jump.value; scaleY = jump.value })
                if (b.kind != Kind.STATE) BadgeNumber(b.reached, 88.0, Palette.text, Modifier.align(Alignment.TopCenter).offset(y = 173.4.dp))
            }
            W(badgeTitle(b), 23.3, FontWeight.SemiBold, modifier = Modifier.padding(top = 42.9.dp).semantics { heading() }, align = TextAlign.Center)
            W(badgeDetail(b), 12.5, color = BadgeLook.soft, modifier = Modifier.padding(top = 5.5.dp), align = TextAlign.Center)
            if (b.kind == Kind.STATE && b.earned) W(tr("Takes %@ years off your Wateen Age", decimal(kotlin.math.abs(b.years!!))), 12.5, FontWeight.SemiBold, BadgeLook.accent(b.category), Modifier.padding(top = 8.dp), align = TextAlign.Center)
            if (b.kind == Kind.MILESTONES) Progress(b, fill.value)
            if (b.active) Row(Modifier.padding(top = 32.dp).fillMaxWidth().height(39.5.dp).tap { share(b) }.background(BadgeLook.button.now, RoundedCornerShape(8.dp)), Arrangement.spacedBy(9.5.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                Glyph(Icon.SHARE, 15.dp, Palette.text, 1.5.dp); Caps(tr("Share achievement"), 10.5)
            }
            if (b.kind != Kind.STATE && b.earned) Milestones(b)
        }
    }
}

/** The last and next milestones, and how far it is between them. */
@Composable
private fun Progress(b: Badge, fill: Float) = Box(Modifier.padding(top = 25.6.dp).fillMaxWidth().background(BadgeLook.card.now, RoundedCornerShape(11.dp)).semantics(mergeDescendants = true) {}) {
    val share = (b.count - b.reached).toFloat() / maxOf(1, b.next - b.reached)
    val middle: @Composable (Modifier) -> Unit = { m ->
        Column(m, horizontalAlignment = Alignment.CenterHorizontally) {
            W(tr("%lld more", b.next - b.count), 11.5, FontWeight.SemiBold)
            Box(Modifier.padding(top = 9.dp).fillMaxWidth().height(4.dp).background(BadgeLook.track.now, CircleShape)) { Box(Modifier.fillMaxWidth(share * fill).fillMaxHeight().background(BadgeLook.accent(b.category).now, CircleShape)) }
            W(tr("until your next milestone."), 11.7, color = BadgeLook.soft, modifier = Modifier.padding(top = 8.dp), align = TextAlign.Center)
        }
    }
    if (b.reached > 0) Row(Modifier.fillMaxWidth().height(127.8.dp).padding(horizontal = 16.dp)) {
        BadgeCell(b, Modifier.width(81.dp).padding(top = 22.4.dp), text = false, number = b.reached)
        middle(Modifier.weight(1f).padding(horizontal = 7.dp).padding(top = 37.4.dp))
        BadgeCell(b, Modifier.width(81.dp).padding(top = 22.4.dp), text = false, number = b.next, locked = true)
    } else middle(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 15.6.dp, bottom = 20.4.dp))
}

/** Each milestone, or each time, with its day. */
@Composable
private fun Milestones(b: Badge) = Column(Modifier.fillMaxWidth().padding(top = 32.7.dp)) {
    W(tr("Milestones"), 23.3, FontWeight.SemiBold, modifier = Modifier.semantics { heading() })
    val numbers = if (b.kind == Kind.MILESTONES) b.stepsReached else (1..b.count).toList()
    Column(Modifier.padding(top = 49.9.dp), Arrangement.spacedBy(22.dp)) {
        for (row in numbers.chunked(3)) Row(Modifier.fillMaxWidth()) {
            for (n in row) Box(Modifier.weight(1f), Alignment.TopCenter) { BadgeCell(b, text = false, number = n, caption = b.date(n)?.let { dayMonthYear(it, isArabic) }.orEmpty()) }
            repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

/** The picture Share sends, 360 by 480: always dark. */
@Composable
fun BadgeCard(b: Badge) = androidx.compose.runtime.CompositionLocalProvider(LocalDark provides true, LocalStill provides true) {
    Box(Modifier.size(360.dp, 480.dp).background(hex(0x101315)).badgeGlow(BadgeLook.glow(b.category, true)).drawBehind { drawPath(rays(Offset(size.width / 2, 153.dp.toPx()), 320.dp.toPx()), Color.White.copy(alpha = 0.05f)) }) {
        Column(Modifier.fillMaxSize().padding(top = 48.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.fillMaxWidth().height(210.dp), Alignment.Center) {
                BadgePicture(b, 3f)
                if (b.kind != Kind.STATE) BadgeNumber(b.reached, 74.0, Palette.text, Modifier.align(Alignment.TopCenter).offset(y = 146.dp))
            }
            W(badgeTitle(b), 24.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 40.dp).padding(horizontal = 20.dp), lines = 1, shrinkTo = 0.6)
            W(badgeDetail(b), 13.0, color = always(0xC7CACC), modifier = Modifier.padding(top = 6.dp).padding(horizontal = 28.dp), align = TextAlign.Center)
            Spacer(Modifier.weight(1f))
            LeftToRight { Row(Modifier.padding(bottom = 28.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { WateenMark(18.dp); WateenName(18.0) } }
        }
    }
}
