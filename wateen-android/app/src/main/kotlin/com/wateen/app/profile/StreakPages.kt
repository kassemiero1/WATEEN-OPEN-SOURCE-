package com.wateen.app.profile

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.BigCard
import com.wateen.app.pages.InnerPage
import com.wateen.app.pages.Learn
import com.wateen.shared.health.StreakMilestones
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// StreakViews.swift: the Day streak page and the popup at each milestone.

/** Sends a line of text wherever the person chooses. */
val LocalShareText = staticCompositionLocalOf<(String) -> Unit> { {} }

/** A flame in a ring with the number under it. */
@Composable
fun StreakMedal(number: Int, reached: Boolean = true, size: Dp = 96.dp, modifier: Modifier = Modifier) = LeftToRight {
    val said = tr("%lld day milestone", number)
    Box(modifier.size(size, size * 1.15f).clearAndSetSemantics { contentDescription = said }) {
        Box(Modifier.size(size).background(Brush.radialGradient(listOf(hex(0x2A2D31), Color.Black)), CircleShape).border(2.5.dp, if (reached) Palette.streak.now else Palette.text3.now, CircleShape), Alignment.Center) {
            Box(Modifier.offset(y = size * -0.04f)) { Flame(size * 0.45f, reached) }
        }
        W("$number", size.value * 0.38, FontWeight.ExtraBold, always(0xFFFFFF), Modifier.align(Alignment.BottomCenter).offset(y = size * 0.05f), Face.NUMBER, lines = 1, shadow = Shadow(Color.Black.copy(alpha = 0.6f), Offset.Zero, 12f))
    }
}

private fun streakWords(n: Int): Pair<String, String> = when (StreakMilestones.previous(n)) {
    365 -> "A full year" to "365 days in a row. Your data now covers every season, Ramadan included."
    200 -> "Unbreakable" to "200 days. Your baselines are as personal as they get."
    100 -> "Triple digits" to "100 days straight. Patterns in Lab are now solid, not guesses."
    50 -> "Locked in" to "50 days. Wateen knows your normal well enough to spot small changes early."
    25 -> "Habit formed" to "25 days in a row. Your 30-day baselines are almost all your own now."
    10 -> "On a roll" to "Ten days straight. Consistent wear gives steadier recovery and sleep scores."
    5 -> "Warming up" to "A five-day streak complete! Consistent daily wear is linked to more movement, better sleep and a higher HRV."
    else -> "Getting started" to "Wear the band every day and night. Each day with data keeps the flame lit."
}

