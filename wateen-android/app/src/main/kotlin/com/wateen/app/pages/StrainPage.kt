package com.wateen.app.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.home.PendingNote
import com.wateen.app.settings.LocalChoices
import com.wateen.app.settings.StepRow
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded

// StrainPage.swift, StrainTarget.swift, StrainPlanSheet.swift, MovementCard.swift.

/** What the Strain page shows for one day. [label] is null for today. [history]: the 30 days before. */
data class StrainReading(
    val now: Moment, val label: Moment? = null, val strain: Double? = null, val score: StrainScore? = null, val recovery: Int? = null, val steps: Int? = null, val kcal: Double? = null, val activeKcal: Double? = null,
    val workouts: List<DetectedWorkout> = emptyList(), val history: List<StrainDay> = emptyList(), val week: Week, val zones: HeartZones? = null, val baseline: Baseline? = null, val person: Person,
    /** Today on the weekly charts, which always end today. */
    val todayZones: List<Double>? = score?.zoneMinutes, val todayWorkouts: List<DetectedWorkout> = workouts,
) {
    companion object { val metrics = listOf(TrendMetric.STRAIN, TrendMetric.STEPS, TrendMetric.CALORIES) }
}

private fun low(z: List<Double>) = z.take(3).sum()
private fun high(z: List<Double>) = z.takeLast(2).sum()
private fun span(t: ClosedFloatingPointRange<Double>) = decimal(t.start, 0) + "–" + decimal(t.endInclusive, 0)

@Composable
private fun target(recovery: Int?, past: Boolean): ClosedFloatingPointRange<Double>? {
    val c = LocalChoices.current
    return if (!c.strainTargetOn) null else recovery?.let(StrainPlanner::target) ?: c.ownStrainGoal.takeIf { it > 0 && !past }?.let { maxOf(0.0, it - 0.5)..minOf(21.0, it + 0.5) }
}

private enum class StrainSheet { TARGET, PLAN }

