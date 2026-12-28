package com.wateen.shared.intake

import com.wateen.shared.age.Sex
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.ln
import kotlinx.serialization.Serializable

// Port of Caffeine.swift, Hydration.swift, SleepPlan.swift and EnergyTarget.swift.

@Serializable
data class CaffeineDose(val milligrams: Double, val time: Moment)

data class CaffeinePoint(val time: Moment, val milligrams: Double)

/** Caffeine still in the body: each drink counts in full when logged, then halves every [halfLifeHours]. An estimate. */
class CaffeineModel(val halfLifeHours: Double = 5.0) {
    private val rate = ln(2.0) / halfLifeHours
    /** Seconds back that drinks still matter. */
    val lookback: Double get() = maxOf(36.0, halfLifeHours * 7) * 3600

    fun amount(at: Moment, doses: List<CaffeineDose>): Double =
        doses.filter { it.time <= at }.sumOf { it.milligrams * exp(-rate * (at.since(it.time) / 3600)) }

    fun curve(from: Moment, to: Moment, step: Double = 600.0, doses: List<CaffeineDose>): List<CaffeinePoint> =
        if (to <= from) emptyList()
        else (0..floor(to.since(from) / step).toInt()).map { from + it * step }.map { CaffeinePoint(it, amount(it, doses)) }

    /** When the level drops below [threshold], from drinks already taken. */
    fun timeBelow(threshold: Double, after: Moment, doses: List<CaffeineDose>, horizonHours: Double = 48.0): Moment? {
        val now = amount(after, doses)
        if (now < threshold) return after
        val hours = ln(now / threshold) / rate
        return if (hours <= horizonHours) after + (hours * 3600 + 1) else null
    }
}

@Serializable
data class WaterEntry(val milliliters: Double, val time: Moment)

object Hydration {
    val PRESETS = listOf(250.0, 500.0, 750.0)

    /** Total for each of the last [days] days, oldest first. */
    fun dailyTotals(entries: List<WaterEntry>, endingOn: Moment, days: Int = 7, cal: Cal = Cal()): List<Pair<Moment, Double>> =
        (days - 1 downTo 0).map { back ->
            val start = cal.startOfDay(endingOn, plusDays = -back)
            val next = cal.startOfDay(start, plusDays = 1)
            start to entries.filter { it.time >= start && it.time < next }.sumOf { it.milliliters }
        }
    fun total(entries: List<WaterEntry>, on: Moment, cal: Cal = Cal()): Double = dailyTotals(entries, on, 1, cal).first().second
}

/** Tonight's bedtime, wind-down, last meal and coffee cut-off, from the wake time and need. */
data class SleepPlan(val wake: Moment, val bedtime: Moment, val coffeeCutoff: Moment?, val caffeineAtBedtime: Double) {
    val windDown: Moment get() = bedtime - 30 * 60.0
    val lastMeal: Moment get() = bedtime - 3 * 3600.0

    companion object {
        fun of(now: Moment, wakeMinutes: Int, needHours: Double, caffeine: CaffeineModel, doses: List<CaffeineDose>, threshold: Double,
               latencyMinutes: Double = 15.0, coffeeMG: Double = 95.0, cal: Cal = Cal()): SleepPlan {
            val today = cal.startOfDay(now) + wakeMinutes * 60.0
            val wake = if (today > now + 3 * 3600.0) today else cal.addingDays(today, 1)
            val bed = wake - (needHours * 3600 + latencyMinutes * 60)
            var t = bed - 300.0
            // The latest coffee that stays under the level at bedtime and for 90 minutes after.
            while (t >= now && listOf(0, 1800, 3600, 5400).any { caffeine.amount(bed + it.toDouble(), doses + CaffeineDose(coffeeMG, t)) > threshold }) t -= 300.0
            return SleepPlan(wake, bed, if (t >= now) Moment(floor(t.t / 300) * 300) else null, caffeine.amount(bed, doses))
        }
    }
}

enum class ActivityLevel(val key: String, val factor: Double) {
    SEDENTARY("sedentary", 1.2), LIGHT("light", 1.375), MODERATE("moderate", 1.55), ACTIVE("active", 1.725), VERY_ACTIVE("veryActive", 1.9)
}

/** [key] is what the iPhone saves ("gain" is Bulk). */
enum class WeightGoal(val key: String, val multiplier: Double, val proteinPerKg: Double) {
    LOSE("lose", 0.8, 2.0), CUT("cut", 0.8, 2.2), RECOMP("recomp", 0.95, 2.2), MAINTAIN("maintain", 1.0, 1.6), MUSCLE("muscle", 1.08, 2.0), GAIN("gain", 1.15, 1.8)
}

/** Daily calories and macros (Mifflin-St Jeor x activity x goal). */
data class EnergyTarget(val restingKcal: Double, val maintenanceKcal: Double, val kcal: Double, val proteinG: Double, val carbsG: Double, val fatG: Double) {
    companion object {
        fun of(sex: Sex, age: Int, heightCm: Double, weightKg: Double, activity: ActivityLevel, goal: WeightGoal): EnergyTarget {
            val resting = 10 * weightKg + 6.25 * heightCm - 5 * age + (if (sex == Sex.MALE) 5 else -161)
            val maintenance = resting * activity.factor
            val kcal = (maxOf(if (sex == Sex.MALE) 1500.0 else 1200.0, maintenance * goal.multiplier) / 10).rounded() * 10
            val protein = (weightKg * goal.proteinPerKg).rounded()
            val fat = (kcal * 0.27 / 9).rounded()
            return EnergyTarget(resting, maintenance, kcal, protein, maxOf(0.0, ((kcal - protein * 4 - fat * 9) / 4).rounded()), fat)
        }
    }
}
