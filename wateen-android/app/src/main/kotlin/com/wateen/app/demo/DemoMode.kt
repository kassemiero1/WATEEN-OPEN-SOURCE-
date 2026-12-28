package com.wateen.app.demo

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.band.BandStore
import com.wateen.app.design.*
import com.wateen.app.home.TurningMark
import com.wateen.app.pages.FullSheet
import com.wateen.app.settings.SettingsGroup
import com.wateen.app.settings.SettingsNote
import com.wateen.app.settings.ToggleRow
import com.wateen.shared.demo.DemoData
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import kotlinx.coroutines.launch

/** Demo mode (DemoMode.swift): the pages show three weeks of made-up band data, kept in folders of its own. The band goes on
 *  saving to the real one. Turning it on or off starts the app again, so nothing keeps numbers from the other side. */
class Demo(val on: Boolean = false, val turn: suspend (Boolean) -> Unit = {})
val LocalDemo = staticCompositionLocalOf { Demo() }

object DemoMode {
    const val KEY = "demo.on"
    const val BAND = "band-demo"; const val LOG = "log-demo"
    fun erase(home: File) { for (n in listOf(BAND, LOG)) File(home, n).deleteRecursively() }

    /** Slow. */
    fun fill(store: BandStore, person: Person, now: Moment = Moment.now(), cal: Cal = Cal(), days: Int = 21) {
        val set = DemoData.make(now, days, age = person.age, female = person.female, cal = cal) { check(store.save(it)) { "not saved" } }
        val today = cal.startOfDay(now); val nights = mutableListOf<SleepNight>()
        for (i in days downTo 1) {
            val day = cal.startOfDay(today, -i); val next = cal.startOfDay(day, plusDays = 1)
            val n = SleepAnalyzer.analyze(Epoch.build(store.records(day - 6 * 3600.0, day + 14 * 3600.0))) ?: continue
            store.save(n, cal); nights += n
            val whole = store.records(day, next); val epochs = Epoch.build(whole.filter { it.time >= n.outOfBed }); val resting = n.effortRestHR ?: 60.0
            val rec = RecoveryHistory.scores(nights, cal) { person.sleepNeed }.lastOrNull { cal.sameDay(it.night.outOfBed, day) }
            val burn = EnergyBurn.of(Epoch.build(whole), 86400.0, BurnModel.of(resting, null, person.age, person.female, 75.0, 175.0))
            store.save(DaySummary(day, StrainScore.of(epochs, resting, person.age, person.female).strain, rec?.score?.score, steps = epochs.sumOf { it.steps }, kcal = burn.totalKcal), cal)
        }
        check(store.saveImport(set.whoop, now, cal)) { "not saved" }
        for (s in set.screenshots) store.save(s, cal)
    }
}

/** A small tag on Home while demo mode is on; tapping explains it and offers the way out. */
@Composable
fun DemoBadge(modifier: Modifier = Modifier) {
    val demo = LocalDemo.current; if (!demo.on) return
    var open by remember { mutableStateOf(false) }; val scope = rememberCoroutineScope()
    Box(modifier.size(44.dp).tap(tr("Demo data is showing")) { open = true }, Alignment.Center) { Glyph(Icon.SPARKLES, 18.dp, Palette.text) }
    if (open) FullSheet { Sheet({ open = false }) {
        Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Caps(tr("Demo data"), 14.0)
            W(tr("Demo data is showing: these numbers are made up so you can see the app before the band arrives."), 15.0, color = Palette.text2)
            com.wateen.app.settings.OutlinedPill("Turn off demo data", Palette.alert) { scope.launch { demo.turn(false) } }
        }
    } }
}

/** Settings > About. */
@Composable
fun DemoSwitch() = SettingsGroup("Preview") {
    val demo = LocalDemo.current; val scope = rememberCoroutineScope(); var busy by remember { mutableStateOf(false) }
    Box { ToggleRow("Demo mode", demo.on != busy) { if (!busy) { busy = true; scope.launch { demo.turn(!demo.on); busy = false } } }
        if (busy) TurningMark(20.dp, Modifier.align(Alignment.CenterEnd).padding(end = 72.dp)) }
    SettingsNote("Fills Sleep, Recovery, Strain, Lab and the Scoreboard with three weeks of made-up band data, so you can look around before the band arrives. Your real data, meals and logs are kept apart and never changed. Turning it off deletes the demo data.")
}
