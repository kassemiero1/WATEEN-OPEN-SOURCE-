package com.wateen.app.profile

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.picture
import com.wateen.app.pages.iconOf
import com.wateen.shared.health.Badge
import com.wateen.shared.health.Badge.Category
import com.wateen.shared.health.Badge.Kind
import com.wateen.shared.health.Badge.Outline

// AchievementsKit.swift: Wateen's own medals. The pictures are the iPhone app's files (Tools/badge-art).

object BadgeLook {
    fun accent(c: Category) = when (c) {
        Category.SLEEP -> Palette.sleep; Category.RECOVERY -> Tone(0x11A904, 0x16EC06); Category.STRAIN -> Tone(0x0077CC, 0x299CEE)
        Category.HEALTHSPAN -> Tone(0x1E8C83, 0x3FC1B5); Category.ACTIVITIES -> Tone(0x5F57D6, 0x9A93F5); Category.OTHER -> Tone(0xB8621F, 0xF0A35A)
    }
    fun glow(c: Category, active: Boolean) = if (!active) Tone(0xCDD0D4, 0x5B5C5E) else when (c) {
        Category.SLEEP -> Tone(0xBACDDC, 0x3C5A72); Category.RECOVERY -> Tone(0xB5E8AE, 0x16930D); Category.STRAIN -> Tone(0xB3D6F0, 0x075B94)
        Category.OTHER -> Tone(0xF3D5B8, 0x7A4415); Category.HEALTHSPAN -> Tone(0xB5E3DE, 0x1F6C66); Category.ACTIVITIES -> Tone(0xCFCCF2, 0x3B3590)
    }
    val ground = Tone(0xF4F5F7, 0x101315)
    val card = Tone(0xFFFFFF, 0x191C20)
    val button = Tone(0xE6E8EB, 0x222529)
    val track = Tone(0xD5D9DC, 0x404347)
    val name = Tone(0x1B1E21, 0xDEE1E5)
    val soft = Tone(0x5B6168, 0xC5C8CC)
}

/** The frame, richer the further you get. */
enum class Metal(val title: String) {
    STEEL("Locked"), BRONZE("Bronze medal"), SILVER("Silver medal"), GOLD("Gold medal"), DIAMOND("Diamond medal");
    companion object {
        fun of(b: Badge, number: Int = b.reached) = when (b.kind) {
            Kind.STATE -> GOLD
            Kind.TIMES -> if (number >= 10) DIAMOND else GOLD
            Kind.MILESTONES -> if (number >= 500) DIAMOND else if (number >= 100) GOLD else if (number >= 25) SILVER else BRONZE
        }
    }
}

private val Outline.box get() = when (this) { Outline.HEXAGON -> 62 to 68; Outline.SHIELD -> 60 to 68; Outline.DIAMOND -> 70 to 70; Outline.SEAL -> 66 to 66; else -> 68 to 68 }

/** The picture behind an activity's own symbol. */
private fun scene(id: String) = "act-" + when (id) {
    "padel", "tennis", "squash", "badminton", "tabletennis", "basketball", "volleyball", "handball" -> "court"
    "football", "golf", "cricket", "baseball", "americanfootball", "rugby", "hockey", "archery", "horse" -> "field"
    "walk", "run", "cycle", "sprint", "tawaf", "skating" -> "road"
    "hike", "trailrun", "climbing", "sandboard" -> "mountain"
    "swim", "openwater", "surf", "kayak", "paddle", "diving", "sailing", "rowing" -> "water"
    "boxing", "kickboxing", "martial", "wrestling", "fencing" -> "ring"
    "skiing", "snowboard", "coldplunge" -> "snow"
    "yoga", "stretch", "mobility", "pilates", "dance", "aerobics", "taichi", "meditation", "breathwork" -> "studio"
    "sauna", "hotbath", "coldshower", "massage", "physio" -> "spa"
    "housework", "gardening", "kids" -> "home"
    else -> "gym"
}

@Composable
fun badgeTitle(b: Badge) = tr(b.title)
@Composable
fun badgeDetail(b: Badge) = b.detailArg?.let { tr(b.detail, tr(it)) } ?: tr(b.detail)

private val dimmed = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0.12f) })

