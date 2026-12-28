package com.wateen.app.backup

import com.wateen.shared.bakeoff.BakeoffMetric
import com.wateen.shared.health.SleepStage
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.serialization.json.*

/**
 * An iPhone backup (Backup.swift) in this app's own lists. Swift saves a date as seconds since 2001 (words in the logs and
 * chats), and a dictionary whose keys aren't words as key, value, key, value.
 */
class IPhone(private val files: Map<String, ByteArray>, private val cal: Cal = Cal()) {
    private val prefs: Map<String, Any?> = files["settings.plist"]?.let { p -> (Plist.read(p) as? Map<*, *>)?.entries?.associate { "${it.key}" to it.value } }.orEmpty()

    private fun parse(b: ByteArray) = Json.parseToJsonElement(b.decodeToString())
    private fun saved(key: String): JsonElement? = when (val v = prefs[key]) { is ByteArray -> parse(v); is String -> parse(v.toByteArray()); else -> null }
    private fun num(key: String) = (prefs[key] as? Number)?.toDouble()
    private fun word(key: String) = prefs[key] as? String
    private fun table(key: String) = (prefs[key] as? Map<*, *>).orEmpty().entries.associate { "${it.key}" to it.value }

    private fun moment(v: JsonElement) = (v as? JsonPrimitive)?.let { p -> JsonPrimitive(if (p.isString) Instant.parse(p.content).toEpochMilli() / 1000.0 else p.double + EPOCH) } ?: v
    /** Every date in it, wherever it is. */
    private fun dated(v: JsonElement): JsonElement = when (v) {
        is JsonObject -> JsonObject(v.mapValues { (k, x) -> if (k in dates) moment(x) else dated(x) })
        is JsonArray -> JsonArray(v.map(::dated))
        else -> v
    }
    private fun JsonElement.each(edit: (JsonObject) -> JsonObject) = JsonArray(jsonArray.map { edit(it.jsonObject) })
    private fun JsonObject.with(vararg new: Pair<String, JsonElement?>) = JsonObject(this + new.mapNotNull { (k, v) -> v?.let { k to it } })
    private fun JsonElement.upper() = JsonPrimitive(jsonPrimitive.content.replace(Regex("([a-z])([A-Z])"), "$1_$2").uppercase())
    private fun stage(v: JsonElement) = JsonPrimitive(SleepStage.of(v.jsonPrimitive.int)!!.name)
    private fun pairs(v: JsonElement?, key: (JsonElement) -> String) = JsonObject((v as? JsonArray).orEmpty().chunked(2).filter { it.size == 2 }.associate { (k, x) -> key(k) to x })
    private fun night(n: JsonObject) = JsonObject(mapOf("rmssd" to JsonNull, "restingHR" to JsonNull, "skinTemp" to JsonNull) + n)
        .with("stages" to JsonArray(n["stages"]!!.jsonArray.map(::stage)), "minutes" to pairs(n["minutes"]) { stage(it).content })
    private fun choice(key: String): JsonObject? = saved(key)?.jsonObject?.let { c ->
        JsonObject(c.mapValues { (_, v) -> JsonObject(pairs(v) { it.jsonPrimitive.content }.filterKeys { k -> BakeoffMetric.entries.any { it.name == k } }) })
    }
    private fun day(m: Double) = Moment(m)

