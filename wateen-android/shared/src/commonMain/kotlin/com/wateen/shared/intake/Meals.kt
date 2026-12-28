package com.wateen.shared.intake

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

/** The meal an entry belongs to, from its time alone. [minute] is when it is logged on another day. */
enum class MealTime(val title: String, val minute: Int) {
    SUHOOR("Suhoor", 4 * 60), LATE("Late night", 60), BREAKFAST("Breakfast", 8 * 60 + 30), LUNCH("Lunch", 13 * 60 + 30), IFTAR("Iftar", 18 * 60 + 15), DINNER("Dinner", 20 * 60);

    companion object {
        fun of(minute: Int, fasting: Boolean): MealTime = if (fasting) when (minute / 60) { in 0..6 -> SUHOOR; in 7..15 -> LUNCH; in 16..20 -> IFTAR; else -> DINNER }
            else when (minute / 60) { in 0..3 -> LATE; in 4..10 -> BREAKFAST; in 11..16 -> LUNCH; else -> DINNER }
        /** The meals shown even when nothing is logged. */
        fun usual(fasting: Boolean) = if (fasting) listOf(SUHOOR, IFTAR) else listOf(BREAKFAST, LUNCH, DINNER)
    }
}

/** A meal eaten before, to log again in one tap. */
data class Again(val meal: IntakeEntry, val caffeine: Double?, val times: Int)

/** The meals logged most over the last 30 days, each as it was last logged. */
fun List<IntakeEntry>.again(now: Moment, most: Int = 6): List<Again> {
    val recent = filter { it.date > now - 30 * 86400.0 && it.date <= now }
    return recent.filter { it.kind == IntakeEntry.MEAL && it.label != "Meal" }.groupBy { it.label.trim().lowercase() }.values
        .map { all -> val last = all.maxBy { it.date.t }; Again(last, recent.firstOrNull { it.kind == IntakeEntry.CAFFEINE && it.date == last.date && it.label == last.label }?.amount, all.size) }
        .sortedWith(compareByDescending<Again> { it.times }.thenByDescending { it.meal.date.t }).take(most)
}

class FoodDay(val day: Moment, val kcal: Double, val protein: Double)
/** Calories and protein for the seven days ending on [last], oldest first. */
fun List<IntakeEntry>.week(last: Moment, cal: Cal): List<FoodDay> = (6 downTo 0).map { b -> val d = cal.startOfDay(last, -b)
    on(d, cal).filter { it.kind == IntakeEntry.MEAL }.let { m -> FoodDay(d, m.sumOf { it.amount }, m.sumOf { it.protein ?: 0.0 }) } }