@Composable
fun StrainPage(r: StrainReading) {
    val go = LocalGo.current
    val mine = LocalActivities.current
    val types = activityTypes()
    val cal = remember { Cal() }
    var sheet by remember { mutableStateOf<StrainSheet?>(null) }
    val title = r.label?.let { dayTitle(it, isArabic) } ?: tr("Today")
    val target = target(r.recovery, r.label != null)
    val new = LocalChoices.current.newDesign
    fun strength(w: List<DetectedWorkout>, day: Moment) = mine.strengthMinutes(w, day, types, cal)
    InnerPage(title, trailing = { RingButton(Icon.INFO, tr("About strain")) { go("guide/strain") } }) {
        Box(Modifier.fillMaxWidth().ringGlow(Palette.activity.takeIf { new && r.strain != null }).padding(top = 8.dp), Alignment.Center) {
            val about = tr("Strain") + ", " + (r.strain?.let { tr("%@ of 21", decimal(it)) } ?: tr("No band data yet"))
            Box((if (r.label == null) Modifier.tap(tr("Opens Strain target")) { sheet = StrainSheet.TARGET } else Modifier).semantics { contentDescription = about }) { StrainDial(r.strain, target, 244, 16) { RingWords(r.strain?.let { decimal(it) }, null, "Strain") } }
        }
        val measured = r.history.filter { it.zones != null }
        fun usual(f: (StrainDay) -> Double) = Stats.mean(measured.map(f))
        val zones = r.score?.zoneMinutes
        val today = if (r.strain == null) null else strength(r.workouts, r.label ?: r.now)
        if (new) {
            val (says, line) = strainSays(r, target, LocalWords.current)
            Says(says, line)
            val week = r.weekZones
            Column(Modifier.padding(top = 24.dp), Arrangement.spacedBy(12.dp)) {
                if (r.label == null) Part { CardHead("Today's target", null); TargetParts(r, target) { sheet = it } }
                Two {
                    PageTile("HR zones 1-3", "zones/low", always(0x3F8EBB), zones?.let(::low), usual { low(it.zones!!) }, week.map { it?.let(::low) }, modifier = Modifier.weight(1f).fillMaxHeight(), format = ::clock)
                    PageTile("HR zones 4-5", "zones/high", always(0xFCA152), zones?.let(::high), usual { high(it.zones!!) }, week.map { it?.let(::high) }, modifier = Modifier.weight(1f).fillMaxHeight(), format = ::clock)
                }
                Two {
                    PageTile("Strength activity time", "zones/strength", Palette.activity, today, usual { strength(it.workouts, it.day) }, r.weekStrength(::strength), modifier = Modifier.weight(1f).fillMaxHeight(), format = ::clock)
                    PageTile("Steps", "trend/STEPS", Palette.activity, r.steps?.toDouble(), r.week.usual[TrendMetric.STEPS], r.week.of(TrendMetric.STEPS), step = 50.0, modifier = Modifier.weight(1f).fillMaxHeight(), format = ::grouped)
                }
                if (r.label == null) StrainCalibration(r)
            }
            Head("Activities")
            if (r.label == null) ActivitiesCard(r.workouts, r.now) else PastList(r)
            if (r.week.of(TrendMetric.STRAIN).any { it != null }) { Head("Weekly Trends"); WeekCard(strainCharts(r, ::strength)) }
            Column(Modifier.padding(top = 18.dp), Arrangement.spacedBy(16.dp)) {
                if (r.label == null) { ZonesCard(r.score, r.zones, max = true); Movement(r); GuideLink(go) }
                else Tiles(r.kcal?.let { grouped(it) + " " + tr("kcal") } to "Calories", r.steps?.let { grouped(it.toDouble()) } to "Steps")
            }
            return@InnerPage
        }
        Spacer(Modifier.height(30.dp))
        RingCard {
            @Composable fun row(name: String, icon: Icon, place: String, value: Double?, usual: Double?, step: Double = 0.5, format: (Double) -> String = ::clock) = RingRow(name, icon, place, 76, 11.3, value, usual, 0.8, step = step, format = format)
            row("Heart rate zones 1-3", Icon.HEART_LINE, "zones/low", zones?.let(::low), usual { low(it.zones!!) }); Rule()
            row("Heart rate zones 4-5", Icon.HEART, "zones/high", zones?.let(::high), usual { high(it.zones!!) }); Rule()
            row("Strength activity time", Icon.DUMBBELL, "zones/strength", today, usual { strength(it.workouts, it.day) }); Rule()
            row("Steps", Icon.STEPS, "trend/STEPS", r.steps?.toDouble(), r.week.usual[TrendMetric.STEPS], 50.0, ::grouped)
            VersusLegend(title)
        }
        if (r.week.of(TrendMetric.STRAIN).any { it != null }) Weekly(r) { w, d -> strength(w, d) }
        if (r.label != null) PastActivities(r) else More(r, target) { sheet = it }
    }
    when (sheet) {
        StrainSheet.TARGET -> TargetSheet(r) { sheet = null }
        StrainSheet.PLAN -> PlanSheet(r) { sheet = null }
        null -> {}
    }
}

@Composable
private fun StrainDial(strain: Double?, target: ClosedFloatingPointRange<Double>?, size: Int, line: Int, center: @Composable () -> Unit) =
    Dial(strain?.let { it / 21 }, Palette.activity, size.dp, line.dp, target?.let { it.start / 21..it.endInclusive / 21 }, target?.let { (it.start + it.endInclusive) / 2 / 21 }, center)

/** The week's days, today last. */
private val StrainReading.weekZones get() = history.associateBy { it.day.t }.let { by -> week.days.mapIndexed { i, d -> if (i == 6) todayZones else by[d.t]?.zones } }
private fun StrainReading.weekStrength(strength: (List<DetectedWorkout>, Moment) -> Double) = history.associateBy { it.day.t }.let { by ->
    week.days.mapIndexed { i, d -> if (i == 6) todayZones?.let { strength(todayWorkouts, now) } else by[d.t]?.takeIf { it.zones != null }?.let { strength(it.workouts, d) } }
}

