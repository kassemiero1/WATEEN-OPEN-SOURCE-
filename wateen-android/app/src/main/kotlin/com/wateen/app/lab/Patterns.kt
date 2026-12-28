package com.wateen.app.lab

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.food.LocalFood
import com.wateen.app.home.aiBrush
import com.wateen.app.journal.LocalJournal
import com.wateen.app.pages.*
import com.wateen.shared.health.*
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import java.util.UUID
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// Built-in comparisons and your own 2-week experiments (PatternViews.swift).

/** Home's Behavior insights. */
@Composable
fun ImpactsPage() = InnerPage("Behavior insights") { Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(10.dp)) { PatternsSection() } }

@Composable
fun PatternsSection(given: List<PatternResult>? = null) {
    val lab = LocalLab.current; val entries = LocalFood.current.entries.all; val journal = LocalJournal.current
    val days = journal.days.all; val habits = journal.habits; val now = remember { Moment.now() }
    var starting by remember { mutableStateOf(false) }
    val nights by produceState(emptyList<SleepNight>(), entries, days) { value = withContext(Dispatchers.IO) { lab.savedNights() } }
    val results by produceState(given.orEmpty(), entries, days, habits) { if (given == null) value = withContext(Dispatchers.Default) { lab.patterns(entries, habits.map { PatternEngine.Habit(it.id, it.title) }, days.associate { d -> d.day to d.answers.mapValues { it.value.yes } }, Cal()) } }
    Column(verticalArrangement = Arrangement.spacedBy(22.dp)) {
        NoticedCard("How patterns work") {
            W(tr("Wateen compares nights and days with and without something you did, like a late meal or afternoon coffee."), 16.0)
            Claimed(Claim.PATTERN, tr("Each pattern shows the actual days as dots, how often it held, its strength, and \"not proven\"."))
        }
        if (results.isEmpty()) Card(8.dp) {
            W(tr("No patterns yet"), 15.0, FontWeight.SemiBold)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) { StrengthDots(0); W(tr("Needs at least 4 nights with and 4 without each habit, from band data plus your logs."), 12.0, color = Palette.text2) }
        } else for (r in results) PatternCard(r)
        Row(Modifier.fillMaxWidth().padding(top = 8.dp), Arrangement.SpaceBetween) {
            W(tr("Experiments"), 21.0, FontWeight.SemiBold, modifier = Modifier.alignByBaseline().semantics { heading() })
            Box(Modifier.alignByBaseline().tap { starting = true }) { W(tr("Start"), 15.0, FontWeight.SemiBold, Palette.brand) }
        }
        if (lab.experiments.all.isEmpty()) Card { W(tr("Try one change for two weeks, like no caffeine after 2 PM, and Wateen compares those nights with the two weeks before."), 13.0, color = Palette.text2) }
        for (e in lab.experiments.all) ExperimentCard(e, nights, now) { lab.experiments.change { all -> all.filter { it.id != e.id } } }
    }
    if (starting) FullSheet { NewExperiment({ starting = false }) { e -> lab.experiments.change { it + e }; starting = false } }
}

@Composable
fun StrengthDots(value: Int) { val said = tr("Strength %lld of 5", value); Row(Modifier.semantics { contentDescription = said }, Arrangement.spacedBy(3.dp)) { for (i in 1..5) Box(Modifier.size(6.dp).background(if (i <= value) Palette.ai.now else Palette.track.now, CircleShape)) } }

/** 12 min, 6.2 ms. */
@Composable @ReadOnlyComposable
internal fun amount(v: Double, unit: String): String = when (unit) { "min" -> duration(v, isArabic); "bpm" -> "${v.roundedInt()} " + tr(unit); else -> decimal(v) + " " + tr(unit) }

@Composable
private fun PatternCard(r: PatternResult) = Card {
    val better = if (r.higherIsBetter) r.delta > 0 else r.delta < 0
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        W(tr(r.title) + (if (isArabic) " ← " else " → ") + tr(r.outcome), 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f).alignByBaseline()); ClaimChip(Claim.PATTERN, Modifier.alignByBaseline())
    }
    W(tr("On those nights: %@, on average.", tr((if (r.delta > 0) "%@ more %@" else "%@ less %@") + if (better) " (better)" else " (worse)", amount(abs(r.delta), r.unit), tr(r.outcome))), 13.0)
    DotStrip(r.points)
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { StrengthDots(r.strength); W(tr("Held on %lld%% of %lld nights · %lld without", (r.hitRate * 100).roundedInt(), r.exposedCount, r.controlCount), 12.0, color = Palette.text2) }
    W(tr("Likely related, not proven. Other things you did may explain it."), 12.0, color = Palette.text3)
}