    /** "band/nights" to its entries. A file that can't be understood stops the restore: nothing is left out quietly. */
    fun lists(): Map<String, JsonArray> = buildMap {
        fun put(name: String, v: JsonArray?) { if (v != null) set(name, v) }
        fun file(name: String) = files[name]?.let(::parse)?.let(::dated)
        for (n in listOf("nights", "nights-archive")) put("band/$n", file("band/$n.json")?.each(::night))
        for (n in listOf("days", "days-archive")) put("band/$n", file("band/$n.json")?.each { d -> JsonObject(mapOf("strain" to JsonNull, "recovery" to JsonNull) + d) })
        put("band/reference-stages", file("band/reference-stages.json")?.each { r -> r.with("segments" to r["segments"]!!.each { it.with("stage" to stage(it["stage"]!!)) }) })
        put("band/whoop-import", file("band/whoop-import.json")?.let { w -> JsonArray(listOf(JsonObject(mapOf("at" to JsonPrimitive(num("import.whoop.stamp") ?: 0.0), "data" to w)))) })
        put("band/apple-health-import", file("band/apple-health-import.json")?.jsonObject?.let { h -> JsonArray(listOf(JsonObject(h - "whoopReference").with("nights" to h["nights"]!!.each(::night)))) })
        num("calibration.sleepNeedBefore")?.let { put("band/whoop-tuning", JsonArray(listOf(JsonObject(mapOf("needBefore" to JsonPrimitive(it)))))) }
        num("hr.highestSeen")?.let { put("band/highest", JsonArray(listOf(JsonPrimitive(it)))) }
        fun points(all: List<Pair<Moment, Any?>>) = JsonArray(all.sortedBy { it.first.t }.mapNotNull { (d, v) -> (v as? Number)?.let { JsonObject(mapOf("day" to JsonPrimitive(d.t), "value" to JsonPrimitive(it.toDouble()))) } })
        if ("vo2.history" in prefs) put("band/vo2", points(table("vo2.history").map { (k, v) -> Moment(LocalDate.parse(k).atStartOfDay(ZoneId.systemDefault()).toEpochSecond().toDouble()) to v }))
        if ("vitals.resp" in prefs) put("band/breathing", points(table("vitals.resp").map { (k, v) -> day(k.toDouble()) to v }))
        if ("dashboard.zoneLog" in prefs) put("band/zones", JsonArray(table("dashboard.zoneLog").entries.sortedBy { it.key.toDouble() }.map { (k, v) -> JsonObject(mapOf("day" to JsonPrimitive(k.toDouble()), "minutes" to JsonArray((v as List<*>).map { JsonPrimitive((it as Number).toDouble()) }))) }))
        val manual = BakeoffMetric.entries.mapNotNull { m -> word("bakeoff.manual.${m.name}")?.takeIf { it != "auto" }?.let { m.name to JsonPrimitive(it) } }.toMap()
        if (manual.isNotEmpty() || "bakeoff.choice" in prefs) put("band/lab-picks", JsonArray(listOf(JsonObject(emptyMap()).with("manual" to JsonObject(manual), "choice" to choice("bakeoff.choice"),
            "locked" to choice("bakeoff.locked"), "lockedOn" to num("bakeoff.lockedOn")?.let(::JsonPrimitive), "autoLocked" to JsonPrimitive(prefs["bakeoff.autoLockDone"] == true)))))

        put("log/intake", file("intake.json")?.each { e -> JsonObject(e + ("id" to (e["syncID"] ?: JsonPrimitive(java.util.UUID.randomUUID().toString()))) - "syncID") })
        put("log/foods", file("foods.json")?.each { f -> JsonObject(mapOf("item" to JsonObject(f - "lastUsed" - "uses"), "lastUsed" to f["lastUsed"]!!, "uses" to (f["uses"] ?: JsonPrimitive(0)))) })
        put("log/journal", file("extra/journal.json")?.jsonArray)
        put("log/labs", file("extra/labs.json")?.jsonArray)
        put("log/chats", file("extra/coach-chats.json")?.each { c -> c.with("messages" to c["messages"]!!.each { m -> JsonObject(mapOf("mine" to JsonPrimitive(m["role"]!!.jsonPrimitive.content == "user"), "text" to m["text"]!!)) }) })
        put("log/habits", saved("journal.custom")?.each { h -> h.with("group" to JsonPrimitive("CUSTOM"), "followUp" to h["followUp"]?.upper()) })
        put("log/activities", saved("activities.manual")?.let(::dated)?.jsonArray)
        put("log/activity-log", saved("activity.log")?.let(::dated)?.jsonArray)
        val names = table("activities.names"); val types = table("activities.types")
        if (names.isNotEmpty() || types.isNotEmpty()) put("log/activity-names", JsonArray((names.keys + types.keys).map { k -> JsonObject(mapOf("minute" to JsonPrimitive(k.toLong()))).with("type" to types[k]?.let { JsonPrimitive("$it") }, "name" to names[k]?.let { JsonPrimitive("$it") }) }))
        put("log/vo2-tests", saved("vo2.references")?.let(::dated)?.each { it.with("kind" to it["kind"]!!.upper()) })
        put("log/workouts", saved("strength.templates")?.jsonArray)
        put("log/lifting", saved("strength.sessions")?.let(::dated)?.jsonArray)
        put("log/experiments", saved("lab.experiments")?.let(::dated)?.each { it.with("metric" to it["metric"]!!.upper()) })
        put("log/memory", saved("coach.memory.v2")?.let(::dated)?.each { it.with("kind" to it["kind"]!!.upper()) })
        word("cycle.starts")?.let { put("log/cycle", JsonArray(it.split(',').mapNotNull { s -> s.toDoubleOrNull() }.sorted().map(::JsonPrimitive))) }
        put("log/symptoms", saved("cycle.symptoms")?.jsonObject?.let { all -> JsonArray(all.map { (k, v) -> JsonObject(mapOf("day" to JsonPrimitive(k.toDouble()), "symptoms" to v)) }) })
        put("profile/profile", JsonArray(listOf(profile())))
    }