private fun strainCharts(r: StrainReading, strength: (List<DetectedWorkout>, Moment) -> Double): List<WeekChart> {
    val days = r.week.days
    val zones = r.weekZones
    val blue: @Composable (Int, Double) -> Color = { _, _ -> Palette.activity.now }
    fun stacks(name: String, place: String, which: List<Int>) = WeekChart(name, name, place) {
        Keys { which.forEach { KeyMark(zoneTints[it], tr("Zone %lld", it + 1)) } }
        WeekStacks(days, zones.map { z -> z?.let { which.map { i -> it[i] to zoneTints[i] } } }) { s -> clock(s.sumOf { it.first }) }
    }
    return listOfNotNull(
        WeekChart("Strain", "Strain", TrendMetric.STRAIN) { WeekBars(days, 21.0, r.week.of(TrendMetric.STRAIN), { decimal(it) }, blue) },
        stacks("HR zones 1-3", "zones/low", listOf(0, 1, 2)), stacks("HR zones 4-5", "zones/high", listOf(3, 4)),
        WeekChart("Steps", "Steps", TrendMetric.STEPS) { WeekBars(days, null, r.week.of(TrendMetric.STEPS), ::grouped, blue) },
        if (r.week.of(TrendMetric.CALORIES).any { it != null }) WeekChart("Calories", "Calories", TrendMetric.CALORIES) { WeekBars(days, null, r.week.of(TrendMetric.CALORIES), ::grouped, blue) } else null,
        WeekChart("Strength activity time", "Strength", "zones/strength") { WeekBars(days, null, r.weekStrength(strength), ::clock, blue) },
    )
}

@Composable
private fun Weekly(r: StrainReading, strength: (List<DetectedWorkout>, Moment) -> Double) {
    Title("Weekly Trends", Modifier.padding(top = 34.dp, bottom = 10.dp).padding(horizontal = 4.dp))
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) { for (c in strainCharts(r, strength)) TrendCard(c.title, c.place, c.content) }
}

/** What the day's Strain means, and the target. */
internal fun strainSays(r: StrainReading, target: ClosedFloatingPointRange<Double>?, w: Words): kotlin.Pair<String, String?> {
    val today = r.label == null
    val s = r.strain ?: return w.tr("No band data yet") to w.tr("Wear the band to see today's Strain.").takeIf { today }
    val title = w.tr(when { s >= 18 -> if (today) "An all-out day so far." else "An all-out day."; s >= 14 -> if (today) "A strenuous day so far." else "A strenuous day."
        s >= 10 -> if (today) "A moderate day so far." else "A moderate day."; else -> if (today) "A light day so far." else "A light day." })
    val t = target ?: return title to null
    return title to w.tr(when { !today -> "The target that day was %@ to %@."; s < t.start -> "Aim for a Strain of %@ to %@ today."; s <= t.endInclusive -> "You reached today's Strain target, %@ to %@."; else -> "You passed today's Strain target, %@ to %@." }, decimal(t.start), decimal(t.endInclusive))
}

