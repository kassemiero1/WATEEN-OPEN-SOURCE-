package com.wateen.shared.imports

import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.SleepStage
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable

// What a WHOOP export holds, as in WhoopExport.swift.

@Serializable
data class WhoopDay(
    val cycleStart: Moment,
    val recovery: Double? = null,
    val restingHR: Double? = null,
    val hrv: Double? = null,
    val skinTemp: Double? = null,
    val spo2: Double? = null,
    val strain: Double? = null,
    val kcal: Double? = null,
    val maxHR: Double? = null,
    val avgHR: Double? = null,
    val sleepOnset: Moment? = null,
    val wakeOnset: Moment? = null,
    val asleepMin: Double? = null,
    val inBedMin: Double? = null,
    val lightMin: Double? = null,
    val deepMin: Double? = null,
    val remMin: Double? = null,
    val awakeMin: Double? = null,
    val sleepNeedMin: Double? = null,
    val efficiency: Double? = null,
    val respiratoryRate: Double? = null,
    val sleepPerformance: Double? = null,
    val sleepDebtMin: Double? = null,
    val sleepConsistency: Double? = null,
) {
    /** The day it is shown under: the one you woke up on. */
    fun morning(cal: Cal): Moment = cal.startOfDay(wakeOnset ?: (cycleStart + 86400.0))
}

@Serializable
data class WhoopNap(
    val onset: Moment,
    val wake: Moment? = null,
    val asleepMin: Double? = null,
    val inBedMin: Double? = null,
    val lightMin: Double? = null,
    val deepMin: Double? = null,
    val remMin: Double? = null,
    val awakeMin: Double? = null,
)

@Serializable
data class WhoopWorkout(
    val start: Moment,
    val end: Moment? = null,
    val name: String,
    val strain: Double? = null,
    val kcal: Double? = null,
    val avgHR: Double? = null,
    val maxHR: Double? = null,
    val durationMin: Double? = null,
    val zoneMinutes: List<Double>? = null,
)

@Serializable
data class WhoopImport(val days: List<WhoopDay>, val workouts: List<WhoopWorkout>, val journalRows: Int, val naps: List<WhoopNap>? = null) {
    /** Nights for baselines; they need a sleep window. */
    val nights: List<SleepNight>
        get() = days.mapNotNull { d ->
            val onset = d.sleepOnset ?: return@mapNotNull null
            val wake = d.wakeOnset?.takeIf { it > onset } ?: return@mapNotNull null
            val inBed = d.inBedMin ?: (wake.since(onset) / 60)
            val asleep = d.asleepMin ?: inBed
            SleepNight(
                inBed = onset, outOfBed = wake, stages = emptyList(), asleepMinutes = asleep,
                efficiency = d.efficiency?.let { if (it > 1) it / 100 else it } ?: if (inBed > 0) asleep / inBed else 0.0,
                latencyMinutes = 0.0, wakeups = 0,
                minutes = listOf(SleepStage.LIGHT to d.lightMin, SleepStage.DEEP to d.deepMin, SleepStage.REM to d.remMin, SleepStage.AWAKE to d.awakeMin)
                    .mapNotNull { (k, v) -> v?.let { k to it } }.toMap(),
                rmssd = d.hrv, restingHR = d.restingHR, skinTemp = d.skinTemp, source = "whoop", respiratoryRate = d.respiratoryRate,
            )
        }.sortedBy { it.outOfBed }
}
