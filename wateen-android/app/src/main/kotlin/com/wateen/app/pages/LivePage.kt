package com.wateen.app.pages

import android.annotation.SuppressLint
import android.content.Context
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Looper
import android.os.SystemClock
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.keepScreenOn
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.wateen.app.design.*
import com.wateen.app.settings.*
import com.wateen.shared.health.WorkoutMeter
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Records a workout from the band's live heart rate, with its route if asked (LiveWorkout.swift). Lives in the app, so leaving the page or a turn of the phone doesn't stop it. */
class LiveWorkout(private val context: Context, private val bpm: () -> Int?) {
    var meter by mutableStateOf<WorkoutMeter?>(null); private set
    var started by mutableStateOf<Moment?>(null); private set
    var paused by mutableStateOf(false); private set
    var seconds by mutableIntStateOf(0); private set
    var beat by mutableStateOf<Int?>(null); private set
    val route = mutableStateListOf<List<Double>>()
    var km by mutableDoubleStateOf(0.0); private set
    var gps by mutableStateOf(false); private set
    var type by mutableStateOf<String?>("walk")
    var wear by mutableStateOf("wrist")
    private var job: Job? = null
    private var last: Location? = null
    private val places by lazy { context.getSystemService(LocationManager::class.java) }
    private val listener = LocationListener { l ->
        if (paused || !l.hasAccuracy() || l.accuracy >= 30 || started == null) return@LocationListener
        last?.let { km += l.distanceTo(it) / 1000 }
        last = l; route += listOf(l.latitude, l.longitude)
    }

    fun start(m: WorkoutMeter) {
        if (started != null) return
        meter = m; started = Moment.now(); listen()
        job = CoroutineScope(Dispatchers.Main.immediate).launch {
            var done = SystemClock.elapsedRealtime()
            while (true) {
                delay(1000 - (SystemClock.elapsedRealtime() - done).coerceIn(0, 999))
                val passed = ((SystemClock.elapsedRealtime() - done) / 1000).toInt()
                done += passed * 1000L
                beat = bpm()
                // Seconds missed while the phone slept count as time, but not as heart rate.
                if (!paused) { seconds += passed; if (passed > 0) beat?.let { b -> m.second(b.toDouble()) } }
            }
        }
    }
    fun pause() { paused = !paused; if (paused) { quiet(); last = null } else listen() }
    fun gps(on: Boolean) { gps = on; if (started != null) { if (on) listen() else quiet() } }
    @SuppressLint("MissingPermission") private fun listen() { if (gps) runCatching { places.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 3f, listener, Looper.getMainLooper()) }.onFailure { gps = false } }
    private fun quiet() = places.removeUpdates(listener)

    /** The workout to save; null under a minute. */
    fun finish(name: String): ManualActivity? {
        val m = meter; val from = started
        val out = if (m == null || from == null || seconds < 60) null else m.hr.isEmpty().let { none ->
            ManualActivity(name, from, seconds / 60.0, type, wear, m.avgHR, m.maxHR, if (none) null else m.strain, if (none) null else m.kcal.rounded(), m.zoneMinutes.toList(), m.hr.toList(),
                route.takeIf { it.size > 1 }?.toList(), if (route.size > 1) km else null)
        }
        stop(); return out
    }
    fun stop() { job?.cancel(); quiet(); meter = null; started = null; paused = false; seconds = 0; beat = null; route.clear(); km = 0.0; last = null; gps = false }
}