/** Each night as a dot: filled with the habit, hollow without, on one line. */
@Composable
private fun DotStrip(points: List<PatternPoint>) = LeftToRight {
    val lo = points.minOf { it.value }; val hi = maxOf(points.maxOf { it.value }, lo + 1)
    Column {
        BoxWithConstraints(Modifier.fillMaxWidth().height(44.dp)) {
            Box(Modifier.align(Alignment.Center).fillMaxWidth().height(2.dp).background(Palette.track.now, CircleShape))
            for (p in points) Box(Modifier.align(Alignment.CenterStart).offset((maxWidth - 10.dp) * ((p.value - lo) / (hi - lo)).toFloat(), if (p.exposed) (-10).dp else 10.dp).size(10.dp)
                .then(if (p.exposed) Modifier.background(Palette.ai.now, CircleShape) else Modifier.border(1.5.dp, Palette.text3.now, CircleShape)))
        }
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp, Alignment.End), Alignment.CenterVertically) {
            Box(Modifier.size(9.dp).background(Palette.ai.now, CircleShape)); W(tr("with"), 11.0, color = Palette.ai)
            Box(Modifier.size(9.dp).border(1.dp, Palette.text3.now, CircleShape)); W(tr("without"), 11.0, color = Palette.text3)
        }
    }
}

@Composable
private fun ExperimentCard(e: Experiment, nights: List<SleepNight>, now: Moment, remove: () -> Unit) = Card {
    var asking by remember { mutableStateOf(false) }
    val day = Cal().daysBetween(e.start, now).coerceIn(0, e.days); val r = remember(e, nights) { e.result(nights) }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        W(e.name, 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f)); W(if (day >= e.days) tr("Finished") else tr("Day %lld of %lld", day + 1, e.days), 12.0, FontWeight.SemiBold, Palette.text2)
    }
    Box(Modifier.fillMaxWidth().height(8.dp).background(Palette.track.now, CircleShape)) { Box(Modifier.fillMaxHeight().widthIn(min = 8.dp).fillMaxWidth(day.toFloat() / e.days).background(aiBrush, CircleShape)) }
    if (r != null) {
        val better = if (r.higherIsBetter) r.delta > 0 else r.delta < 0
        Claimed(Claim.PATTERN, listOf(tr(e.metric.title) + ":", amount(r.meanControl, r.unit), if (isArabic) "←" else "→", amount(r.meanExposed, r.unit), tr(if (better) "(better)" else "(worse)")).joinToString(" "), 13.0)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { StrengthDots(r.strength); W(tr("%lld nights during vs %lld before. Not proven.", r.exposedCount, r.controlCount), 12.0, color = Palette.text2) }
    } else W(tr("Compares %@ during the experiment with the %lld days before. Needs 4+ nights on each side.", if (isArabic || e.metric == Experiment.Metric.HRV) tr(e.metric.title) else e.metric.title.replaceFirstChar { it.lowercase() }, e.days), 12.0, color = Palette.text2)
    Box(Modifier.tap { asking = true }) { W(tr("Remove"), 12.0, FontWeight.SemiBold, Palette.alert) }
    if (asking) FullSheet { Question(tr("Remove this experiment?"), null, tr("Remove"), true, { asking = false }) { asking = false; remove() } }
}

private val ideas = listOf("No caffeine after 2 PM" to Experiment.Metric.HRV, "Dinner 3 hours before bed" to Experiment.Metric.DEEP, "In bed by 11 PM" to Experiment.Metric.SLEEP, "No screens in bed" to Experiment.Metric.SLEEP, "Evening walk" to Experiment.Metric.RESTING_HR)

@Composable
fun NewExperiment(close: () -> Unit, start: (Experiment) -> Unit) {
    val words = LocalWords.current
    var name by remember { mutableStateOf(words.tr(ideas[0].first)) }; var metric by remember { mutableStateOf(ideas[0].second) };
    FormSheet("New experiment", close, action = "Start", enabled = name.isNotBlank(), onAction = { start(Experiment(UUID.randomUUID().toString(), name.trim(), metric, Cal().startOfDay(Moment.now()))) }) {
        FormSection("Change", rows = arrayOf<(@Composable () -> Unit)?>({ FormText(name, "What you'll do") { name = it } }) + ideas.map { (title, m) -> @Composable {
            FormRow(Modifier.tap { name = words.tr(title); metric = m }) { W(tr(title), 17.0, modifier = Modifier.weight(1f)); if (name == words.tr(title) && metric == m) Glyph(Icon.CHECK, 16.dp, Palette.brand, 2.2.dp) } } })
        FormSection(footer = "Starts today and runs 14 days. Keep everything else as usual so the comparison is fair.", rows = arrayOf({ FormPick("Watch", metric, Experiment.Metric.entries.map { it to it.title }) { metric = it } }))
    }
}
