package com.wateen.app.cycle

import androidx.compose.runtime.staticCompositionLocalOf
import com.wateen.app.pages.Kept
import com.wateen.app.settings.Profile
import com.wateen.shared.cycle.CycleModel
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import javax.crypto.SecretKey
import kotlinx.serialization.Serializable

// Period starts and each day's symptoms (CycleStore, SymptomStore, CycleSetup).

enum class Contraception(val key: String, val title: String, val hormonal: Boolean) {
    PILL("pill", "Birth control pills", true), HORMONAL_IUD("hormonalIUD", "Hormonal IUD", true), COPPER_IUD("copperIUD", "Copper IUD", false), PATCH("patch", "Patches", true),
    IMPLANT("implant", "Arm implant", true), RING("ring", "Vaginal ring", true), INJECTION("injection", "Injections", true), NONE("none", "None of the above", false), OTHER("other", "Other", false);
    companion object { fun of(key: String) = entries.firstOrNull { it.key == key } }
}
enum class CycleGoal(val key: String, val title: String) {
    UNDERSTAND("understand", "Understand my cycle"), SYMPTOMS("symptoms", "Track my symptoms"), FERTILITY("fertility", "Understand my fertility"), CONCEIVE("conceive", "Try to conceive"),
    PERIMENOPAUSE("perimenopause", "Monitor perimenopause"), CONDITION("condition", "Manage a hormonal condition"), TRAINING("training", "Optimize my training");
    companion object {
        fun of(saved: String) = saved.split(",").mapNotNull { k -> entries.firstOrNull { it.key == k } }.toSet()
        fun save(goals: Set<CycleGoal>) = entries.filter(goals::contains).joinToString(",") { it.key }
    }
}
enum class Symptom(val key: String, val title: String) {
    CRAMPS("cramps", "Cramps"), BLOATING("bloating", "Bloating"), HEADACHE("headache", "Headache"), BACK_PAIN("backPain", "Back pain"), BREAST_TENDER("breastTender", "Tender breasts"), ACNE("acne", "Acne"),
    FATIGUE("fatigue", "Tired"), CRAVINGS("cravings", "Cravings"), MOOD_LOW("moodLow", "Low mood"), IRRITABLE("irritable", "Irritable"), ANXIOUS("anxious", "Anxious"), POOR_SLEEP("poorSleep", "Poor sleep"),
    SPOTTING("spotting", "Spotting"), HEAVY_FLOW("heavyFlow", "Heavy flow"), LIGHT_FLOW("lightFlow", "Light flow"), NAUSEA("nausea", "Nausea");
    companion object {
        /** How many you can say you usually get. */
        const val MOST = 5
        fun of(saved: String) = saved.split(",").mapNotNull { k -> entries.firstOrNull { it.key == k } }
        fun save(list: List<Symptom>) = list.joinToString(",") { it.key }
    }
}

@Serializable data class CycleDay(val day: Moment, val symptoms: List<String>)

class CycleLog(folder: File, key: () -> SecretKey, log: (String) -> Unit) {
    /** The first day of each period. */
    val starts = Kept(File(folder, "cycle.sealed"), Moment.serializer(), key, log)
    val days = Kept(File(folder, "symptoms.sealed"), CycleDay.serializer(), key, log)
    fun load() { starts.load(); days.load() }

    fun add(m: Moment, cal: Cal = Cal()) = starts.change { all -> (all + cal.startOfDay(m)).distinct().sorted() }
    fun remove(m: Moment) = starts.change { all -> all - m }
    fun on(day: Moment, cal: Cal = Cal()): List<Symptom> = days.all.firstOrNull { cal.sameDay(it.day, day) }?.symptoms.orEmpty().flatMap(Symptom::of)
    fun toggle(s: Symptom, day: Moment, cal: Cal = Cal()) {
        val now = on(day, cal); val next = if (s in now) now - s else now + s
        days.change { all -> all.filterNot { cal.sameDay(it.day, day) } + if (next.isEmpty()) emptyList() else listOf(CycleDay(cal.startOfDay(day), next.map { it.key })) }
    }
    fun model(p: Profile) = CycleModel(starts.all, p.periodLength, p.cycleLength)
    /** For Recovery: null unless it's on, for a woman, with a period logged. The iPhone leaves the period's length at 5 here. */
    fun comparing(p: Profile): CycleModel? = if (p.woman && p.cycle && starts.all.isNotEmpty()) CycleModel(starts.all, typicalLength = p.cycleLength) else null
    /** Symptoms logged on two or more days of this phase, the commonest first. */
    fun common(model: CycleModel, phase: CycleModel.Phase) = days.all.filter { model.phase(it.day) == phase }.flatMap { it.symptoms.flatMap(Symptom::of) }.groupingBy { it }.eachCount().filter { it.value >= 2 }.entries.sortedByDescending { it.value }.take(3).map { it.key }
}
val LocalCycle = staticCompositionLocalOf<CycleLog> { error("no cycle") }