/** Before and during a workout. [askPlace] asks for location, then says whether it may be used. */
@Composable
fun LivePage(w: LiveWorkout, bandBeat: Int?, meter: () -> WorkoutMeter, askPlace: ((Boolean) -> Unit) -> Unit, save: (ManualActivity) -> Unit) {
    val go = LocalGo.current
    var picking by remember { mutableStateOf(false) }
    var ending by remember { mutableStateOf(false) }
    val kind = activityType(w.type)
    val name = kind?.let { tr(it.name) } ?: tr("Workout")
    val m = w.meter
    if (m == null) {
        InnerPage("New workout", closes = true, side = 20.dp) {
            Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(12.dp)) {
                Row(Modifier.fillMaxWidth().tap { picking = true }.background(settingsFill.now, androidx.compose.foundation.shape.RoundedCornerShape(14.dp)).heightIn(min = 64.dp).padding(horizontal = 18.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
                    Glyph(iconOf(kind?.symbol), 26.dp, Palette.activity, 1.7.dp); Caps(kind?.let { tr(it.name) } ?: tr("Choose"), 14.0, modifier = Modifier.weight(1f)); Glyph(Icon.FORWARD, 14.dp, Palette.text2, 2.dp)
                }
                MenuRow("Band worn on", w.wear, wearPlaces.map { it.first to it.second }) { w.wear = it }
                if (kind?.outdoor == true) ToggleRow("Record route with GPS", w.gps) { on -> if (on) askPlace { w.gps(it) } else w.gps(false) }
                SettingsNote(if (bandBeat == null) "The band isn't sending heart rate right now. You can still start; strain fills in once it connects." else "Keep Wateen open during the workout. Heart rate comes live from the band.")
                Spacer(Modifier.height(10.dp))
                SolidButton("Start") { if (kind?.outdoor != true) w.gps(false); w.start(meter()) }
            }
        }
        if (picking) TypePicker(w.type, { picking = false }) { w.type = it; picking = false }
        return
    }
    BackHandler { ending = true }
    InnerPage(name, back = { ending = true }, closes = true, side = 22.dp) {
        Column(Modifier.keepScreenOn().padding(top = 22.dp), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) {
            LeftToRight { W(clockSeconds(w.seconds.toDouble()), 56.0, FontWeight.Bold, face = Face.NUMBER, lines = 1) }
            // The meter's own numbers aren't watched; the seconds redraw them.
            key(w.seconds) {
                Tiles(w.beat?.let { bpm(it.toDouble()) } to "Heart rate", decimal(m.strain) to "Strain", grouped(m.kcal) + " " + tr("kcal") to "Calories")
                w.beat?.let { m.zones.zone(it.toDouble()) }?.let { z ->
                    Row(Modifier.fillMaxWidth().background(zoneTints[z].copy(alpha = 0.15f), androidx.compose.foundation.shape.RoundedCornerShape(12.dp)).padding(16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                        Box(Modifier.size(10.dp).background(zoneTints[z], CircleShape)); W(tr("Zone %lld", z + 1), 17.0, FontWeight.SemiBold, modifier = Modifier.weight(1f))
                        W(tr("%lld–%lld bpm", m.zones.lowerBounds[z].toInt(), m.zones.upperBounds[z].toInt()), 15.0, color = Palette.text2, lines = 1)
                    }
                }
            }
            if (w.gps) Column(Modifier.fillMaxWidth().card().padding(16.dp), Arrangement.spacedBy(8.dp)) {
                Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { W(tr("Distance"), 17.0); W(tr("%@ km", decimal(w.km, 2)), 17.0, color = Palette.text2, lines = 1) }
                Box(Modifier.fillMaxWidth().height(200.dp)) { RouteLine(w.route) }
            }
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(10.dp)) {
                Wide(Modifier.weight(1f)) { SecondaryButton(if (w.paused) "Resume" else "Pause") { w.pause() } }
                Wide(Modifier.weight(1f)) { PrimaryButton("End") { ending = true } }
            }
        }
    }
    if (ending) Sheet({ ending = false }) {
        Column(Modifier.fillMaxWidth().padding(vertical = 14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
            W(tr("End workout?"), 17.0, FontWeight.SemiBold)
            if (w.seconds < 60) W(tr("Workouts under a minute aren't saved."), 14.0, color = Palette.text2)
            SolidButton("Save workout") { ending = false; val done = w.finish(name); if (done != null) { save(done); go("="); go("workout/${done.id}") } else go("") }
            OutlinedPill("Discard", Palette.alert) { w.stop(); go("") }
            WellButton("Keep going") { ending = false }
        }
    }
}
