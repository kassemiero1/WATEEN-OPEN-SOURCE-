package com.wateen.shared.health

import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.MotionState
import com.wateen.shared.time.Moment
import kotlin.math.abs

/** Resting heart rate before and after a logged meal or coffee. Port of InstantResponse.swift. */
data class InstantResponse(
    val eventTime: Moment, val beforeBPM: Double, val afterBPM: Double, val beforeRMSSD: Double?, val afterRMSSD: Double?, val peakMinutes: Double?,
) {
    val deltaBPM: Double get() = afterBPM - beforeBPM
    val isNotable: Boolean get() = abs(deltaBPM) >= 4

    companion object {
        /** Needs 15 resting minutes in the hour before, and between 20 and 90 minutes after. */
        fun evaluate(t: Moment, records: List<BandRecord>): InstantResponse? {
            fun resting(r: BandRecord) = r.bpm != null &&
                (if (r.motion != null) r.motion == MotionState.STILL || r.motion == MotionState.SLEEP else (r.activity ?: 0) == 0)
            fun mean(r: List<BandRecord>) = Stats.mean(r.map { it.bpm!!.toDouble() })!!
            val pre = records.filter { it.time.since(t) in -3600.0..-60.0 && resting(it) }
            val post = records.filter { it.time.since(t) in 1200.0..5400.0 && resting(it) }
            if (pre.size < 900 || post.size < 900) return null
            val byMinute = post.groupBy { (it.time.since(t) / 60).toInt() }
            // The first of the highest 5-minute stretches.
            val peak = byMinute.keys.sorted().map { m -> m to (m until m + 5).flatMap { byMinute[it].orEmpty() } }
                .filter { it.second.size >= 120 }.maxByOrNull { mean(it.second) }?.first
            return InstantResponse(t, mean(pre), mean(post), HRV.rmssd(pre.flatMap { it.rr }), HRV.rmssd(post.flatMap { it.rr }), peak?.toDouble())
        }
    }
}