    private fun profile() = JsonObject(buildMap {
        for ((name, key) in profileKeys) when (val v = prefs[key]) {
            is String -> put(name, JsonPrimitive(v)); is Boolean -> put(name, JsonPrimitive(v))
            is Number -> put(name, if (name in whole) JsonPrimitive(v.toInt()) else JsonPrimitive(v.toDouble()))
        }
    })

    /** The settings both apps have, as this one saves them. [types]: each setting's starting value. */
    fun settings(types: Map<String, Any>): Map<String, Any> = buildMap {
        for ((k, v) in prefs) {
            if (deviceOnly(k) || v == null) continue
            val start = types[k]
            when {
                k == "sleep.wakeSchedule" -> put(k, table(k).entries.joinToString(";") { "${it.key}=${it.value}" })
                k == "achievements.celebrated" -> put(k, table(k).entries.joinToString(";") { "${it.key}=${it.value}" })
                start is Boolean -> if (v is Boolean) put(k, v)
                start is Int -> if (v is Number) put(k, v.toInt())
                start is Double -> if (v is Number) put(k, v.toDouble().toString())
                start is String -> if (v is String) put(k, v)
                k == "journal.habits" -> if (v is List<*>) put("t.$k", v.joinToString(","))
                k == "ai.provider" || k == "ai.baseURL" || k.startsWith("ai.model.") -> if (v is String) put("t.$k", v)
                k.startsWith("bandAlerts.style.") -> if (v is String) put(k, v.uppercase())
                v is Boolean && !k.startsWith("band.") && !k.startsWith("onboarding.") -> put(k, v)
            }
        }
    }

    companion object {
        /** Swift's dates count from the start of 2001. */
        const val EPOCH = 978_307_200.0
        private val dates = setOf("inBed", "outOfBed", "day", "wakeDay", "start", "end", "date", "time", "cycleStart", "cycleEnd", "sleepOnset", "wakeOnset", "onset", "wake", "lastUsed", "started", "updated")
        private val whole = setOf("birthYear", "hijriShift", "suhoorEnd", "iftar", "periodLength", "cycleLength")
        private val profileKeys = mapOf("name" to "profile.name", "sex" to "profile.sex", "birthYear" to "profile.birthYear", "heightCm" to "profile.heightCm", "weightKg" to "profile.weightKg",
            "cycle" to "feature.cycle", "caffeine" to "feature.caffeine", "hijri" to "feature.hijri", "ramadan" to "ramadan.mode", "waterGoal" to "water.goalML", "kcalGoal" to "nutrition.kcalGoal",
            "proteinGoal" to "nutrition.proteinGoal", "carbsGoal" to "nutrition.carbsGoal", "fatGoal" to "nutrition.fatGoal", "activity" to "profile.activity", "weightGoal" to "profile.weightGoal",
            "hijriShift" to "hijri.adjustment", "suhoorEnd" to "ramadan.suhoorEndMinutes", "iftar" to "ramadan.iftarMinutes", "cycleSetUp" to "cycle.setupDone", "contraception" to "cycle.contraception",
            "cycleGoals" to "cycle.goal", "cycleSymptoms" to "cycle.typicalSymptoms", "periodLength" to "cycle.periodLength", "cycleLength" to "cycle.typicalLength")
        /** Settings that belong to one phone, not to the person. */
        fun deviceOnly(k: String) = k.startsWith("demo.") || k.startsWith("health.") || k.startsWith("Apple") || k.startsWith("NS") || k == "ai.connected" || k in setOf("alarm.wakingSince", "alarm.lastDone", "alarm.armedAt", "alarm.pendingBreathCheck")
    }
}