/** An earlier day's activities, each opening its page, and its totals. */
@Composable
private fun PastActivities(r: StrainReading) = Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(12.dp)) {
    Title("Activities", Modifier.padding(horizontal = 4.dp))
    PastList(r)
    Tiles(r.kcal?.let { grouped(it) + " " + tr("kcal") } to "Calories", r.steps?.let { grouped(it.toDouble()) } to "Steps")
}
@Composable
private fun PastList(r: StrainReading) = Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
    val go = LocalGo.current
    if (r.workouts.isEmpty()) PendingNote(tr("No activities were detected on this day."))
    for (w in r.workouts) Row(Modifier.fillMaxWidth().tap(activityTitle(w)) { go("activity/${w.start.t}") }.card().padding(14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Box(Modifier.width(28.dp), Alignment.Center) { Glyph(activityIcon(w), 20.dp, Palette.activity, 1.8.dp) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) { Caps(activityTitle(w), 12.0); W(timeText(w.start, isArabic) + " – " + timeText(w.end, isArabic), 12.5, color = Palette.text2, lines = 1) }
        W(decimal(w.strain), 20.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
        Glyph(Icon.FORWARD, 13.dp, Palette.text2, 2.2.dp)
    }
}

@Composable
private fun StrainCalibration(r: StrainReading) = CalibrationStrip(3, minOf(r.baseline?.hrvNights ?: 0, r.baseline?.rhrNights ?: 0), "Wear the band to sleep for %lld more nights to get your personal daily strain target.")

@Composable
private fun TargetParts(r: StrainReading, target: ClosedFloatingPointRange<Double>?, open: (StrainSheet) -> Unit) {
    Claimed(Claim.ESTIMATE, when {
        !LocalChoices.current.strainTargetOn -> tr("The Strain target is off. Switch it on in Strain target.")
        target != null -> tr(if (r.recovery != null) "Aim for about %@ today, from your Recovery." else "Aim for about %@ today, your own goal.", span(target)) + " " + tr("Strain is worked out from your heart rate, so it's an estimate.")
        else -> tr("Your daily Strain target will come from your Recovery once the band has recorded a night. Until then you can set your own goal in Strain target.")
    })
    if (target != null) Box(Modifier.padding(top = 8.dp)) { TargetBar(r.strain ?: 0.0, target) }
    Row(Modifier.padding(top = 8.dp).fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
        Wide(Modifier.weight(1f)) { SecondaryButton("Strain target") { open(StrainSheet.TARGET) } }
        Wide(Modifier.weight(1f)) { SecondaryButton("Plan a workout") { open(StrainSheet.PLAN) } }
    }
}

@Composable
private fun More(r: StrainReading, target: ClosedFloatingPointRange<Double>?, open: (StrainSheet) -> Unit) = Column(Modifier.padding(top = 34.dp), Arrangement.spacedBy(16.dp)) {
    val go = LocalGo.current
    Title("More from Wateen", Modifier.padding(horizontal = 4.dp))
    StrainCalibration(r)
    NoticedCard("Today's target") { TargetParts(r, target, open) }
    Tiles(r.kcal?.let { grouped(it) + " " + tr("kcal") } to "Calories burned", r.score?.let { bpm(it.maxHR) } to "Max HR used")
    Title("Activities", Modifier.padding(top = 8.dp))
    ActivitiesCard(r.workouts, r.now)
    Movement(r)
    ZonesCard(r.score, r.zones, max = false)
    GuideLink(go)
}

/** Stretches a button to its place's width and height. */
@Composable
fun Wide(modifier: Modifier = Modifier, content: @Composable () -> Unit) = Box(modifier.fillMaxHeight(), propagateMinConstraints = true) { content() }

private val dotEdge = Tone(0xFFFFFF, 0x1F2327)

@Composable
private fun TargetBar(strain: Double, target: ClosedFloatingPointRange<Double>) {
    val track = Palette.track.now; val blue = Palette.activity.now; val edge = dotEdge.now
    val about = tr("Strain %@, target %@", decimal(strain), span(target))
    LeftToRight {
        Canvas(Modifier.fillMaxWidth().height(16.dp).clearAndSetSemantics { contentDescription = about }) {
            val h = 8.dp.toPx(); val y = (size.height - h) / 2; val round = CornerRadius(h / 2)
            drawRoundRect(track, Offset(0f, y), Size(size.width, h), round)
            fun x(v: Double) = size.width * (v / 21).toFloat()
            drawRoundRect(blue.copy(alpha = 0.35f), Offset(x(target.start), y), Size(x(target.endInclusive - target.start), h), round)
            val c = Offset(x(strain).coerceIn(7.dp.toPx(), size.width - 7.dp.toPx()), size.height / 2)
            drawCircle(edge, 8.dp.toPx(), c); drawCircle(blue, 6.dp.toPx(), c)
        }
    }
}

/** Calories, steps, distance and active time of today. The band comes first; Health Connect fills what it doesn't give. */
@Composable
private fun Movement(r: StrainReading) = Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
    val cal = remember { Cal() }; val link = com.wateen.app.health.LocalHealth.current; val sync = LocalChoices.current.on(com.wateen.app.health.HealthLink.SYNC)
    val h by produceState<com.wateen.app.health.PhoneMovement?>(null, link, sync, r.now) { value = link?.movement(r.now) }
    MovementTiles(r, r.workouts.sumOf { it.minutes } + LocalActivities.current.manual.all.filter { cal.sameDay(it.start, r.now) }.sumOf { it.minutes }, h, sync || link?.state == com.wateen.app.health.HealthLink.State.UNAVAILABLE)
}

