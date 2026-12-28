package com.wateen.shared.journal

import com.wateen.shared.ai.jsonIn
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull

// JournalStore.swift.

enum class FollowUp { NONE, TIME, COUNT }
enum class Group(val title: String) { FOOD("Food and drink"), SLEEP("Sleep and evening"), BODY("Body and health"), MIND("Mind and work"), LIFE("Life and travel"), CUSTOM("Your own") }

/** A habit you answer yes or no about each day, with an optional follow-up. */
@Serializable
data class Habit(val id: String, val title: String, val question: String, val group: Group, val followUp: FollowUp = FollowUp.NONE, val womenOnly: Boolean = false) {
    companion object {
        val library = listOf(
            Habit("caffeine", "Caffeine", "Did you have coffee, tea or energy drinks?", Group.FOOD, FollowUp.COUNT),
            Habit("late-meal", "Late meal", "Did you eat within 3 hours of bed?", Group.FOOD, FollowUp.TIME),
            Habit("heavy-dinner", "Heavy dinner", "Was dinner big or heavy (kabsa, mandi, fast food)?", Group.FOOD),
            Habit("sweets-late", "Sweets at night", "Did you have sweets or sugary drinks in the evening?", Group.FOOD),
            Habit("shisha", "Shisha", "Did you smoke shisha?", Group.FOOD, FollowUp.TIME),
            Habit("smoking", "Cigarettes", "Did you smoke cigarettes or vape?", Group.FOOD, FollowUp.COUNT),
            Habit("alcohol", "Alcohol", "Did you drink alcohol?", Group.FOOD, FollowUp.COUNT),
            Habit("water-goal", "Enough water", "Did you drink enough water?", Group.FOOD),
            Habit("fasting", "Fasting", "Did you fast?", Group.FOOD),
            Habit("screens-bed", "Phone in bed", "Did you use your phone or screen in bed?", Group.SLEEP),
            Habit("nap", "Nap", "Did you nap during the day?", Group.SLEEP, FollowUp.TIME),
            Habit("qiyam", "Up at night", "Did you wake for Qiyam, suhoor or a late prayer?", Group.SLEEP),
            Habit("late-sleep", "Late night", "Did you go to bed after 1 AM?", Group.SLEEP),
            Habit("fajr-sleep", "Sleep after Fajr", "Did you go back to sleep after Fajr?", Group.SLEEP),
            Habit("child-woke", "Woken by a child", "Did a child wake you at night?", Group.SLEEP),
            Habit("read-bed", "Read in bed", "Did you read before sleep?", Group.SLEEP),
            Habit("dark-room", "Dark, cool room", "Was your bedroom dark and cool?", Group.SLEEP),
            Habit("late-workout", "Late workout", "Did you train within 3 hours of bed?", Group.BODY),
            Habit("outdoors", "Time outdoors", "Did you spend time outside in daylight?", Group.BODY),
            Habit("sick", "Feeling sick", "Did you feel ill or run down?", Group.BODY),
            Habit("sore", "Sore muscles", "Were your muscles sore?", Group.BODY),
            Habit("joint-pain", "Joint or back pain", "Did your joints or back hurt?", Group.BODY),
            Habit("stretching", "Stretching", "Did you stretch?", Group.BODY),
            Habit("headache", "Headache", "Did you have a headache?", Group.BODY),
            Habit("medication", "Medication", "Did you take any medication?", Group.BODY),
            Habit("supplements", "Supplements", "Did you take supplements (magnesium, vitamin D…)?", Group.BODY),
            Habit("sauna", "Sauna or hot bath", "Did you use a sauna or have a hot bath?", Group.BODY),
            Habit("stressful-day", "Stressful day", "Was it a stressful day?", Group.MIND),
            Habit("work-late", "Worked late", "Did you work late into the evening?", Group.MIND),
            Habit("exams", "Studying hard", "Did you have an exam or a long study day?", Group.MIND),
            Habit("meditation", "Breathing or meditation", "Did you do breathing or meditation?", Group.MIND),
            Habit("social", "Time with people", "Did you spend good time with family or friends?", Group.MIND),
            Habit("gaming", "Late gaming", "Did you play games late at night?", Group.MIND),
            Habit("travel", "Travel", "Did you travel?", Group.LIFE),
            Habit("long-drive", "Long drive", "Did you drive for more than an hour?", Group.LIFE),
            Habit("hot-day", "Very hot day", "Were you out in strong heat?", Group.LIFE),
            Habit("period", "Period", "Are you on your period?", Group.BODY, womenOnly = true),
            Habit("cramps", "Cramps", "Did you have period cramps?", Group.BODY, womenOnly = true),
            Habit("bloating", "Bloating", "Did you feel bloated?", Group.BODY, womenOnly = true),
            Habit("mood-swings", "Mood swings", "Did you have mood swings?", Group.MIND, womenOnly = true),
        )
        val defaults = listOf("caffeine", "late-meal", "screens-bed", "nap", "stressful-day", "late-workout")
        /** Habits that can move the next morning's numbers. */
        val affecting = listOf("late-meal", "heavy-dinner", "sweets-late", "shisha", "smoking", "caffeine", "screens-bed", "qiyam", "late-sleep", "late-workout", "sick", "sore", "stressful-day", "work-late",
            "gaming", "alcohol", "fajr-sleep", "child-woke", "exams", "travel", "long-drive", "hot-day", "nap", "sauna", "meditation", "outdoors")
    }
}

