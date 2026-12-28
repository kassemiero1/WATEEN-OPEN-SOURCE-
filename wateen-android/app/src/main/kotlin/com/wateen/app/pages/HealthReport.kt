package com.wateen.app.pages

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import androidx.core.content.FileProvider
import com.wateen.app.design.*
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// The one-page PDF of the last 30 days (HealthReport in VitalsView.swift).

private const val WIDE = 595
private const val EDGE = 40f

class ReportNumbers(val vitals: List<Vital>, val sleep: List<Double>, val recovery: List<Double>, val strain: List<Double>, val now: Moment) {
    companion object {
        suspend fun of(t: Today, trends: TrendSource, now: Moment): ReportNumbers {
            suspend fun month(m: TrendMetric) = trends.series(m, 30, now).map { it.value }
            return ReportNumbers(Vital.Kind.entries.map { Vital.of(it, t.nights, now, Cal()) }, month(TrendMetric.SLEEP_HOURS), month(TrendMetric.RECOVERY), month(TrendMetric.STRAIN), now)
        }
    }
}

/** Draws the page; every row starts at the side the language does. */
fun drawReport(c: Canvas, context: Context, w: Words, r: ReportNumbers) {
    val rtl = w.arabic
    fun face(name: String) = if (rtl) Typeface.create("sans-serif", if (name == "Regular") Typeface.NORMAL else Typeface.BOLD) else Typeface.createFromAsset(context.assets, "fonts/Figtree-$name.ttf")
    val plain = face("Regular"); val bold = face("Bold")
    var y = EDGE
    fun text(s: String, size: Float, type: Typeface = plain, from: Float = 0f, width: Float = WIDE - EDGE * 2, gray: Boolean = false, end: Boolean = false): Float {
        val p = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textSize = size; typeface = type; color = if (gray) Color.GRAY else Color.BLACK }
        val l = StaticLayout.Builder.obtain(s, 0, s.length, p, width.toInt()).setAlignment(if (end) Layout.Alignment.ALIGN_OPPOSITE else Layout.Alignment.ALIGN_NORMAL)
            .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR).build()
        c.save(); c.translate(if (rtl) WIDE - EDGE - from - width else EDGE + from, y); l.draw(c); c.restore()
        return l.height.toFloat()
    }
    fun rule() { c.drawLine(EDGE, y, WIDE - EDGE, y, Paint().apply { color = 0xFFD0D0D0.toInt(); strokeWidth = 0.5f }); y += 14 }
    fun row(a: String, b: String, d: String) { val h = maxOf(text(a, 13f, width = 180f), text(b, 13f, from = 188f, width = 110f), text(d, 13f, from = 306f, width = WIDE - EDGE * 2 - 306)); y += h + 14 }
    c.drawColor(Color.WHITE)
    text(dayMonthYear(r.now, rtl), 13f, end = true)
    y += text(w.tr("Wateen health report"), 22f, bold, width = 360f) + 14
    y += text(w.tr("Last 30 days, measured on the wrist with a Whoop 5.0 band and worked out by Wateen's open methods. Not a medical device."), 12f, gray = true) + 14
    rule()
    y += text(w.tr("Night-time vitals"), 17f, bold) + 14
    fun ltr(s: String) = "\u2066$s\u2069"
    for (v in r.vitals) {
        val unit = when (v.kind) { Vital.Kind.HRV -> w.tr("ms"); Vital.Kind.RESTING_HR -> w.tr("bpm"); Vital.Kind.BREATHING -> w.tr("rpm"); Vital.Kind.SKIN_TEMP -> "°C" }
        fun n(x: Double) = ltr(v.kind.number(x))
        fun with(x: Double) = if (v.kind == Vital.Kind.SKIN_TEMP) ltr(v.kind.number(x) + " °C") else n(x) + " " + unit
        val low = v.low; val high = v.high
        row(w.tr(v.kind.metric.title), v.latest?.let(::with) ?: "—", if (low == null || high == null) w.tr("Learning your range") else n(low) + " – " + with(high))
    }
    rule()
    y += text(w.tr("Averages"), 17f, bold) + 14
    fun mean(name: String, v: List<Double>, format: (Double) -> String) = row(w.tr(name), if (v.isEmpty()) "—" else format(v.average()), w.tr("%lld days", v.size))
    mean("Hours asleep", r.sleep) { duration(it * 60, rtl) }
    mean("Recovery", r.recovery) { percent(it) }
    mean("Strain", r.strain) { decimal(it) }
    y = 842 - EDGE - 28
    text(w.tr("Ranges are the middle half of this person's last 30 nights, as Whoop shows them, not clinical reference ranges."), 11f, gray = true)
}

/** Makes the page and opens the phone's share sheet. The file stays in the app until you send it, and the next one replaces it. */
suspend fun shareReport(context: Context, w: Words, t: Today, trends: TrendSource) {
    val r = ReportNumbers.of(t, trends, Moment.now())
    val file = withContext(Dispatchers.IO) {
        val doc = PdfDocument()
        val page = doc.startPage(PdfDocument.PageInfo.Builder(WIDE, 842, 1).create())
        drawReport(page.canvas, context, w, r)
        doc.finishPage(page)
        File(context.cacheDir, "shared").apply { mkdirs() }.let { File(it, "Wateen health report.pdf") }.also { f -> f.outputStream().use(doc::writeTo); doc.close() }
    }
    withContext(Dispatchers.Main) { shareFile(context, file, "application/pdf") }
}

fun shareFiles(context: Context, files: List<File>, type: String) {
    val uris = ArrayList(files.map { FileProvider.getUriForFile(context, "${context.packageName}.files", it) })
    val clip = ClipData.newRawUri(null, uris.first()).also { c -> uris.drop(1).forEach { c.addItem(ClipData.Item(it)) } }
    context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND_MULTIPLE).setType(type).putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris).apply { clipData = clip }.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null))
}

fun shareFile(context: Context, file: File, type: String) {
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
    context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, uri).apply { clipData = ClipData.newRawUri(null, uri) }.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null))
}
