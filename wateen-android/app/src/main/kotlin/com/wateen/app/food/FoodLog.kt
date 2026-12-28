package com.wateen.app.food

import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import android.content.Context
import com.wateen.app.design.LocalWords
import com.wateen.app.design.Words
import com.wateen.app.home.Eaten
import com.wateen.app.pages.Kept
import com.wateen.shared.intake.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import java.util.UUID
import javax.crypto.SecretKey

/** Everything you ate and drank, and the foods you saved (IntakeLogger). [changed] runs after each log. */
class FoodLog(folder: File, key: () -> SecretKey, log: (String) -> Unit, failed: () -> Unit = {}, private val changed: (added: IntakeEntry?, removed: IntakeEntry?) -> Unit = { _, _ -> }) {
    val entries = Kept(File(folder, "intake.sealed"), IntakeEntry.serializer(), key, log, failed)
    val foods = Kept(File(folder, "foods.sealed"), SavedFood.serializer(), key, log, failed)

    private fun add(e: IntakeEntry) { val n = e.copy(id = UUID.randomUUID().toString()); if (entries.change { all -> (all + n).sortedBy { it.date.t } }) changed(n, null) }
    fun water(ml: Double, at: Moment = Moment.now()) = add(IntakeEntry(IntakeEntry.WATER, ml, at, "Water"))
    fun caffeine(mg: Double, label: String, at: Moment = Moment.now()) = add(IntakeEntry(IntakeEntry.CAFFEINE, mg, at, label))
    fun meal(name: String, kcal: Double, protein: Double?, carbs: Double?, fat: Double?, at: Moment) = add(IntakeEntry(IntakeEntry.MEAL, kcal, at, name, protein, carbs, fat))
    fun delete(e: IntakeEntry) { if (entries.change { all -> all.filter { it.id != e.id } }) changed(null, e) }

    /** Logs a meal eaten before, as it was, with its caffeine. */
    fun again(a: Again, at: Moment) { a.meal.let { meal(it.label, it.amount, it.protein, it.carbs, it.fat, at) }; a.caffeine?.let { caffeine(it, a.meal.label, at) } }
    /** Puts [d] in the place of [e], in one save. [shown] is what [e] was called in the form. */
    fun replace(e: IntakeEntry, d: Draft, shown: String) {
        val n = e.copy(id = UUID.randomUUID().toString(), amount = d.kcal, date = d.date, label = d.name.trim().let { if (it == shown || it.isEmpty()) e.label else it }, protein = d.protein, carbs = d.carbs, fat = d.fat)
        if (entries.change { all -> (all.filter { it.id != e.id } + n).sortedBy { it.date.t } }) changed(n, e)
    }

    /** Logs a reviewed meal, with its caffeine, and keeps it in My foods if asked. */
    fun log(d: Draft, save: Boolean) {
        meal(d.name.trim().ifEmpty { "Meal" }, d.kcal, d.protein, d.carbs, d.fat, d.date)
        d.caffeine?.takeIf { it > 0 }?.let { caffeine(it, d.name, d.date) }
        val now = Moment.now()
        if (save) keep(d)
        if (d.savedID != null) foods.change { all -> all.map { if (it.item.id == d.savedID) it.copy(lastUsed = now, uses = it.uses + 1) else it } }
    }
    /** Saves it in My foods. */
    fun keep(d: Draft) { d.perServing()?.let { f ->
        // The same product has the same barcode; without one, the same name.
        foods.change { all -> all.filterNot { if (f.barcode != null) it.item.barcode == f.barcode else it.item.barcode == null && it.item.name == f.name } + SavedFood(f, Moment.now(), 1) }
    } }
    val doses get() = entries.all.doses
    fun eaten(now: Moment, cal: Cal = Cal()): Eaten = entries.all.on(now, cal).let { t -> Eaten(t.water(), t.filter { it.kind == IntakeEntry.CAFFEINE }.sumOf { it.amount }, t.filter { it.kind == IntakeEntry.MEAL }.sumOf { it.protein ?: 0.0 }) }
}
val LocalFood = staticCompositionLocalOf<FoodLog> { error("no food log") }

/** The built-in foods, from the iPhone's own table. */
fun library(context: Context): FoodLibrary = FoodLibrary.also { l -> if (l.all.isEmpty()) synchronized(l) { if (l.all.isEmpty()) l.load(context.assets.open("foods.txt").use { it.reader().readText() }) } }

/** A logged name in the app's language: built-in foods change with it, typed names stay as typed. */
fun foodName(label: String, w: Words): String {
    if (label == "Caffeine") return w.tr("Caffeine (logged)")
    FoodLibrary.all.firstOrNull { if (w.arabic) it.name == label && it.arabicName != null else it.arabicName == label }?.let { return if (w.arabic) it.arabicName!! else it.name }
    return w.tr(label)
}
/** "2 eggs (120 g)" in the app's language. */
fun servingText(serving: String, arabicServing: String?, w: Words): String {
    if (!w.arabic) return serving
    if (arabicServing != null) return arabicServing
    val t = w.tr(serving); if (t != serving) return t
    return listOf("serving" to "حصة", "ml" to "مل", "kcal" to "سعرة", "g" to "غ", "oz" to "أونصة").fold(serving) { s, (en, ar) -> s.replace(Regex("\\b$en\\b"), ar) }
}
@Composable @ReadOnlyComposable fun foodName(label: String) = foodName(label, LocalWords.current)
