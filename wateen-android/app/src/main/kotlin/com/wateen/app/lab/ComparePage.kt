package com.wateen.app.lab

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.pages.*
import com.wateen.shared.imports.*
import com.wateen.shared.time.roundedInt
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Wateen's numbers next to WHOOP's, day by day (ComparisonView.swift). */
@Composable
fun ComparePage(given: List<CompareRow>? = null) = GroupPage("Wateen vs Whoop") {
    val lab = LocalLab.current; val go = LocalGo.current; val ar = isArabic
    val has = given != null || lab.imported != null
    val rows by produceState(given, lab.imported) { if (given == null) value = withContext(Dispatchers.Default) { lab.compared() } }
    val found = rows.orEmpty()
    @Composable fun note(text: String) = W(tr(text), 13.0, color = Palette.text2, modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp))
    FormSection(rows = arrayOf({ note("During your Whoop month both apps read the same nights. Export your data from Whoop, import it here, and see how close Wateen gets. Differences help tune the algorithms.") },
        if (has) null else ({ FormRow(Modifier.tap { go("whoopImport") }) { W(tr("Import from Whoop"), 17.0, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 13.dp, Palette.text3, 2.dp) } })))
    if (has && rows != null && found.isEmpty()) FormSection(rows = arrayOf({ note("No days to compare yet. You need nights that Wateen measured itself on the same days as the Whoop export. Export from Whoop again near the end of the month.") }))
    val close = remember(found) { WhoopComparison.agreement(found) }
    if (close.isNotEmpty()) FormSection("How close", rows = close.map<MetricAgreement, @Composable () -> Unit> { a -> {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 11.dp), Arrangement.spacedBy(2.dp)) {
            Row { W(tr(a.metric), 15.0, FontWeight.SemiBold, modifier = Modifier.weight(1f)); W(tr(if (a.pairs == 1) "%lld day" else "%lld days", a.pairs), 12.0, color = Palette.text2) }
            val unit = if (a.unit.isEmpty()) "" else " " + tr(a.unit); val hours = a.unit == "h"
            W(tr("Wateen reads %@ on average, typically %@ apart", if (hours) (if (a.meanDiff >= 0) "+" else "−") + duration(abs(a.meanDiff) * 60, ar) else signed(a.meanDiff) + unit, if (hours) duration(a.meanAbsDiff * 60, ar) else decimal(a.meanAbsDiff) + unit)
                + (a.correlation?.let { " · " + tr("r = %@", decimal(it, 2)) } ?: ""), 12.0, color = Palette.text2)
        } } }.toTypedArray())
    if (found.isNotEmpty()) FormSection("Day by day (Whoop / Wateen)", rows = found.map<CompareRow, @Composable () -> Unit> { r -> {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 11.dp), Arrangement.spacedBy(4.dp)) {
            W(dayTitle(r.day, ar), 15.0, FontWeight.SemiBold)
            Line("Recovery", r.whoop.recovery, r.wateen.recovery) { percent(it) }; Line("HRV", r.whoop.hrv, r.wateen.hrv) { "${it.roundedInt()} " + tr("ms") }; Line("Resting HR", r.whoop.restingHR, r.wateen.restingHR) { "${it.roundedInt()} " + tr("bpm") }
            Line("Sleep", r.whoop.sleepHours, r.wateen.sleepHours) { duration(it * 60, ar) }; Line("Strain", r.whoop.strain, r.wateen.strain) { decimal(it) }
        } } }.toTypedArray())
}

@Composable
private fun Line(name: String, a: Double?, b: Double?, text: @Composable (Double) -> String) {
    if (a == null && b == null) return
    Row { W(tr(name), 12.0, color = Palette.text2, modifier = Modifier.width(92.dp)); W(a?.let { text(it) } ?: "—", 12.0, modifier = Modifier.width(76.dp), lines = 1); W(b?.let { text(it) } ?: "—", 12.0, color = Palette.ai, lines = 1) }
}