@Composable
fun StreakPage(now: Moment, back: (() -> Unit)? = null) {
    val a = LocalMedals.current; val share = LocalShareText.current; val open = LocalUriHandler.current
    val cal = remember(now) { Cal() }; val today = cal.startOfDay(now)
    val sunday = cal.startOfDay(today, 1 - cal.weekday(today))
    val next = StreakMilestones.next(a.streak); val before = StreakMilestones.previous(a.streak)
    val (title, body) = streakWords(a.streak)
    val line = tr("I'm on a %lld day streak with Wateen.", a.streak)
    val diary = Learn.of(LocalContext.current).items["sleepDiary"]?.address
    InnerPage("Day streak", back, trailing = { Box(Modifier.size(34.dp, 44.dp).tap(tr("Share day streak")) { share(line) }, Alignment.Center) { Glyph(Icon.SHARE, 21.dp, Palette.text, 1.8.dp) } }) {
        Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
            Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) { W(tr("Day Streak"), 30.0, FontWeight.SemiBold); W(tr("Wear your band daily"), 17.0, color = Palette.text2) }
            Row(Modifier.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Stat(if (a.streak > 0) dayMonthYear(cal.startOfDay(today, 1 - a.streak), isArabic) else "—", "Streak started")
                Box(Modifier.size(1.dp, 40.dp).background(Palette.separator.now))
                Stat("${a.best}", "Max streak")
            }
            BigCard(side = 18.dp) {
                Caps(tr("This week"), 12.0, spread = 0.12)
                Row(Modifier.padding(top = 14.dp).fillMaxWidth()) {
                    for (i in 0..6) {
                        val d = cal.startOfDay(sunday, i)
                        Column(Modifier.weight(1f), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
                            Caps(weekday(d, isArabic, true), 11.0, if (d == today) Palette.text else Palette.text2, spread = 0.12, lines = 1, shrinkTo = 0.6)
                            DayMark(d in a.worn, d >= today)
                        }
                    }
                }
            }
            BigCard(side = 18.dp) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    StreakMedal(before, a.streak >= maxOf(before, 1), 78.dp)
                    Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                        W(if (next - a.streak == 1) tr("1 more day") else tr("%lld more days", next - a.streak), 15.0, FontWeight.SemiBold)
                        Box(Modifier.fillMaxWidth().height(4.dp).background(Tone(0x787880, 0x787880, 0.16f, 0.32f).now, CircleShape)) {
                            Box(Modifier.fillMaxWidth((a.streak - before).toFloat() / maxOf(1, next - before)).fillMaxHeight().background(Palette.streak.now, CircleShape))
                        }
                        W(tr("to unlock your next milestone."), 14.0, color = Palette.text2, align = TextAlign.Center)
                    }
                    StreakMedal(next, false, 78.dp)
                }
            }
            BigCard(side = 18.dp) { W(tr(title), 18.0, FontWeight.SemiBold); W(tr(body), 15.0, color = Palette.body, modifier = Modifier.padding(top = 6.dp)) }
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).tap { share(line) }.border(1.5.dp, Palette.text.now.copy(alpha = 0.7f), CircleShape), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                Glyph(Icon.SHARE, 17.dp, Palette.text, 1.8.dp); Caps(tr("Share day streak"), 13.0)
            }
            BigCard(side = 18.dp) {
                Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    Box(Modifier.width(64.dp), Alignment.Center) { Glyph(Icon.CALENDAR, 48.dp, Palette.text3, 1.6.dp) }
                    Column(Modifier.weight(1f), Arrangement.spacedBy(6.dp)) {
                        W(tr("How streaks work"), 18.0, FontWeight.SemiBold)
                        W(tr("A day counts when the band records you that day or night. Miss a whole day and the streak starts again. Milestones: 5, 10, 25, 50, 100, 200 and 365 days."), 15.0, color = Palette.body)
                        if (diary != null) Row(Modifier.tap(tr("Opens in your browser, in English")) { runCatching { open.openUri(diary) } }.padding(top = 4.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                            Caps(tr("Learn more"), 12.0, Palette.brand, spread = 0.12); Glyph(Icon.ARROW, 16.dp, Palette.brand, 2.dp)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RowScope.Stat(value: String, label: String) = Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) { W(value, 17.0, FontWeight.Bold); W(tr(label), 15.0, color = Palette.text2) }

@Composable
private fun DayMark(worn: Boolean, ahead: Boolean) {
    val c = Palette.text3.now
    if (worn) Box(Modifier.size(40.dp), Alignment.Center) { Flame(24.dp) }
    else if (ahead) Canvas(Modifier.size(40.dp)) { drawCircle(c, style = Stroke(1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx())))) }
    else Box(Modifier.size(40.dp).border(1.5.dp, c, CircleShape), Alignment.Center) { Glyph(Icon.CLOSE, 14.dp, Palette.text2, 3.dp) }
}

/** At a new milestone, once. */
@Composable
fun StreakPopup(milestone: Int, now: Moment, close: () -> Unit) {
    var info by remember { mutableStateOf(false) }
    val still = LocalStill.current; val feel = LocalHapticFeedback.current
    val pop = remember { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(Unit) { if (!still) { feel.performHapticFeedback(HapticFeedbackType.Confirm); pop.animateTo(1f, spring(0.6f, 110f)) } }
    val (title, body) = streakWords(milestone)
    com.wateen.app.pages.FixedSheet(close) {
        if (info) StreakPage(now) { info = false }
        else Column(Modifier.fillMaxSize().padding(horizontal = 20.dp).padding(top = 14.dp).aboveNavigation().padding(bottom = 20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            com.wateen.app.pages.BarButton(Icon.CLOSE, tr("Close"), Modifier.align(Alignment.Start), close)
            Spacer(Modifier.weight(1f))
            StreakMedal(milestone, size = 150.dp, modifier = Modifier.graphicsLayer { val s = 0.6f + 0.4f * pop.value; scaleX = s; scaleY = s; alpha = pop.value.coerceIn(0f, 1f) })
            W(tr("%lld day streak", milestone), 28.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 18.dp))
            W(tr(title), 18.0, FontWeight.SemiBold, modifier = Modifier.padding(top = 18.dp))
            W(tr(body), 16.0, color = Palette.text2, modifier = Modifier.padding(horizontal = 24.dp).padding(top = 6.dp), align = TextAlign.Center)
            Spacer(Modifier.weight(1f))
            Column(verticalArrangement = Arrangement.spacedBy(18.dp)) { Wide { SecondaryButton("Learn more") { info = true } }; Wide { PrimaryButton("Keep my streak", onClick = close) } }
        }
    }
}

/** Makes a button as wide as the page. */
@Composable
internal fun Wide(button: @Composable () -> Unit) = Box(Modifier.fillMaxWidth(), propagateMinConstraints = true) { button() }
