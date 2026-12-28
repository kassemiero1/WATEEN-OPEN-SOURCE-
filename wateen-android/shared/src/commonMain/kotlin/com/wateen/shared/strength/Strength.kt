package com.wateen.shared.strength

import com.wateen.shared.ai.jsonIn
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import kotlin.random.Random

// Strength Trainer (StrengthStore.swift). Logged lifting never changes Strain.

private fun newId() = Random.nextLong().toULong().toString(16) + Random.nextLong().toULong().toString(16)

@Serializable data class LiftSet(val kg: Double? = null, val reps: Int? = null, val done: Boolean = false, val id: String = newId())
@Serializable data class Exercise(val name: String, val sets: List<LiftSet>, val id: String = newId()) {
    companion object { fun plain(name: String, reps: Int? = 10, sets: Int = 3) = Exercise(name, List(sets) { LiftSet(reps = reps) }) }
}
/** A workout you build. */
@Serializable data class Template(val name: String, val exercises: List<Exercise>, val id: String = newId())
/** A workout you log. */
@Serializable data class Session(val name: String, val start: Moment, val exercises: List<Exercise>, val minutes: Double = 0.0, val id: String = newId()) {
    val doneSets get() = exercises.flatMap { it.sets }.filter { it.done }
    /** Weight × reps over every finished set, in kg. */
    val volume get() = doneSets.sumOf { (it.kg ?: 0.0) * (it.reps ?: 0) }
    /** Only what was finished; null when nothing was. */
    fun finished(): Session? = copy(exercises = exercises.map { e -> e.copy(sets = e.sets.filter { it.done }) }.filter { it.sets.isNotEmpty() }).takeIf { it.exercises.isNotEmpty() }
}
/** The heaviest finished set of an exercise; 0 kg: the most reps without weight. */
data class Record(val exercise: String, val kg: Double, val reps: Int, val at: Moment)

object Strength {
    /** Heaviest finished set per exercise; ties go to more reps. */
    fun records(sessions: List<Session>): Map<String, Record> {
        val out = mutableMapOf<String, Record>()
        for (s in sessions) for (e in s.exercises) for (set in e.sets) {
            val kg = set.kg ?: continue; val reps = set.reps ?: continue
            if (!set.done || kg <= 0 || reps <= 0) continue
            val old = out[e.name]
            if (old == null || kg > old.kg || (kg == old.kg && reps > old.reps)) out[e.name] = Record(e.name, kg, reps, s.start)
        }
        return out
    }
    /** Records [new] sets over what was lifted [before]. */
    fun broken(before: List<Session>, new: Session): List<Record> {
        val old = records(before)
        return records(before + new).values.filter { r -> r.at == new.start && (old[r.exercise]?.let { r.kg > it.kg || (r.kg == it.kg && r.reps > it.reps) } ?: true) }.sortedBy { it.exercise }
    }
    fun bestReps(sessions: List<Session>, exercise: String): Record? {
        var best: Record? = null
        for (s in sessions) for (e in s.exercises) if (e.name == exercise) for (set in e.sets) if (set.done && (set.kg ?: 0.0) == 0.0) { val r = set.reps ?: continue; if (r > (best?.reps ?: 0)) best = Record(exercise, 0.0, r, s.start) }
        return best
    }
    /** The last finished sets of an exercise, to fill the next session. */
    fun last(sessions: List<Session>, exercise: String): List<LiftSet>? = sessions.lastOrNull { s -> s.exercises.any { it.name == exercise } }?.exercises?.first { it.name == exercise }?.sets?.map { LiftSet(it.kg, it.reps) }

    fun week(now: Moment, cal: Cal): Moment = cal.startOfDay(now).let { cal.addingDays(it, 1 - cal.weekday(it)) }
    /** Volume per week, oldest first. */
    fun weekly(sessions: List<Session>, now: Moment, cal: Cal, weeks: Int = 8): List<Pair<Moment, Double>> = (weeks - 1 downTo 0).map { i ->
        val from = cal.addingDays(week(now, cal), -7 * i); val to = cal.addingDays(from, 7)
        from to sessions.filter { it.start >= from && it.start < to }.sumOf { it.volume }
    }
    /** A session from a plan, with last time's weights filled in. */
    fun begin(t: Template, name: String, now: Moment, sessions: List<Session>) = Session(name, now, t.exercises.map { e ->
        val last = last(sessions, e.name)
        Exercise(e.name, e.sets.mapIndexed { i, s -> LiftSet(s.kg ?: last?.getOrNull(i)?.kg ?: last?.lastOrNull()?.kg, s.reps ?: last?.getOrNull(i)?.reps) })
    })

