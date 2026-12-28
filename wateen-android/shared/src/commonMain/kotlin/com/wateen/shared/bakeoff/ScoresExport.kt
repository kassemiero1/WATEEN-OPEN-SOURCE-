package com.wateen.shared.bakeoff

import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow
import kotlinx.datetime.TimeZone
import kotlinx.datetime.TimeZoneContext
import kotlinx.datetime.format.DateTimeComponents
import kotlinx.datetime.format
import kotlinx.datetime.offsetIn

/** Like %.[digits]f. */
fun fixed(x: Double, digits: Int): String {
    val whole = (abs(x) * 10.0.pow(digits)).rounded().toLong().toString().padStart(digits + 1, '0')
    val sign = if (x < 0 && whole.any { it != '0' }) "-" else ""
    return sign + if (digits == 0) whole else whole.dropLast(digits) + "." + whole.takeLast(digits)
}

/** Like %.[digits]g: that many digits, no zeros at the end. */
fun significant(x: Double, digits: Int): String {
    if (x == 0.0) return "0"
    var power = floor(log10(abs(x))).toInt()
    if ((abs(x) / 10.0.pow(power - digits + 1)).rounded() >= 10.0.pow(digits)) power++
    fun trimmed(s: String) = if ('.' in s) s.trimEnd('0').trimEnd('.') else s
    if (power < -4 || power >= digits) return trimmed(fixed(x / 10.0.pow(power), digits - 1)) + "e" + (if (power < 0) "-" else "+") + abs(power).toString().padStart(2, '0')
    return trimmed(fixed(x, digits - 1 - power))
}

fun iso(m: Moment, zone: TimeZone = TimeZoneContext.System.currentTimeZone()): String {
    val at = Moment(floor(m.t)).instant
    return at.format(DateTimeComponents.Formats.ISO_DATE_TIME_OFFSET, at.offsetIn(zone))
}

/** One field, quoted when it has to be. */
private fun field(s: String) = if (s.any { it == ',' || it == '"' || it == '\n' }) "\"" + s.replace("\"", "\"\"") + "\"" else s

/** Port of ScoresExport.swift: everything on the scoreboard. No serials, tokens or raw beats. */
object ScoresExport {
    fun csv(boards: List<MetricBoard>, inUse: Map<BakeoffMetric, String>, zone: TimeZone = TimeZoneContext.System.currentTimeZone()): String {
        fun num(d: Double?) = d?.let { significant(it, 4) }.orEmpty()
        val out = StringBuilder("kind,metric,day,label,held_out,version_id,version_name,value,whoop,train_miss,train_se,bias,test_miss,train_nights,test_nights,complexity,in_use,calibration\n")
        fun line(vararg s: String) { out.append(s.joinToString(",")).append('\n') }
        for (b in boards) {
            for (v in b.ranked) line("version", b.metric.name, "", "", "", field(v.info.id), field(v.info.name), "", "", num(v.miss), num(v.missSE), num(v.bias), num(v.testMiss),
                "${v.pairs}", "${v.testPairs}", "${v.complexity}", if (inUse[b.metric] == v.info.id) "1" else "0", b.calibration[v.info.id].orEmpty().joinToString(" ", transform = ::num))
            val test = Holdout.testDays(b.nights)
            for (n in b.nights.sortedBy { it.day.t }) {
                fun night(held: Boolean, id: String, x: Double?) = line("night", b.metric.name, iso(n.day, zone), field(n.label.orEmpty()), if (held) "1" else "0", field(id), "", num(x), num(n.reference), "", "", "", "", "", "", "", "", "")
                for ((id, x) in n.values.entries.sortedBy { it.key }) night(n.day in test, id, x)
                if (n.values.isEmpty() && n.reference != null) night(false, "", null)
            }
        }
        return out.toString()
    }
}
