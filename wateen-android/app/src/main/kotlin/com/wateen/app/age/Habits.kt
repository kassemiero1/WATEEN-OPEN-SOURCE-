package com.wateen.app.age

import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import com.wateen.app.design.*
import com.wateen.shared.age.HealthspanInput
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt

// The words and scale of each habit (HealthspanInput on the iPhone).

val HealthspanInput.title get() = when (this) {
    HealthspanInput.SLEEP_HOURS -> "Sleep"; HealthspanInput.SLEEP_REGULARITY -> "Sleep regularity"; HealthspanInput.ZONE_LOW -> "Zones 1–3"; HealthspanInput.ZONE_HIGH -> "Zones 4–5"
    HealthspanInput.STRENGTH -> "Strength training"; HealthspanInput.STEPS -> "Steps"; HealthspanInput.VO2_MAX -> "VO2 max"; HealthspanInput.RESTING_HR -> "Resting heart rate"; HealthspanInput.LEAN_MASS -> "Lean body mass"
}

@Composable
fun HealthspanInput.format(v: Double): String = when (this) {
    HealthspanInput.SLEEP_HOURS -> duration((v * 60).roundedInt().toDouble(), isArabic)
    HealthspanInput.SLEEP_REGULARITY, HealthspanInput.LEAN_MASS -> tr("%@%%", grouped(v))
    HealthspanInput.ZONE_LOW, HealthspanInput.ZONE_HIGH, HealthspanInput.STRENGTH -> tr("%@ min/wk", grouped(v))
    HealthspanInput.STEPS -> tr("%@/day", grouped((v / 100).roundedInt() * 100.0))
    HealthspanInput.VO2_MAX -> decimal(v)
    HealthspanInput.RESTING_HR -> tr("%@ bpm", grouped(v))
}

val HealthspanInput.why get() = when (this) {
    HealthspanInput.SLEEP_HOURS -> "Sleeping under 7 hours is linked to higher risk. 7 to 9 hours is the target."
    HealthspanInput.SLEEP_REGULARITY -> "Going to bed and waking at the same times is linked to longer life, even more than sleep length."
    HealthspanInput.ZONE_LOW -> "Moderate activity, like brisk walking. 150 minutes a week is the guideline; more keeps helping up to about 600."
    HealthspanInput.ZONE_HIGH -> "Hard effort, where talking is difficult. Even 20 minutes a week counts."
    HealthspanInput.STRENGTH -> "30 to 60 minutes a week of strength training is linked to the lowest risk. More than that adds little."
    HealthspanInput.STEPS -> "Risk falls with each extra 1,000 steps up to about 8,000 a day, then more slowly."
    HealthspanInput.VO2_MAX -> "Fitness is one of the strongest signs of a long life. Compared with the average for your age and sex."
    HealthspanInput.RESTING_HR -> "A lower resting heart rate during sleep usually means a fitter heart."
    HealthspanInput.LEAN_MASS -> "More muscle for your weight is linked to longer life. Enter it from a body-composition scale."
}

val HealthspanInput.source get() = when (this) {
    HealthspanInput.SLEEP_HOURS -> "Cappuccio et al., Sleep 2010"
    HealthspanInput.SLEEP_REGULARITY -> "Windred et al., Sleep 2024"
    HealthspanInput.ZONE_LOW, HealthspanInput.ZONE_HIGH -> "Lee et al., Circulation 2022"
    HealthspanInput.STRENGTH -> "Momma et al., Br J Sports Med 2022"
    HealthspanInput.STEPS -> "Paluch et al., Lancet Public Health 2022; Banach et al., Eur J Prev Cardiol 2023"
    HealthspanInput.VO2_MAX -> "Kodama et al., JAMA 2009"
    HealthspanInput.RESTING_HR -> "Zhang et al., CMAJ 2016"
    HealthspanInput.LEAN_MASS -> "Srikanthan & Karlamangla, Am J Med 2014"
}

/** The stretch its scale covers. */
val HealthspanInput.scale: ClosedFloatingPointRange<Double> get() = when (this) {
    HealthspanInput.SLEEP_REGULARITY -> 35.0..100.0; HealthspanInput.SLEEP_HOURS -> 5.0..9.0; HealthspanInput.ZONE_LOW -> 0.0..300.0; HealthspanInput.ZONE_HIGH -> 0.0..60.0
    HealthspanInput.STRENGTH -> 0.0..120.0; HealthspanInput.STEPS -> 0.0..16_000.0; HealthspanInput.VO2_MAX -> 15.0..70.0; HealthspanInput.RESTING_HR -> 40.0..80.0; HealthspanInput.LEAN_MASS -> 50.0..95.0
}

@Composable
fun HealthspanInput.end(v: Double): String = when (this) {
    HealthspanInput.SLEEP_REGULARITY, HealthspanInput.LEAN_MASS -> "${v.toInt()}%"
    HealthspanInput.SLEEP_HOURS -> tr("%@h", "${v.toInt()}")
    HealthspanInput.ZONE_LOW, HealthspanInput.ZONE_HIGH, HealthspanInput.STRENGTH -> tr("%@h", "${(v / 60).toInt()}")
    HealthspanInput.STEPS -> if (v == 0.0) "0" else if (isArabic) grouped(v) else "${(v / 1000).toInt()}K"
    else -> "${v.toInt()}"
}