    val groups = listOf(
        "Chest" to listOf("Bench press", "Incline bench press", "Dumbbell bench press", "Push-up", "Chest fly", "Dips"),
        "Back" to listOf("Deadlift", "Pull-up", "Lat pulldown", "Barbell row", "Seated cable row", "Dumbbell row"),
        "Legs" to listOf("Back squat", "Front squat", "Leg press", "Romanian deadlift", "Lunge", "Leg curl", "Leg extension", "Hip thrust", "Calf raise"),
        "Shoulders" to listOf("Overhead press", "Dumbbell shoulder press", "Lateral raise", "Rear delt fly", "Face pull"),
        "Arms" to listOf("Barbell curl", "Dumbbell curl", "Hammer curl", "Triceps pushdown", "Skull crusher"),
        "Core" to listOf("Plank", "Hanging leg raise", "Cable crunch"),
    )
    val all = groups.flatMap { it.second }
    /** The main lifts always show among the records. */
    val keyLifts = listOf("Deadlift", "Overhead press", "Barbell row", "Back squat", "Front squat", "Bench press", "Pull-up")

    private fun plan(name: String, vararg e: Pair<String, Int?>) = Template(name, e.map { Exercise.plain(it.first, it.second) })
    val workouts = listOf(
        plan("Push day", "Bench press" to 8, "Overhead press" to 8, "Incline bench press" to 10, "Lateral raise" to 12, "Triceps pushdown" to 12),
        plan("Pull day", "Deadlift" to 5, "Pull-up" to 8, "Barbell row" to 8, "Face pull" to 15, "Barbell curl" to 12),
        plan("Leg day", "Back squat" to 8, "Romanian deadlift" to 8, "Leg press" to 12, "Leg curl" to 12, "Calf raise" to 15),
        plan("Full body", "Back squat" to 8, "Bench press" to 8, "Barbell row" to 8, "Overhead press" to 10, "Plank" to null),
        plan("Upper body", "Dumbbell bench press" to 10, "Lat pulldown" to 10, "Dumbbell shoulder press" to 10, "Seated cable row" to 10, "Hammer curl" to 12),
        plan("Lower body", "Front squat" to 8, "Hip thrust" to 10, "Lunge" to 10, "Leg extension" to 12, "Hanging leg raise" to 12),
    )

    /** Instructions for "Generate with AI": reply with one workout as JSON. */
    val instructions = """
        You build one gym workout from a short request. Use these exercise names where they fit:
        ${all.joinToString(", ")}.
        Reply with ONLY a JSON object: {"name": "short workout name", "exercises": [{"name": "exercise", "sets": 3, "reps": 10}]}.
        4 to 7 exercises, 2 to 5 sets each, reps 1 to 20. No weights. The request may be in English or Arabic (including Saudi dialect);
        write the workout name in the request's language and keep exercise names in English exactly as listed.
    """.trimIndent()

    fun parse(reply: String): Template? {
        val o = jsonIn(reply) ?: return null
        fun text(e: JsonElement?) = (e as? JsonPrimitive)?.takeIf { it.isString }?.content
        fun number(e: JsonElement?) = (e as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull?.toInt()
        val list = (o["exercises"] as? JsonArray)?.mapNotNull { it as? JsonObject }?.mapNotNull { e ->
            val name = text(e["name"])?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            Exercise.plain(name, number(e["reps"])?.coerceIn(1, 30), (number(e["sets"]) ?: 3).coerceIn(1, 6))
        }.orEmpty()
        return if (list.isEmpty()) null else Template(text(o["name"]) ?: "Workout", list)
    }
}
