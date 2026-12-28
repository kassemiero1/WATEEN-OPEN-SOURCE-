package com.wateen.app.health

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.*
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Energy
import androidx.health.connect.client.units.Mass
import androidx.health.connect.client.units.Volume
import com.wateen.app.settings.Choices
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.time.Instant
import java.time.ZoneId
import kotlin.reflect.KClass
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** Today's totals from Health Connect. Null: nothing there, or not allowed. */
data class PhoneMovement(val steps: Double? = null, val distanceKm: Double? = null, val flights: Double? = null, val activeKcal: Double? = null, val totalKcal: Double? = null, val exerciseMin: Double? = null) {
    val empty get() = listOf(steps, distanceKm, flights, activeKcal, totalKcal, exerciseMin).all { it == null }
}

/**
 * Health Connect, Android's Apple Health (HealthSync.swift). Optional: saves the water, caffeine and meals you log, and reads your
 * weight, height and today's movement. Deleting something in Wateen deletes it there too.
 */
class HealthLink(private val context: Context, private val choices: Choices, private val log: (String) -> Unit) {
    enum class State { CONNECTED, OFF, NOT_INSTALLED, UNAVAILABLE }

    private val status get() = HealthConnectClient.getSdkStatus(context)
    private val client by lazy { HealthConnectClient.getOrCreate(context) }
    /** Health Connect allows saving at least one of the things Wateen logs. */
    var allowed by mutableStateOf(false); private set
    var state by mutableStateOf(State.OFF); private set
    val sync get() = choices.on(SYNC)
    private val on get() = sync && allowed
    private val work = CoroutineScope(SupervisorJob() + Dispatchers.IO); private val turn = Mutex()

    /** Looks again at what the person allowed; they can change it in Health Connect at any time. */
    suspend fun look() {
        state = when (status) {
            HealthConnectClient.SDK_UNAVAILABLE -> State.UNAVAILABLE
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> State.NOT_INSTALLED
            else -> { allowed = quietly { client.permissionController.getGrantedPermissions().any { it in WRITE } } ?: false; if (on) State.CONNECTED else State.OFF }
        }
    }
    fun turn(on: Boolean) { choices.turn(SYNC, on); if (state == State.CONNECTED || state == State.OFF) state = if (this.on) State.CONNECTED else State.OFF }

    /** After each log and each deletion, one at a time so a quick undo can't overtake the save. */
    fun follow(added: IntakeEntry?, removed: IntakeEntry?) {
        if (!sync) return
        work.launch { turn.withLock {
            if (!allowed) look()
            if (!on) return@withLock
            quietly { added?.let { e -> record(e)?.let { client.insertRecords(listOf(it)) } } }
            quietly { removed?.let { e -> client.deleteRecords(if (e.kind == IntakeEntry.WATER) HydrationRecord::class else NutritionRecord::class, emptyList(), listOf(e.id)) } }
        } }
    }

    /** Latest weight (kg) and height (cm). */
    suspend fun body(): Pair<Double?, Double?> = quietly { latest(WeightRecord::class)?.weight?.inKilograms } to quietly { latest(HeightRecord::class)?.height?.inMeters?.times(100) }
    private suspend fun <T : Record> latest(type: KClass<T>): T? = client.readRecords(ReadRecordsRequest(type, TimeRangeFilter.before(Instant.now()), ascendingOrder = false, pageSize = 1)).records.firstOrNull()

    suspend fun movement(now: Moment, cal: Cal = Cal()): PhoneMovement? {
        if (!sync) return null
        look(); if (state != State.CONNECTED) return null
        val today = TimeRangeFilter.between(instant(cal.startOfDay(now)), instant(now))
        // One at a time: each can be allowed or refused by itself.
        suspend fun <T : Any> sum(metric: androidx.health.connect.client.aggregate.AggregateMetric<T>, value: (T) -> Double): Double? =
            quietly { client.aggregate(AggregateRequest(setOf(metric), today)).let { r -> if (r.dataOrigins.isEmpty()) null else r[metric]?.let(value)?.takeIf { it > 0 } } }
        return PhoneMovement(sum(StepsRecord.COUNT_TOTAL) { it.toDouble() }, sum(DistanceRecord.DISTANCE_TOTAL) { it.inKilometers }, sum(FloorsClimbedRecord.FLOORS_CLIMBED_TOTAL) { it },
            sum(ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL) { it.inKilocalories }, sum(TotalCaloriesBurnedRecord.ENERGY_TOTAL) { it.inKilocalories }, sum(ExerciseSessionRecord.EXERCISE_DURATION_TOTAL) { it.toMinutes().toDouble() })
    }

    /** Health Connect's own page for this app, or the store when it isn't on the phone yet. */
    fun open() {
        val page = if (status == HealthConnectClient.SDK_AVAILABLE) HealthConnectClient.getHealthConnectManageDataIntent(context) else Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=com.google.android.apps.healthdata"))
        runCatching { context.startActivity(page.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }

    private suspend fun <T> quietly(work: suspend () -> T): T? = try { work() } catch (e: CancellationException) { throw e } catch (e: Exception) { log("Health Connect: ${e.javaClass.simpleName}"); null }

    companion object {
        const val SYNC = "health.sync"
        private val WRITE = setOf(HealthPermission.getWritePermission(HydrationRecord::class), HealthPermission.getWritePermission(NutritionRecord::class))
        val ALL = WRITE + listOf(WeightRecord::class, HeightRecord::class, StepsRecord::class, DistanceRecord::class, FloorsClimbedRecord::class, ActiveCaloriesBurnedRecord::class, TotalCaloriesBurnedRecord::class, ExerciseSessionRecord::class).map { HealthPermission.getReadPermission(it) }
        private fun instant(m: Moment) = Instant.ofEpochMilli((m.t * 1000).toLong())

        /** Health Connect keeps spans, not moments: the second before it was logged. */
        internal fun record(e: IntakeEntry): Record? {
            val to = instant(e.date); val from = to.minusSeconds(1); val zone = ZoneId.systemDefault().rules.getOffset(to); val mine = Metadata.manualEntry(e.id, 1)
            if (e.amount <= 0 && (e.protein ?: 0.0) <= 0 && (e.carbs ?: 0.0) <= 0 && (e.fat ?: 0.0) <= 0) return null
            fun g(v: Double?) = v?.takeIf { it > 0 }?.let(Mass::grams)
            return when (e.kind) {
                IntakeEntry.WATER -> HydrationRecord(from, zone, to, zone, Volume.milliliters(e.amount), mine)
                IntakeEntry.CAFFEINE -> NutritionRecord(from, zone, to, zone, mine, name = e.label, caffeine = Mass.milligrams(e.amount))
                IntakeEntry.MEAL -> NutritionRecord(from, zone, to, zone, mine, name = e.label, energy = e.amount.takeIf { it > 0 }?.let(Energy::kilocalories), protein = g(e.protein), totalCarbohydrate = g(e.carbs), totalFat = g(e.fat))
                else -> null
            }
        }
    }
}
val LocalHealth = staticCompositionLocalOf<HealthLink?> { null }
