package com.wateen.app.pages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalContext
import com.wateen.app.band.SealedList
import com.wateen.app.design.*
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import java.io.File
import java.util.UUID
import javax.crypto.SecretKey

/** A sealed list the pages can show: drawn again when it changes. Nothing changes on screen that couldn't be saved. */
class Kept<T>(file: File, type: KSerializer<T>, key: () -> SecretKey, log: (String) -> Unit, private val failed: () -> Unit = {}) {
    private val saved = SealedList(file, type, key, log)
    private var loaded = false
    private var shown by mutableStateOf(emptyList<T>())
    val all: List<T> get() { if (!loaded) load(); return shown }
    @Synchronized fun load() { if (!loaded) { loaded = true; shown = saved.read() } }
    fun change(edit: (List<T>) -> List<T>): Boolean { load(); return saved.change(edit).also { if (it) shown = saved.read() else failed() } }
}

/** An activity you added or recorded (ActivityStore.Manual). */
@Serializable
data class ManualActivity(
    val name: String, val start: Moment, val minutes: Double, val type: String? = null, val wear: String? = null, val avgHR: Double? = null, val maxHR: Double? = null,
    val strain: Double? = null, val kcal: Double? = null, val zoneMinutes: List<Double>? = null, val hr: List<Double>? = null, val route: List<List<Double>>? = null,
    val distanceKm: Double? = null, val notes: String? = null, val id: String = UUID.randomUUID().toString(),
)

/** The name or type you gave a detected activity; [minute] is when it started. */
@Serializable data class ActivityName(val minute: Long, val type: String? = null, val name: String? = null)

/** A detected activity as it was measured, to set the next ones against (ActivityLog). */
@Serializable
data class LoggedActivity(val start: Moment, val minutes: Double, val strain: Double, val kcal: Double, val avgHR: Double, val maxHR: Double, val zoneShare: List<Double>? = null)

/** Your activities (ActivityStore, WorkoutTypeGuess, ActivityLog). */
class Activities(folder: File, key: () -> SecretKey, log: (String) -> Unit, failed: () -> Unit = {}, /** Where names for found workouts go. */ found: File = folder) {
    val manual = Kept(File(folder, "activities.sealed"), ManualActivity.serializer(), key, log, failed)
    val names = Kept(File(found, "activity-names.sealed"), ActivityName.serializer(), key, log, failed)
    val log = Kept(File(found, "activity-log.sealed"), LoggedActivity.serializer(), key, log)
    /** VO2 max results you typed in. */
    val vo2Tests = Kept(File(folder, "vo2-tests.sealed"), com.wateen.shared.age.VO2Reference.serializer(), key, log, failed)

    private fun minute(m: Moment) = (m.t / 60).toLong()
    fun nameOf(w: DetectedWorkout) = names.all.firstOrNull { it.minute == minute(w.start) }
    fun confirm(w: DetectedWorkout, type: String) = put(w) { it.copy(type = type) }
    fun rename(w: DetectedWorkout, name: String) = put(w) { it.copy(name = name) }
    private fun put(w: DetectedWorkout, edit: (ActivityName) -> ActivityName) { val m = minute(w.start); names.change { all -> all.filter { it.minute != m } + edit(all.firstOrNull { it.minute == m } ?: ActivityName(m)) } }

    /** Strength training you added in the last 7 days, in minutes (Home's dashboard). */
    fun strengthWeek(now: Moment, types: List<ActivityType>) = manual.all.filter { it.start >= now - 7 * 86400.0 && isStrength(it.type, types) }.sumOf { it.minutes }

    fun typeId(w: DetectedWorkout): String = nameOf(w)?.type ?: guess(w)
    fun isStrength(id: String?, types: List<ActivityType>) = id == "gym" || types.firstOrNull { it.id == id }?.group == "strength"
    /** Minutes of strength training: detected workouts of a strength type, and ones you added. */
    fun strengthMinutes(w: List<DetectedWorkout>, day: Moment, types: List<ActivityType>, cal: Cal): Double =
        w.filter { isStrength(typeId(it), types) }.sumOf { it.minutes } + manual.all.filter { cal.sameDay(it.start, day) && isStrength(it.type, types) }.sumOf { it.minutes }

    /** Adds or replaces what was found; older entries that start inside [covering] and weren't found again go. */
    fun note(found: List<LoggedActivity>, covering: ClosedFloatingPointRange<Double>? = null) {
        if (found.isEmpty() && covering == null) return
        log.change { all ->
            val rest = all.filter { old -> found.none { kotlin.math.abs(it.start.since(old.start)) < 600 } && !(covering != null && old.start.t in covering) }
            (rest + found).sortedBy { it.start.t }.takeLast(400)
        }
    }
    /** The 30 days before [m]. */
    fun month(m: Moment) = log.all.filter { it.start.t < m.t - 60 && it.start.t > m.t - 30 * 86400.0 }