/** The medal. Locked, it is dimmed in steel with a small lock on its shoulder. Rays and laurels reach past the frame. */
@Composable
fun BadgePicture(b: Badge, scale: Float = 1f, locked: Boolean = false, number: Int = b.reached, modifier: Modifier = Modifier) = LeftToRight {
    val (w, h) = b.outline.box
    val lit = b.earned && !locked
    val metal = if (lit) Metal.of(b, number) else Metal.STEEL
    val activity = b.category == Category.ACTIVITIES
    Box(modifier.size((w * scale).dp, (h * scale).dp).clearAndSetSemantics {}, Alignment.Center) {
        val whole = Modifier.requiredSize((100 * scale).dp)
        picture("medal-${b.outline.name.lowercase()}-${metal.name.lowercase()}")?.let { Image(it, null, whole) }
        Box(whole.alpha(if (lit) 1f else 0.42f), Alignment.Center) {
            picture("badge-${if (activity) scene(b.id.removePrefix("activity-")) else b.id}")?.let { Image(it, null, Modifier.matchParentSize(), colorFilter = if (lit) null else dimmed) }
            if (activity) {
                val at = Modifier.offset(y = (-2 * scale).dp)
                Glyph(iconOf(b.symbol), (31 * scale).dp, always(0x000000, 0.45f), (2.2 * scale).dp, at.offset(y = (1.2 * scale).dp))
                Glyph(iconOf(b.symbol), (31 * scale).dp, always(0xFFF3D3), (2.2 * scale).dp, at)
            }
        }
        if (!lit) Box(Modifier.offset((w / 2f * scale - 6 * scale).dp, (-h / 2f * scale + 9 * scale).dp).size((16 * scale).dp).background(hex(0x23272B), CircleShape).border((0.9 * scale).dp, hex(0x6A7078), CircleShape), Alignment.Center) {
            Glyph(Icon.LOCK, (8.6 * scale).dp, always(0xD5D9DD), (1.4 * scale).dp)
        }
    }
}

/** The number on the medal's bottom edge, with a soft edge so it reads on any picture. */
@Composable
fun BadgeNumber(n: Int, size: Double, color: Tone, modifier: Modifier = Modifier) = W(grouped(n.toDouble()), size, FontWeight.Bold, color, modifier.wrapContentSize(unbounded = true), Face.NUMBER, lines = 1,
    shadow = Shadow(Tone(0xFFFFFF, 0x000000, 0.9f, 0.9f).now, Offset(0f, (size / 40).toFloat()), (size * 0.36).toFloat()))

/** A list cell: the medal, its number, name and progress; or a milestone with its [caption]. */
@Composable
fun BadgeCell(b: Badge, modifier: Modifier = Modifier, text: Boolean = true, number: Int? = null, locked: Boolean = false, caption: String? = null) {
    val lit = b.earned && !locked
    val shown = number ?: if (b.kind == Kind.STATE) null else b.reached
    val said = (if (text) badgeTitle(b) else caption.orEmpty()) + ", " + (shown?.let { "$it" } ?: tr(if (b.earned) "Earned" else "Locked"))
    Column(modifier.clearAndSetSemantics { contentDescription = said }, horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.height(70.dp), Alignment.Center) {
            BadgePicture(b, locked = locked, number = number ?: b.reached)
            if (shown != null) BadgeNumber(shown, 34.0, if (lit || number != null) Palette.text else Tone(0x6E7277, 0x8E9093), Modifier.align(Alignment.TopCenter).offset(y = 51.dp))
        }
        if (caption != null) W(caption, 11.8, color = Tone(0x5B6168, 0xBEC1C3), modifier = Modifier.padding(top = 27.dp), lines = 1)
        if (text) {
            W(badgeTitle(b), 12.5, FontWeight.SemiBold, BadgeLook.name, Modifier.widthIn(max = 102.dp).padding(top = 24.9.dp), align = TextAlign.Center, lineSpacing = 2.8)
            if (b.kind == Kind.MILESTONES && b.count > b.reached) Row(Modifier.padding(top = 3.dp)) { W(grouped(b.count.toDouble()), 11.5, FontWeight.Bold); W(" " + tr("of %lld", b.next), 11.5) }
        }
    }
}

/** An ellipse of light from the top, fading out. */
@Composable
fun Modifier.badgeGlow(color: Tone): Modifier {
    val c = color.now
    return drawBehind {
        val wide = maxOf(800.dp.toPx(), size.width * 2) / 2; val high = 320.dp.toPx()
        drawContext.transform.let { t -> drawContext.canvas.save(); t.scale(1f, high / wide, Offset(size.width / 2, 0f)) }
        drawRect(Brush.radialGradient(listOf(c, c.copy(alpha = 0f)), Offset(size.width / 2, 0f), wide), size = size.copy(height = size.height * wide / high))
        drawContext.canvas.restore()
    }
}

/** Rays from the middle, every other wedge. */
fun rays(center: Offset, reach: Float) = Path().apply {
    for (i in 0 until 18) {
        val a = i / 18f * 2 * Math.PI.toFloat(); val b = a + Math.PI.toFloat() / 18
        moveTo(center.x, center.y); lineTo(center.x + kotlin.math.cos(a) * reach, center.y + kotlin.math.sin(a) * reach); lineTo(center.x + kotlin.math.cos(b) * reach, center.y + kotlin.math.sin(b) * reach); close()
    }
}
