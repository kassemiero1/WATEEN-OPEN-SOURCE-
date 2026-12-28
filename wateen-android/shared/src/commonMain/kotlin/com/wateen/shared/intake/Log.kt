package com.wateen.shared.intake

import com.wateen.shared.ai.MealEstimate
import com.wateen.shared.ai.latinDigits
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import kotlinx.serialization.Serializable

// IntakeEntry.swift, SavedFood.swift and AddFoodSheet.swift's Draft.

/** One logged drink or meal. [amount]: mg for caffeine, ml for water, kcal for a meal. */
@Serializable
data class IntakeEntry(val kind: String, val amount: Double, val date: Moment, val label: String, val protein: Double? = null, val carbs: Double? = null, val fat: Double? = null, val id: String = "") {
    companion object { const val CAFFEINE = "caffeine"; const val WATER = "water"; const val MEAL = "meal" }
}
val List<IntakeEntry>.doses get() = filter { it.kind == IntakeEntry.CAFFEINE }.map { CaffeineDose(it.amount, it.date) }
fun List<IntakeEntry>.on(day: Moment, cal: Cal): List<IntakeEntry> { val a = cal.startOfDay(day); val b = cal.startOfDay(day, 1); return filter { it.date >= a && it.date < b } }
fun List<IntakeEntry>.water() = filter { it.kind == IntakeEntry.WATER }.sumOf { it.amount }

/** A food you saved, per serving. */
@Serializable data class SavedFood(val item: FoodItem, val lastUsed: Moment, val uses: Int = 0)

class CaffeinePreset(val name: String, val milligrams: Double) {
    companion object { val all = listOf(CaffeinePreset("Espresso", 63.0), CaffeinePreset("Coffee", 95.0), CaffeinePreset("Arabic coffee", 30.0), CaffeinePreset("Tea", 47.0), CaffeinePreset("Energy drink", 80.0), CaffeinePreset("Cola", 34.0)) }
}

/** What gets reviewed before logging. Totals for the amount eaten. */
data class Draft(
    val date: Moment, val name: String = "",
    /** The English name, kept when the form shows Arabic. */
    val englishName: String = "", val arabicName: String? = null, val serving: String = "1 serving", val servings: Double = 1.0, val kcal: Double = 0.0,
    val protein: Double? = null, val carbs: Double? = null, val fat: Double? = null, val barcode: String? = null, val brand: String? = null, val arabicServing: String? = null,
    val caffeine: Double? = null, val note: String? = null, val estimate: Boolean = false, val savedID: String? = null,
    /** Per serving, so changing servings rescales. */
    val base: FoodItem? = null,
) {
    /** Scales what's in the form, so numbers you corrected stay corrected. */
    fun scaled(to: Double): Draft {
        val b = base ?: return copy(servings = to)
        if (servings <= 0) return copy(servings = to)
        val f = to / servings; fun tenth(v: Double?) = v?.let { (it * f * 10).rounded() / 10 }
        return copy(servings = to, kcal = (kcal * f).rounded(), protein = tenth(protein), carbs = tenth(carbs), fat = tenth(fat), caffeine = b.caffeine?.let { (it * to).rounded() })
    }
    /** "100 g" or "100 ml" servings: the amount is picked in grams or ml. */
    val per100Unit: String? get() = Regex("100 ?(g|ml)").matchEntire(serving)?.groupValues?.get(1)

    /** For My foods. In Arabic the English name stays the saved one, so English search still works. */
    fun perServing(): FoodItem? {
        val shown = name.trim(); if (shown.isEmpty()) return null
        val n = maxOf(servings, 0.25)
        return FoodItem(if (shown == arabicName && englishName.isNotEmpty()) englishName else shown, arabicName, serving, kcal / n, (protein ?: 0.0) / n, (carbs ?: 0.0) / n, (fat ?: 0.0) / n, barcode, brand)
    }
    companion object {
        fun of(i: FoodItem, arabic: Boolean, now: Moment, estimate: Boolean = false, savedID: String? = null) = Draft(now, if (arabic) i.arabicName ?: i.name else i.name, i.name, i.arabicName, i.serving, 1.0, i.kcal,
            i.protein, i.carbs, i.fat, i.barcode, i.brand, i.arabicServing, i.caffeine, null, estimate, savedID, i)
        fun of(e: MealEstimate, now: Moment) = Draft(now, e.name, kcal = e.kcal, protein = e.protein, carbs = e.carbs, fat = e.fat, note = e.note, estimate = true, serving = "as described")
    }
}

/** No negatives and no runaway values in the log. */
object MealValues {
    const val HINT = "Calories go up to 20,000 and each macro up to 2,000 g, with no negatives."
    fun valid(kcal: Double, vararg macros: Double?) = kcal in 0.0..20_000.0 && macros.all { it == null || it in 0.0..2_000.0 }
}

/** What was typed, in either kind of digits, with a point or a comma. */
fun typedNumber(s: String): Double? = latinDigits(s).trim().replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() }
