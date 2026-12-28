package com.wateen.shared.journal

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

/** What the picks are made from. [region] comes from the phone's time zone and region settings ("SA"), never from its location. */
data class About(
    val age: Int, val woman: Boolean = false, val region: String = "", val month: Int = 1,
    /** Cycle tracking, Ramadan mode and caffeine are on. */
    val cycle: Boolean = false, val ramadan: Boolean = false, val caffeine: Boolean = true,
    val active: Boolean = false,
)

/** A habit worth asking this person about, and why. [why] is shown under it. */
data class Pick(val id: String, val why: String)

/** Which habits to start a journal with. Only a start: everything can be added or taken away. */
object JournalPicks {
    const val MOST = 10
    /** Many phones in the region are set to another country, so the clock's city says more. */
    private val cities = mapOf("Asia/Riyadh" to "SA", "Asia/Dubai" to "AE", "Asia/Kuwait" to "KW", "Asia/Qatar" to "QA", "Asia/Bahrain" to "BH", "Asia/Muscat" to "OM", "Africa/Cairo" to "EG", "Asia/Amman" to "JO", "Asia/Beirut" to "LB", "Asia/Baghdad" to "IQ")
    /** The country to pick for, from the phone's time zone and its region setting. */
    fun region(zone: String, country: String) = cities[zone] ?: country
    private val gulf = setOf("SA", "AE", "KW", "QA", "BH", "OM")
    private val shisha = gulf + setOf("EG", "JO", "LB", "IQ", "SY", "PS", "YE", "TN", "MA", "DZ", "LY", "SD", "TR")

    fun of(p: About): List<Pick> = buildList {
        fun add(why: String, vararg ids: String) = ids.forEach { add(Pick(it, why)) }
        if (p.ramadan) add(RAMADAN, "fasting", "qiyam")
        if (p.woman && p.cycle) add(CYCLE, "period", "cramps")
        if (p.caffeine) add(COMMON, "caffeine")
        add(COMMON, "late-meal", "screens-bed", "stressful-day")
        // Tobacco and alcohol are never suggested to anyone under 18.
        if (p.region in gulf) add(PLACE, "heavy-dinner", "fajr-sleep")
        if (p.region in gulf && p.month in 5..9) add(PLACE, "hot-day")
        if (p.region in shisha && p.age >= 18) add(PLACE, "shisha")
        if (p.region.isNotEmpty() && p.region !in shisha && p.age >= 18) add(PLACE, "alcohol")
        when {
            p.age < 25 -> add(AGE, "exams", "gaming")
            p.age < 45 -> add(AGE, "work-late")
            p.age < 60 -> add(AGE, "work-late", "joint-pain")
            else -> add(AGE, "medication", "joint-pain", "nap")
        }
        if (p.active) add(ACTIVE, "late-workout", "sore")
        add(COMMON, "nap", "late-workout")
    }.distinctBy { it.id }.take(MOST)

    const val COMMON = "Often moves sleep and recovery"
    const val PLACE = "For your region"
    const val AGE = "For your age"
    const val CYCLE = "For your cycle"
    const val RAMADAN = "For Ramadan"
    const val ACTIVE = "For how active you are"
}

/** Whether the journal opens by itself, asking about yesterday: once a day, after waking. */
object MorningJournal {
    /** [woke] is the end of last night's sleep when the band has it. [asked] is the day it last opened by itself. */
    fun due(now: Moment, woke: Moment?, asked: Moment?, days: List<JournalEntry>, cal: Cal): Boolean {
        if (asked != null && cal.sameDay(asked, now)) return false
        val yesterday = cal.startOfDay(now, -1)
        if (days.any { cal.sameDay(it.day, yesterday) && it.answers.isNotEmpty() }) return false
        if (woke != null && cal.sameDay(woke, now)) return now.since(woke) in 0.0..8 * 3600.0
        // Without a night, only in the morning, and only once a journal has been started.
        return days.isNotEmpty() && cal.minuteOfDay(now) in 5 * 60 until 12 * 60
    }
}
