package com.wateen.shared.health

/** Adds up a workout from the band's live heart rate, second by second (WorkoutRecorder in LiveWorkout.swift). */
class WorkoutMeter(val zones: HeartZones, private val restingHR: Double, private val burn: BurnModel) {
    var load = 0.0; private set
    var kcal = 0.0; private set
    val zoneMinutes = DoubleArray(5)
    /** Heart rate every 10 seconds. */
    val hr = ArrayList<Double>()
    private var seconds = 0

    val strain: Double get() = StrainScore.fromLoad(load)
    val avgHR: Double? get() = Stats.mean(hr)
    val maxHR: Double? get() = hr.maxOrNull()

    /** One second at [bpm]. */
    fun second(bpm: Double) {
        val share = ((bpm - restingHR) / maxOf(1.0, zones.maxHR - restingHR)).coerceIn(0.0, 1.0)
        load += StrainScore.loadPerMinute(share) / 60
        zones.zone(bpm)?.let { zoneMinutes[it] += 1 / 60.0 }
        kcal += (burn.bmrPerMin + burn.activePerMin(bpm)) / 60
        if (++seconds % 10 == 0) hr += bpm
    }
}