@Composable
internal fun MovementTiles(r: StrainReading, active: Double, h: com.wateen.app.health.PhoneMovement?, asked: Boolean) {
    Title("Movement", Modifier.padding(top = 8.dp)) { if (r.kcal != null) ClaimChip(Claim.ESTIMATE) else if (h?.empty == false) ClaimChip(Claim.MEASURED) }
    Tiles((r.kcal ?: h?.totalKcal)?.let(::grouped) to "Calories burned", (r.activeKcal ?: h?.activeKcal)?.let(::grouped) to "Active calories", (r.steps?.toDouble() ?: h?.steps)?.let(::grouped) to "Steps")
    // Without Health Connect the distance is a stride estimate from the band's steps (height × 0.415).
    val km = h?.distanceKm ?: r.steps?.let { it * r.person.heightCm * 0.415 / 100_000 }
    Tiles(km?.let { tr("%@ km", decimal(it)) } to "Distance", (active.takeIf { it > 0 } ?: h?.exerciseMin)?.let { lasting(it) } to "Active time", h?.flights?.let(::grouped) to "Floors climbed")
    W(tr(when {
        r.kcal != null -> if (h == null) "Calories are estimated from your band's heart rate, your body and your age. Distance is estimated from your steps." else "Calories are estimated from your band's heart rate. Distance and floors come from Apple Health."
        h?.empty == false -> "From Apple Health (your iPhone's own counts) until the band is on."
        !asked -> "Wear the band, or turn on Apple Health in Settings to see your iPhone's steps and distance here."
        else -> "Calories, steps and distance appear here once the band is on."
    }), 12.0, color = Palette.text2)
}

/** Minutes in each zone today, with its heart rates. */
@Composable
private fun ZonesCard(score: StrainScore?, zones: HeartZones?, max: Boolean) = Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
    val go = LocalGo.current
    Title("Heart rate zones", Modifier.padding(top = 8.dp)) { Box(Modifier.heightIn(min = 36.dp).tap(tr("Edit")) { go("heartZones") }, Alignment.Center) { W(tr("Edit"), 13.0, FontWeight.SemiBold, Palette.brand) } }
    Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(8.dp)) {
        val most = maxOf(1.0, score?.zoneMinutes?.maxOrNull() ?: 1.0)
        val shares = listOf("50–60%", "60–70%", "70–80%", "80–90%", "90–100%")
        for (i in 0..4) {
            val m = score?.zoneMinutes?.get(i)
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Column(Modifier.widthIn(min = 72.dp)) { W(tr("Zone %lld", i + 1), 13.0, lines = 1); W(zones?.let { tr("%lld–%lld bpm", it.lowerBounds[i].toInt(), it.upperBounds[i].toInt()) } ?: shares[i], 11.0, color = Palette.text2, lines = 1) }
                Box(Modifier.weight(1f).height(8.dp).background(Palette.track.now, CircleShape)) { Box(Modifier.fillMaxHeight().widthIn(min = 8.dp).fillMaxWidth(((m ?: 0.0) / most).toFloat()).background(zoneTints[i], CircleShape)) }
                Box(Modifier.width(56.dp), Alignment.CenterEnd) { W(m?.let { minutesText(it) } ?: "—", 13.0, FontWeight.SemiBold, if (m == null) Palette.text3 else Palette.text, lines = 1, shrinkTo = 0.7) }
            }
        }
        if (max && score != null) { Rule(); Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, Arrangement.SpaceBetween) { W(tr("Max HR used"), 13.0, color = Palette.text2); W(bpm(score.maxHR), 13.0, FontWeight.SemiBold, lines = 1) } }
        if (score == null) PendingNote(tr("Minutes in each zone, from your heart-rate reserve (max minus resting)."))
    }
}

// The target

private val states = listOf("Restoring", "Optimal", "Overreaching")
private fun state(strain: Double, t: ClosedFloatingPointRange<Double>) = if (strain < t.start) 0 else if (strain > t.endInclusive) 2 else 1