    companion object {
        /** Only what the steps make plain (WorkoutTypeGuess.guess). */
        fun guess(w: DetectedWorkout): String {
            val pace = w.stepsPerMinute ?: 0.0
            return when { pace >= 140 -> if (w.minutes < 15 && w.maxHR - w.avgHR > 30) "sprint" else "run"; pace >= 80 -> if (w.minutes >= 75) "hike" else "walk"; else -> "other" }
        }
    }
}

val LocalActivities = staticCompositionLocalOf<Activities> { error("no activities") }

@Composable fun activityTypes(): List<ActivityType> = Learn.of(LocalContext.current).types
@Composable fun activityType(id: String?): ActivityType? = activityTypes().firstOrNull { it.id == id }

/** Your own name first, then the type. */
@Composable
fun activityTitle(w: DetectedWorkout): String {
    val n = LocalActivities.current.nameOf(w)
    n?.name?.let { return it }
    val id = n?.type ?: Activities.guess(w)
    // One it can't place is "Activity", not "Other".
    return tr(if (id == "other" && n?.type == null) "Activity" else activityType(id)?.name ?: "Activity")
}
@Composable fun activityIcon(w: DetectedWorkout): Icon = iconOf(activityType(LocalActivities.current.typeId(w))?.symbol)

/** Wateen's own drawing for each of the iPhone's symbols. */
fun iconOf(symbol: String?): Icon = when (symbol?.removePrefix("figure.")) {
    "walk", "walk.motion" -> Icon.WALK; "run", "run.circle" -> Icon.RUN; "tennis", "squash" -> Icon.TENNIS; "soccer", "handball" -> Icon.SOCCER; "strengthtraining.traditional" -> Icon.LIFTING
    "outdoor.cycle" -> Icon.BIKE; "pool.swim", "open.water.swim" -> Icon.SWIM; "hiking" -> Icon.HIKE; "run.treadmill" -> Icon.TREADMILL; "indoor.cycle" -> Icon.BIKE_IN; "elliptical" -> Icon.ELLIPTICAL
    "stair.stepper" -> Icon.STAIRS; "indoor.rowing" -> Icon.ROW; "highintensity.intervaltraining" -> Icon.BOLT; "jumprope" -> Icon.ROPE; "dance" -> Icon.DANCE; "step.training" -> Icon.BOX_STEP
    "cross.training" -> Icon.CROSS; "core.training" -> Icon.CORE; "pilates" -> Icon.PILATES; "boxing" -> Icon.BOXING; "kickboxing", "martial.arts" -> Icon.KICK; "wrestling" -> Icon.WRESTLE; "climbing" -> Icon.CLIMB
    "basketball" -> Icon.BASKET; "volleyball" -> Icon.VOLLEY; "badminton" -> Icon.BADMINTON; "table.tennis" -> Icon.TABLE; "golf" -> Icon.GOLF; "cricket" -> Icon.CRICKET; "baseball" -> Icon.BASEBALL
    "american.football", "rugby" -> Icon.RUGBY; "hockey" -> Icon.HOCKEY; "skating" -> Icon.SKATE; "skiing.downhill" -> Icon.SKI; "snowboarding" -> Icon.BOARD; "equestrian.sports" -> Icon.HORSE
    "archery" -> Icon.BOW; "fencing" -> Icon.FENCE; "surfing" -> Icon.SURF; "water.fitness" -> Icon.PADDLE; "sailboat.fill" -> Icon.BOAT; "yoga" -> Icon.YOGA; "flexibility", "cooldown" -> Icon.STRETCH
    "wind" -> Icon.WIND; "taichi" -> Icon.TAICHI; "mind.and.body" -> Icon.MEDITATE; "flame" -> Icon.FLAME; "snowflake" -> Icon.SNOW; "shower" -> Icon.SHOWER; "bathtub" -> Icon.BATH; "hands.sparkles" -> Icon.HANDS
    "cross.case" -> Icon.CASE; "bed.double" -> Icon.BED; "house.fill" -> Icon.HOUSE; "leaf.fill" -> Icon.LEAF; "and.child.holdinghands" -> Icon.PEOPLE; "hammer.fill" -> Icon.HAMMER; "stand" -> Icon.STAND
    null -> Icon.STAND
    else -> Icon.MIXED
}

/** Calories for one activity (BurnProfile.kcal). */
fun kcalOf(w: DetectedWorkout, epochs: List<Epoch>, model: BurnModel): Double {
    val inside = epochs.filter { it.start >= w.start && it.start < w.end }
    return if (inside.none { it.bpm != null }) model.kcal(w.avgHR, w.minutes) else EnergyBurn.of(inside, w.minutes * 60, model).totalKcal
}