@Serializable data class Answer(val yes: Boolean, val time: Moment? = null, val count: Int? = null)

/** One day's answers. [day] is its start. */
@Serializable data class JournalEntry(val day: Moment, val answers: Map<String, Answer> = emptyMap(), val notes: String = "")

object Journal {
    /** Days in a row, ending today or yesterday, with at least one answer. */
    fun streak(days: List<JournalEntry>, now: Moment, cal: Cal): Int {
        val on = days.filter { it.answers.isNotEmpty() }.map { it.day.t }.toSet()
        val today = cal.startOfDay(now)
        return generateSequence(if (today.t in on) today else cal.startOfDay(today, -1)) { cal.startOfDay(it, -1) }.takeWhile { it.t in on }.count()
    }

    /** Asks for {"habit-id": {"yes": true, "time": "HH:mm", "count": 2}}. */
    fun instructions(habits: List<Habit>): String = """
        You turn a short description of someone's day into journal answers. Habits (id: question):
        LIST
        Reply with ONLY a JSON object. Keys are habit ids that the text clearly answers; leave out anything not mentioned.
        Each value: {"yes": true|false, "time": "HH:mm" (24 h, only if a time is given), "count": number (only if an amount is given)}.
        The text may be in English or Arabic (including Saudi dialect).
    """.trimIndent().replace("LIST", habits.joinToString("\n") { "- ${it.id}: ${it.question}" })

    /** The day with an AI's answers filled in, and how many there were. Only the habits asked about count. */
    fun apply(reply: String, day: JournalEntry, asked: Set<String>, cal: Cal): Pair<JournalEntry, Int> {
        val found = (jsonIn(reply) as? JsonObject).orEmpty().mapNotNull { (id, v) ->
            val a = v as? JsonObject ?: return@mapNotNull null
            fun part(k: String) = a[k] as? JsonPrimitive
            val yes = part("yes")?.booleanOrNull ?: return@mapNotNull null
            if (id !in asked) return@mapNotNull null
            val at = part("time")?.contentOrNull?.split(':')?.mapNotNull { it.trim().toIntOrNull() }?.takeIf { it.size == 2 && it[0] in 0..23 && it[1] in 0..59 }?.let { cal.startOfDay(day.day) + it[0] * 3600.0 + it[1] * 60.0 }
            id to Answer(yes, at, part("count")?.doubleOrNull?.takeIf { it in 0.0..1000.0 }?.toInt())
        }
        return day.copy(answers = day.answers + found) to found.size
    }
}