@Composable
private fun TargetSheet(r: StrainReading, close: () -> Unit) {
    val go = LocalGo.current
    val c = LocalChoices.current
    val target = target(r.recovery, false)
    var info by remember { mutableStateOf(false) }
    val now = target?.let { state(r.strain ?: 0.0, it) }
    FixedSheet(close) {
        Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(63.dp, 44.dp).tap(tr("About Strain Target")) { info = true }, Alignment.CenterStart) { Glyph(Icon.HELP, 24.dp, Palette.text2, 1.4.dp) }
            Box(Modifier.weight(1f).semantics { heading() }, Alignment.Center) { Caps(tr("Strain target"), 15.0, lines = 1) }
            val name = tr("Show Strain target")
            Box(Modifier.semantics { contentDescription = name }) { Switch(c.strainTargetOn, Palette.activity) { c.strainTargetOn = it } }
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(bottom = 20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.height(26.dp))
            StrainDial(r.strain, target, 260, 18) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Caps(tr("Activity strain"), 14.0, align = TextAlign.Center); W(r.strain?.let { decimal(it) } ?: "– – –", 54.0, FontWeight.Bold, face = Face.NUMBER, lines = 1)
                    Caps(tr(now?.let { states[it] } ?: "No target"), 14.0, Palette.text2)
                }
            }
            Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 34.dp), Arrangement.spacedBy(16.dp)) {
                WateenMark(38.dp)
                W(when {
                    !c.strainTargetOn -> tr("The Strain target is off. Switch it on to see today's target on your Strain ring.")
                    target != null && r.recovery != null -> tr("Aim for %@ today, from your Recovery.", span(target))
                    c.ownStrainGoal > 0 -> tr("Your own goal today: %@.", decimal(c.ownStrainGoal))
                    else -> tr("A Recovery is required to calculate an optimal Strain goal. Set your own goal and track towards it.")
                }, 18.0, FontWeight.Medium, modifier = Modifier.weight(1f))
            }
            if (r.recovery == null && c.strainTargetOn) Box(Modifier.padding(horizontal = 20.dp).padding(top = 20.dp)) { StepRow("Your own goal", c.ownStrainGoal, 0.0..21.0, 0.5, { if (it == 0.0) tr("Off") else decimal(it) }) { c.ownStrainGoal = it } }
            Box(Modifier.padding(top = 28.dp).fillMaxWidth().height(4.dp).background(Palette.separator.now))
            Caps(tr("Training state"), 14.0, modifier = Modifier.padding(top = 28.dp, bottom = 18.dp))
            Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp)) {
                states.forEachIndexed { i, s ->
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) { selected = i == now }, Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                        val blue = Palette.activity.now
                        Canvas(Modifier.size(18.dp)) {
                            drawRoundRect(if (i == 1) blue else blue.copy(alpha = 0.35f), cornerRadius = CornerRadius(2.dp.toPx()))
                            if (i == 2) drawPath(Path().apply { moveTo(size.width, 0f); lineTo(size.width, size.height); lineTo(0f, size.height); close() }, blue)
                        }
                        Caps(tr(s), 11.0, if (i == now) Palette.text else Palette.text2, lines = 1, shrinkTo = 0.7)
                    }
                }
            }
        }
        Box(Modifier.padding(horizontal = 40.dp).padding(bottom = 12.dp).fillMaxWidth().heightIn(min = 56.dp).tap { close(); go("live") }.background(Palette.activity.now, CircleShape), Alignment.Center) { Caps(tr("Start activity"), 14.0, Tone(0xFFFFFF, 0xFFFFFF)) }
        Spacer(Modifier.aboveNavigation())
    }
    if (info) MetricSheet("strainTarget") { info = false }
}

private val hints = listOf("Easy: a walk, you can sing.", "Light: you can chat in full sentences.", "Moderate: a few words at a time.", "Hard: short phrases only.", "Max: all out, a minute or two.")

