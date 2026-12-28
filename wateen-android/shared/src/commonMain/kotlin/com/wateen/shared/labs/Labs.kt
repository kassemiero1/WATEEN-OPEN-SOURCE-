package com.wateen.shared.labs

import com.wateen.shared.ai.jsonIn
import com.wateen.shared.ai.latinDigits
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.datetime.LocalDate
import kotlinx.datetime.atStartOfDayIn
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import kotlin.random.Random

// Blood tests read from a photo or PDF by the person's own AI (LabResults.swift).

private fun newId() = Random.nextLong().toULong().toString(16) + Random.nextLong().toULong().toString(16)

@Serializable data class LabMarker(val name: String, val value: Double, val unit: String = "", val low: Double? = null, val high: Double? = null, val id: String = newId()) {
    enum class Flag { LOW, NORMAL, HIGH, UNKNOWN }
    val flag get() = when { low != null && value < low -> Flag.LOW; high != null && value > high -> Flag.HIGH; low == null && high == null -> Flag.UNKNOWN; else -> Flag.NORMAL }
    val flagged get() = flag == Flag.LOW || flag == Flag.HIGH
}
@Serializable data class LabReport(val date: Moment, val lab: String = "", val markers: List<LabMarker> = emptyList(), val id: String = newId()) {
    /** Another page of the same report. */
    fun plus(p: LabPage, first: Boolean) = copy(date = if (p.date != null && (first || markers.isEmpty())) p.date else date, lab = lab.ifEmpty { p.lab.orEmpty() }, markers = markers + p.markers.filter { m -> markers.none { it.name == m.name } })
}
class LabPage(val date: Moment?, val lab: String?, val markers: List<LabMarker>)

object Labs {
    val instructions = """
        You read medical lab reports (blood tests). Extract every test result you can see.
        Reply with ONLY JSON, no prose, in this shape:
        {"date":"YYYY-MM-DD or null","lab":"lab name or null","results":[{"name":"Vitamin D (25-OH)","value":23.4,"unit":"ng/mL","low":30,"high":100}]}
        Rules: copy the reference range printed by the lab into low/high (null when missing). Use the test's common English name.
        Numbers use Western digits and a dot for decimals. Skip results without a number. Never invent values or ranges.
    """.trimIndent()

    fun parse(reply: String, cal: Cal): LabPage? {
        val o = jsonIn(latinDigits(reply)) ?: return null
        val rows = o["results"] as? JsonArray ?: return null
        fun text(e: JsonElement?) = (e as? JsonPrimitive)?.takeIf { it.isString }?.content
        fun number(e: JsonElement?) = (e as? JsonPrimitive)?.takeIf { it !is JsonNull && it.booleanOrNull == null }?.content?.trim()?.toDoubleOrNull()?.takeIf { it.isFinite() }
        val markers = rows.mapNotNull { it as? JsonObject }.mapNotNull { r -> LabMarker(text(r["name"]) ?: return@mapNotNull null, number(r["value"]) ?: return@mapNotNull null, text(r["unit"]).orEmpty(), number(r["low"]), number(r["high"])) }
        val date = text(o["date"])?.let { runCatching { LocalDate.parse(it) }.getOrNull() }?.atStartOfDayIn(cal.zone)?.let { Moment(it.epochSeconds.toDouble()) }
        return LabPage(date, text(o["lab"]), markers)
    }
    /** Every value of one marker, oldest first. */
    fun history(reports: List<LabReport>, name: String) = reports.flatMap { r -> r.markers.filter { it.name.equals(name, true) }.map { r.date to it.value } }.sortedBy { it.first }
    /** Each marker's latest, by name. */
    fun latest(reports: List<LabReport>) = reports.sortedByDescending { it.date }.flatMap { it.markers }.distinctBy { it.name.lowercase() }.sortedBy { it.name.lowercase() }
}
