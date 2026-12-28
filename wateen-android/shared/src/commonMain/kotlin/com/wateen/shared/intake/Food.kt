package com.wateen.shared.intake

import com.wateen.shared.stripMarks
import com.wateen.shared.time.rounded
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

// Nutrition/Food.swift + OpenFoodFacts.swift. The library table itself is
// the iPhone's FoodLibraryData.swift, read at runtime.

@Serializable
data class FoodItem(
    val name: String,
    val arabicName: String? = null,
    val serving: String,
    val kcal: Double,
    val protein: Double,
    val carbs: Double,
    val fat: Double,
    val barcode: String? = null,
    val brand: String? = null,
    val arabicServing: String? = null,
    val caffeine: Double? = null,
    val category: String? = null,
) {
    val id: String get() = barcode ?: "$name|$serving"

    fun matches(query: String): Boolean {
        val q = fold(query)
        if (q.isEmpty()) return true
        return listOf(name, arabicName ?: "", brand ?: "").any { fold(it).contains(q) }
    }

    companion object {
        private val map = mapOf('أ' to 'ا', 'إ' to 'ا', 'آ' to 'ا', 'ى' to 'ي', 'ة' to 'ه', 'ؤ' to 'و', 'ئ' to 'ي')

        /** Lowercase, strip diacritics and tashkeel, unify alef/ya/ta marbuta forms. */
        fun fold(s: String): String {
            // Arabic letters first (stripping marks would split them).
            val mapped = s.map { map[it] ?: it }.joinToString("").lowercase()
            return stripMarks(mapped).filterNot { it in '\u064B'..'\u0652' || it == '\u0640' }.trim()
        }
    }
}

object FoodLibrary {
    var categories: List<String> = emptyList(); private set
    var all: List<FoodItem> = emptyList(); private set

    /** Loads the iPhone's FoodLibraryData.swift source text. */
    fun load(swiftSource: String) {
        val cats = Regex("categories[^=]*=\\s*\\[([\\s\\S]*?)]").find(swiftSource)?.groupValues?.get(1)
            ?.let { Regex("\"((?:[^\"\\\\]|\\\\.)*)\"").findAll(it).map { m -> m.groupValues[1] }.toList() } ?: emptyList()
        categories = cats
        all = swiftSource.split("\n").mapNotNull { raw ->
            val line = raw.trim()
            val f = line.split("|")
            if (f.size != 11) return@mapNotNull null
            val c = f[0].toIntOrNull() ?: return@mapNotNull null
            if (c !in cats.indices) return@mapNotNull null
            val kcal = f[5].toDoubleOrNull() ?: return@mapNotNull null
            val p = f[6].toDoubleOrNull() ?: return@mapNotNull null
            val carbs = f[7].toDoubleOrNull() ?: return@mapNotNull null
            val fat = f[8].toDoubleOrNull() ?: return@mapNotNull null
            FoodItem(f[1], f[2], f[3], kcal, p, carbs, fat, brand = f[10].ifEmpty { null }, arabicServing = f[4],
                caffeine = f[9].toDoubleOrNull(), category = cats[c])
        }
    }

    fun search(query: String): List<FoodItem> {
        val q = FoodItem.fold(query)
        val hits = all.filter { it.matches(query) }
        if (q.isEmpty()) return hits
        fun starts(f: FoodItem) = listOf(f.name, f.arabicName ?: "").any { FoodItem.fold(it).startsWith(q) }
        return hits.filter(::starts) + hits.filter { !starts(it) }
    }
}

object OpenFoodFacts {
    fun productURL(barcode: String): String? {
        val digits = barcode.filter { it.isDigit() }
        if (digits.length !in 6..14) return null
        return "https://world.openfoodfacts.org/api/v2/product/$digits.json?fields=product_name,product_name_ar,product_name_en,brands,serving_size,serving_quantity,nutriments"
    }

    fun parse(data: String, barcode: String): FoodItem? {
        val root = runCatching { Json.parseToJsonElement(data) as? JsonObject }.getOrNull() ?: return null
        val status = root["status"] as? JsonPrimitive
        if (status?.contentOrNull != "1" && status?.contentOrNull != "success") return null
        val p = root["product"] as? JsonObject ?: return null
        val n = p["nutriments"] as? JsonObject ?: JsonObject(emptyMap())
        fun text(o: JsonObject, k: String) = (o[k] as? JsonPrimitive)?.contentOrNull
        fun str(k: String) = text(p, k)?.ifEmpty { null }
        fun num(k: String) = text(n, k)?.toDoubleOrNull()
        val hasServing = num("energy-kcal_serving") != null
        val per = if (hasServing) "_serving" else "_100g"
        val kcal = num("energy-kcal$per") ?: num("energy$per")?.let { it / 4.184 } ?: return null
        val serving = if (!hasServing) "100 g" else str("serving_size") ?: text(p, "serving_quantity")?.toDoubleOrNull()?.let { "${it.toInt()} g" } ?: "1 serving"
        val ar = str("product_name_ar")
        return FoodItem(str("product_name_en") ?: str("product_name") ?: ar ?: "Product $barcode", ar, serving, kcal.rounded(),
            num("proteins$per") ?: 0.0, num("carbohydrates$per") ?: 0.0, num("fat$per") ?: 0.0, barcode = barcode, brand = str("brands")?.split(",")?.first()?.trim())
    }
}