/** "If I train for this long this hard, where will my strain land?" */
@Composable
private fun PlanSheet(r: StrainReading, close: () -> Unit) {
    var minutes by remember { mutableDoubleStateOf(45.0) }
    var zone by remember { mutableIntStateOf(2) }
    val load = r.score?.load ?: 0.0
    val after = StrainPlanner.projected(load, minutes, zone)
    val target = r.recovery?.let(StrainPlanner::target)
    TallSheet(close, 0.94f) {
        SheetTitle("Plan a workout", close)
        Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(16.dp)) {
            Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(10.dp)) {
                Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.Bottom) {
                    Column { W(tr("Now"), 12.0, color = Palette.text2); W(decimal(StrainScore.fromLoad(load)), 28.0, FontWeight.Bold, Palette.text2, face = Face.NUMBER, lines = 1) }
                    Glyph(Icon.ARROW, 18.dp, Palette.text3, 1.8.dp, Modifier.padding(bottom = 10.dp))
                    Column(horizontalAlignment = Alignment.End) { W(tr("After this workout"), 12.0, color = Palette.text2); W(decimal(after), 46.0, FontWeight.Bold, Palette.activity, face = Face.NUMBER, lines = 1) }
                }
                if (target != null) W(tr(if (after < target.start) "Still under today's target (%@)." else if (after > target.endInclusive) "Above today's target (%@). Fine now and then; watch tomorrow's recovery." else "Right in today's target (%@).", span(target)), 13.0, color = Palette.text2)
            }
            Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(10.dp)) {
                Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { W(tr("Length"), 17.0); W(minutesText(minutes), 17.0, color = Palette.text2, lines = 1) }
                Slide(minutes, 10.0..180.0, 5.0, tr("Length")) { minutes = it }
                W(tr("Effort"), 15.0)
                Segments((0..4).map { it to tr("Zone %lld", it + 1) }, zone) { zone = it }
                W(tr(hints[zone]), 12.0, color = Palette.text2)
            }
            target?.let { StrainPlanner.minutesToReach(it.start, load, zone) }?.let { W(tr("To reach today's target you need about %@ in zone %lld.", minutesText(it), zone + 1), 13.0, color = Palette.text2) }
            Claimed(Claim.ESTIMATE, tr("Assumes steady effort in the middle of the zone. Real strain comes from your heart rate during the workout."), 12.0, Palette.text3)
        }
    }
}

/** A sheet's title in the middle, with Done at the end. */
@Composable
fun SheetTitle(title: String, close: () -> Unit) = Box(Modifier.fillMaxWidth().heightIn(min = 44.dp), Alignment.Center) {
    Box(Modifier.semantics { heading() }) { W(tr(title), 17.0, FontWeight.SemiBold, lines = 1) }
    Box(Modifier.align(Alignment.CenterEnd).heightIn(min = 44.dp).tap(onClick = close), Alignment.Center) { W(tr("Done"), 17.0, FontWeight.SemiBold, Palette.brand, lines = 1) }
}

/** The iPhone's slider: a thin line and a white knob. It runs the way the page reads. */
@Composable
fun Slide(value: Double, range: ClosedFloatingPointRange<Double>, step: Double, about: String, color: Tone = Palette.activity, change: (Double) -> Unit) {
    val rtl = isArabic
    val latest by rememberUpdatedState(change)
    fun of(share: Float): Double = (range.start + (((range.endInclusive - range.start) * share.coerceIn(0f, 1f)) / step).rounded() * step).coerceIn(range)
    val track = Palette.track.now; val ink = color.now
    val share = ((value - range.start) / (range.endInclusive - range.start)).toFloat()
    Canvas(Modifier.fillMaxWidth().height(34.dp).semantics { contentDescription = about; progressBarRangeInfo = ProgressBarRangeInfo(share, 0f..1f); setProgress { latest(of(it)); true } }
        .pointerInput(rtl) { detectTapGestures { latest(of((it.x / size.width).let { x -> if (rtl) 1 - x else x })) } }
        .pointerInput(rtl) { detectHorizontalDragGestures { c, _ -> c.consume(); latest(of((c.position.x / size.width).let { x -> if (rtl) 1 - x else x })) } }) {
        val knob = Size(38.dp.toPx(), 24.dp.toPx()); val h = 6.dp.toPx(); val y = (size.height - h) / 2
        val x = (size.width - knob.width) * (if (rtl) 1 - share else share)
        drawRoundRect(track, Offset(0f, y), Size(size.width, h), CornerRadius(h / 2))
        val mid = x + knob.width / 2
        drawRoundRect(ink, Offset(if (rtl) mid else 0f, y), Size(if (rtl) size.width - mid else mid, h), CornerRadius(h / 2))
        val top = (size.height - knob.height) / 2
        drawRoundRect(Color.Black.copy(alpha = 0.14f), Offset(x, top + 1.5.dp.toPx()), knob, CornerRadius(knob.height / 2))
        drawRoundRect(Color.White, Offset(x, top), knob, CornerRadius(knob.height / 2))
    }
}

// The (i) page

