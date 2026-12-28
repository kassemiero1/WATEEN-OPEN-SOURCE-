package com.wateen.app.settings

import android.content.Context
import com.wateen.app.WateenApp
import com.wateen.shared.health.SleepStage
import com.wateen.shared.time.Moment
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** Plain CSV files of your data, the same columns as the iPhone's (TodayLayout.swift). Only on this phone until you share them. */
fun exportFiles(context: Context, app: WateenApp): List<File> {
    val folder = File(context.cacheDir, "shared").apply { mkdirs() }
    fun date(m: Moment, form: String, utc: Boolean) = SimpleDateFormat(form, Locale.ROOT).apply { if (utc) timeZone = TimeZone.getTimeZone("UTC") }.format(Date((m.t * 1000).toLong()))
    fun day(m: Moment) = date(m, "yyyy-MM-dd", false)
    fun iso(m: Moment) = date(m, "yyyy-MM-dd'T'HH:mm:ss'Z'", true)
    fun n(v: Double?, digits: Int = 1) = v?.let { "%.${digits}f".format(Locale.ROOT, it) }.orEmpty()
    fun quoted(s: String) = "\"" + s.replace("\"", "'") + "\""
    fun write(name: String, head: String, rows: List<List<String>>) = File(folder, name).also { f -> f.writeText((listOf(head) + rows.map { it.joinToString(",") }).joinToString("\n", postfix = "\n")) }
    return listOf(
        write("sleep.csv", "date,in_bed,out_of_bed,asleep_min,efficiency,latency_min,deep_min,rem_min,light_min,awake_min,hrv_rmssd_ms,resting_hr,skin_temp_c,source", app.store.nights().map { x ->
            listOf(day(x.outOfBed), iso(x.inBed), iso(x.outOfBed), n(x.asleepMinutes, 0), n(x.efficiency, 3), n(x.latencyMinutes, 0), n(x.minutes[SleepStage.DEEP], 0), n(x.minutes[SleepStage.REM], 0), n(x.minutes[SleepStage.LIGHT], 0),
                n(x.minutes[SleepStage.AWAKE], 0), n(x.rmssd), n(x.restingHR), n(x.skinTemp, 2), x.source ?: "band") }),
        write("days.csv", "date,strain,recovery,steps,kcal,source", app.store.days().map { d -> listOf(day(d.day), n(d.strain), d.recovery?.toString().orEmpty(), d.steps?.toString().orEmpty(), n(d.kcal, 0), d.source ?: "band") }),
        write("activities.csv", "start,type,name,minutes,strain,avg_hr,max_hr,kcal,distance_km", app.activities.manual.all.map { a ->
            listOf(iso(a.start), a.type.orEmpty(), quoted(a.name), n(a.minutes, 0), n(a.strain), n(a.avgHR, 0), n(a.maxHR, 0), n(a.kcal, 0), n(a.distanceKm, 2)) }),
        write("labs.csv", "date,lab,marker,value,unit,low,high", app.labs.all.flatMap { r -> r.markers.map { m -> listOf(day(r.date), quoted(r.lab), quoted(m.name), n(m.value, 3), m.unit, n(m.low, 3), n(m.high, 3)) } }),
    )
}