@Composable
fun StrainGuide() = Guide("Strain", "strain") {
    BigHeading("What is strain?")
    Para("How much work your heart did today, on a scale from 0 to 21. Wateen adds up every minute your heart rate sits above resting, from the moment the day starts, so walking to the mosque, a busy day at work and a workout all count.")
    Para("Wateen reads heart rate only. Lifting weights counts as far as it raises your heart rate; the load on your muscles and joints isn't measured.")
    Para("The scale gets harder to climb the higher you go. Going from 4 to 8 takes far less than going from 16 to 20.")
    BigHeading("What do the numbers mean?", 14.dp)
    ScaleBar()
    SubPara("Light (0–9.9)", "Easy on the body. Days like this help you recover.")
    SubPara("Moderate (10–13.9)", "Enough to build fitness without making recovery hard.")
    SubPara("Strenuous (14–17.9)", "Builds fitness, but your body will need more time to recover tomorrow.")
    SubPara("All out (18–21)", "A very big day. Good for occasional peaks; too many in a row raise the risk of injury and illness.")
    BigHeading("Day strain and workouts", 14.dp)
    Para("Day strain is everything from the start of your day until now, sleep included. That's why it isn't zero when you wake up.")
    Para("When the band sees a workout, it gets its own strain number, worked out the same way over just that stretch. A workout's strain and the day's don't simply add up, because the scale curves.")
    Para("Strain is personal: it uses your own resting and maximum heart rate. The same run can be light for one person and hard for another.")
    BigHeading("How do I use today's target?", 14.dp)
    TargetExamples()
    Para("Each morning Wateen turns your recovery into a strain range for the day. A higher recovery gives a higher range. Staying inside it lets you train without digging a hole you can't sleep off.")
    Para("Plan a workout on the Strain page to see how long and how hard to go to land in your range.")
}

@Composable
private fun ScaleBar() = LeftToRight {
    val parts = listOf(Triple(0f, 10f, Icon.MEDITATE), Triple(10f, 14f, Icon.WALK), Triple(14f, 18f, Icon.RUN), Triple(18f, 21f, Icon.RUN))
    val blue = Palette.activity.now
    BoxWithConstraints(Modifier.padding(vertical = 12.dp).fillMaxWidth().height(76.dp).clearAndSetSemantics {}) {
        val w = maxWidth
        parts.forEachIndexed { i, (a, b, icon) ->
            val x0 = w * (a / 21); val x1 = w * (b / 21); val mid = (x0 + x1) / 2
            At(mid, 14.dp) { Glyph(icon, 26.dp, Palette.text, 1.5.dp) }
            Box(Modifier.offset(x0 + 1.5.dp, 39.5.dp).size(x1 - x0 - 3.dp, 9.dp).background(blue.copy(alpha = listOf(0.45f, 0.62f, 0.8f, 1f)[i]), CircleShape))
            At(maxOf(8.dp, x0 + 8.dp), 66.dp) { W("${a.toInt()}", 12.5, FontWeight.SemiBold, Palette.text2, lines = 1) }
        }
        At(w - 8.dp, 66.dp) { W("21", 12.5, FontWeight.SemiBold, Palette.text2, lines = 1) }
    }
}

/** Today's target at 25, 50 and 75% recovery. */
@Composable
private fun TargetExamples() = LeftToRight {
    Row(Modifier.fillMaxWidth().padding(vertical = 12.dp).clearAndSetSemantics {}, verticalAlignment = Alignment.Bottom) {
        for (r in listOf(25, 50, 75)) {
            val t = StrainPlanner.target(r)
            Column(Modifier.weight(1f), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                W(span(t), 18.0, FontWeight.Bold, Palette.activity, face = Face.NUMBER, lines = 1)
                Box(Modifier.height(150.dp), Alignment.BottomCenter) {
                    val blue = Palette.activity.now; val shape = RoundedCornerShape(3.dp)
                    Box(Modifier.size(30.dp, (150 * t.endInclusive / 21).dp).background(blue.copy(alpha = 0.22f), shape)); Box(Modifier.size(30.dp, (150 * t.start / 21).dp).background(blue, shape))
                }
                Box(Modifier.fillMaxWidth().height(3.dp).background(Palette.recovery(r).now)); W("$r%", 15.0, FontWeight.Bold, Palette.recovery(r), lines = 1)
            }
        }
    }
}
