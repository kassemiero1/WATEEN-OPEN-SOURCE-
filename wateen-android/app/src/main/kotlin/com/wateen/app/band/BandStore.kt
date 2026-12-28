package com.wateen.app.band

import com.wateen.shared.age.ZoneSpan
import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.BandVault
import com.wateen.shared.band.Channel
import com.wateen.shared.band.RecordCodec
import com.wateen.shared.health.DayStore
import com.wateen.shared.health.DaySummary
import com.wateen.shared.health.Epoch
import com.wateen.shared.health.InsightMemory
import com.wateen.shared.health.SleepAnalyzer
import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.TrendPoint
import com.wateen.shared.health.Tuned
import com.wateen.shared.health.Upsert
import com.wateen.app.lab.LabPicks
import com.wateen.shared.bakeoff.ReferenceStages
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.health.ZoneDay
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import javax.crypto.SecretKey
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.serializer

/**
 * The band's data, as on the iPhone (BandStore.swift) but sealed:
 *   records-YYYYMMDD.sealed  decoded seconds (RecordCodec), one block per save
 *   raw-YYYYMMDD.sealed      every received frame: u64 ms, u8 channel, u16 length, bytes
 *   nights / days / zones / highest.sealed   what was worked out from them, for baselines
 *   (the newest 200 nights and 400 days; older ones move to nights-archive and days-archive)
 */
class BandStore(private val folder: File, private val log: (String) -> Unit = {}, private val version: String = "", private val master: () -> SecretKey = ::keystoreKey) : BandVault, DayStore {
    /** Told after records are saved. */
    @Volatile var onSaved: () -> Unit = {}
    private var key: SecretKey? = null
    private var raw = java.io.ByteArrayOutputStream()

    private fun key(): SecretKey = key ?: run { folder.mkdirs(); dataKey(folder, master).also { key = it } }
    private fun name(prefix: String, day: Moment) =
        prefix + "-" + DateTimeFormatter.ofPattern("yyyyMMdd", Locale.ROOT).withZone(ZoneId.systemDefault()).format(Instant.ofEpochSecond(day.t.toLong())) + ".sealed"
    private fun file(prefix: String, day: Moment) = SealedFile(File(folder, name(prefix, day)), key())

    private fun attempt(what: String, body: () -> Unit): Boolean = try { body(); true } catch (e: Exception) { log("$what couldn't be saved: ${e.javaClass.simpleName}"); false }

    @Synchronized override fun save(records: List<BandRecord>): Boolean = attempt("records") {
        val cal = Cal()
        for ((day, list) in records.groupBy { cal.startOfDay(it.time) }) file("records", day).append(RecordCodec.encode(list))
        onSaved()
    }

    override fun records(from: Moment, to: Moment): List<BandRecord> {
        val cal = Cal()
        val files = synchronized(this) {
            if (!File(folder, "key.bin").exists()) return emptyList()
            try { key() } catch (e: Exception) { log("the key couldn't be opened: ${e.javaClass.simpleName}"); return emptyList() }
            generateSequence(cal.startOfDay(from)) { cal.startOfDay(it, 1) }.takeWhile { it <= to }.map { file("records", it) }.toList()
        }
        return RecordCodec.merge(files.flatMap { it.blocks() }.flatMap { RecordCodec.decode(it, from.t, to.t) })
    }

    override fun stamp(from: Moment, to: Moment): String {
        val cal = Cal()
        return generateSequence(cal.startOfDay(from)) { cal.startOfDay(it, 1) }.takeWhile { it <= to }.joinToString(",") { File(folder, name("records", it)).length().toString() }
    }

    private fun <T> list(name: String, type: KSerializer<T>) = SealedList(File(folder, "$name.sealed"), type, { synchronized(this) { key() } }, log)
    private val nights = list("nights", SleepNight.serializer())
    private val oldNights = list("nights-archive", SleepNight.serializer())
    private val days = list("days", DaySummary.serializer())
    private val oldDays = list("days-archive", DaySummary.serializer())
    private val zones = list("zones", ZoneDay.serializer())
    private val highest = list("highest", Double.serializer())

    override fun nights() = nights.read()
    override fun days() = days.read()
    override fun zones() = zones.read()
    override fun save(night: SleepNight, cal: Cal) = nights.change { all -> Upsert.night(all, night, cal)?.let { archive(it, 200, oldNights) { a, b -> a.inBed < b.outOfBed && b.inBed < a.outOfBed } } }
    override fun save(day: DaySummary, cal: Cal) = days.change { all -> archive(Upsert.day(all, day, cal), 400, oldDays) { a, b -> cal.sameDay(a.day, b.day) } }
    override fun save(zones: ZoneDay, cal: Cal) = this.zones.change { Upsert.zones(it, zones, cal) }
    /** Nights whose skin temperature couldn't be worked out again since the app opened. */
    private val skinTempTried = mutableSetOf<Moment>()
    /** Band nights saved with the average skin temperature (a restored older backup too) get the middle one, the old one kept. */
    fun updateSkinTemps() {
        val found = nights().filter { !it.isImported && it.skinTemp != null && it.skinTempMean == null && skinTempTried.add(it.inBed) }
            .mapNotNull { n -> SleepAnalyzer.middleSkinTemp(n, Epoch.build(records(n.inBed, n.outOfBed))) }.associateBy { it.inBed }
        if (found.isEmpty()) return
        nights.change { all -> all.map { n -> found[n.inBed]?.takeIf { n.skinTempMean == null && n.skinTemp == it.skinTempMean }?.let { n.copy(skinTemp = it.skinTemp, skinTempMean = it.skinTempMean) } ?: n } }
    }
    private val zoneSpans = list("zone-spans", ZoneSpan.serializer())
    private val vo2 = list("vo2", TrendPoint.serializer())
    /** Each finished day's zone minutes for Wateen Age; working them out again takes long. */
    fun spans() = zoneSpans.read()
    fun keepSpans(new: List<ZoneSpan>, from: Moment) { zoneSpans.change { all -> (all.filter { a -> a.day >= from && new.none { it.day == a.day } } + new).sortedBy { it.day.t } } }
    /** One VO2 max estimate a day, for its trend. */
    fun vo2Days() = vo2.read()
    fun keepVo2(p: TrendPoint) { vo2.change { all -> (all.filter { it.day != p.day } + p).sortedBy { it.day.t }.takeLast(400) } }
    private val insights = list("insights", InsightMemory.serializer())
    /** Which insight cards were shown and removed. Sealed too: a card's name says something about a day. */
    var insightMemory: InsightMemory
        get() = insights.read().lastOrNull() ?: InsightMemory()
        set(v) { insights.change { listOf(v) } }

    // MARK: What came from WHOOP

    @kotlinx.serialization.Serializable
    private data class Import(val at: Double, val data: WhoopImport)
    private val imported = list("whoop-import", Import.serializer())
    override fun whoop() = imported.read().lastOrNull()?.data
    /** When it was imported. */
    val whoopAt get() = imported.read().lastOrNull()?.at
    /** The band's own nights win over WHOOP's. False: nothing was saved. */
    fun saveImport(data: WhoopImport, now: Moment, cal: Cal): Boolean = imported.change { listOf(Import(now.t, data)) } && nights.change { all ->
        val own = all.filter { it.source != "whoop" }; val days = own.filter { !it.isImported }.map { cal.startOfDay(it.outOfBed) }.toSet()
        val theirs = data.nights.filter { cal.startOfDay(it.outOfBed) !in days }; val filled = theirs.map { cal.startOfDay(it.outOfBed) }.toSet()
        archive((own.filter { !it.isImported || cal.startOfDay(it.outOfBed) !in filled } + theirs).sortedBy { it.outOfBed.t }, 200, oldNights) { a, b -> a.inBed < b.outOfBed && b.inBed < a.outOfBed }
    }
    fun removeImport(): Boolean = imported.change { emptyList() } && listOf(nights, oldNights).all { list -> list.change { all -> all.filter { it.source != "whoop" } } }

    private val appleImport = list("apple-health-import", com.wateen.shared.imports.HealthExport.serializer())
    /** What came from the iPhone Health app's own export. */
    fun apple() = appleImport.read().lastOrNull()
    /** Its nights only fill mornings nothing else has, archived ones too. */
    fun saveApple(data: com.wateen.shared.imports.HealthExport, cal: Cal): Boolean = removeApple() && appleImport.change { listOf(data) } && nights.change { all ->
        val had = (all + oldNights.read()).map { cal.startOfDay(it.outOfBed) }.toSet()
        archive((all + data.nights.filter { cal.startOfDay(it.outOfBed) !in had }).sortedBy { it.outOfBed.t }, 200, oldNights) { a, b -> a.inBed < b.outOfBed && b.inBed < a.outOfBed }
    }
    fun removeApple(): Boolean = appleImport.change { emptyList() } && listOf(nights, oldNights).all { list -> list.change { all -> all.filter { it.source != "apple" } } }

    private val tuning = list("whoop-tuning", Tuned.serializer())
    var tuned: Tuned
        get() = tuning.read().lastOrNull() ?: Tuned()
        set(v) { tuning.change { listOf(v) } }

    private val labPicks = list("lab-picks", LabPicks.serializer())
    var picks: LabPicks
        get() = labPicks.read().lastOrNull() ?: LabPicks()
        set(v) { labPicks.change { listOf(v) } }
    override val choice get() = picks.inUse

    private val shots = list("reference-stages", ReferenceStages.serializer())
    /** WHOOP's sleep stages read from screenshots, one for each wake-up day. */
    fun screenshots() = shots.read()
    fun save(s: ReferenceStages, cal: Cal) = shots.change { all -> (all.filter { !cal.sameDay(it.wakeDay, s.wakeDay) } + s).sortedBy { it.wakeDay.t } }
    fun removeScreenshot(day: Moment, cal: Cal) = shots.change { all -> all.filter { !cal.sameDay(it.wakeDay, day) } }

    private val breaths = list("breathing", TrendPoint.serializer())
    override fun breathing() = breaths.read()
    override fun keepBreathing(day: Moment, value: Double) { breaths.change { all -> (all.filter { it.day != day } + TrendPoint(day, value)).sortedBy { it.day.t }.takeLast(200) } }

    /**
     * The last numbers Home showed and the naps already found, so the app opens on them while today is worked out again
     * (LastInsights.swift). Only copies: a file that can't be read, or from another version of the app, is ignored.
     */
    private fun <T> copy(name: String, type: KSerializer<T>): T? = synchronized(this) {
        val f = File(folder, "$name.sealed"); if (!f.exists()) return null
        runCatching { SealedFile(f, key()).blocks().single().decodeToString().split('\n', limit = 2).let { (v, text) -> if (v == version) kotlinx.serialization.json.Json.decodeFromString(type, text) else null } }.getOrNull()
    }
    private fun <T> keep(name: String, type: KSerializer<T>, value: T) = synchronized(this) {
        val temp = File(folder, "$name.sealed.tmp"); temp.delete()
        runCatching { SealedFile(temp, key(), "$name.sealed").append((version + "\n" + kotlinx.serialization.json.Json.encodeToString(type, value)).encodeToByteArray()); temp.renameTo(File(folder, "$name.sealed")) }
        Unit
    }
    private val napType = kotlinx.serialization.builtins.MapSerializer(String.serializer(), kotlinx.serialization.builtins.ListSerializer(com.wateen.shared.health.Nap.serializer()))
    var lastToday: com.wateen.shared.health.Today?
        get() = copy("last-today", com.wateen.shared.health.Today.serializer())?.filled(this, Cal())
        set(t) { if (t != null) keep("last-today", com.wateen.shared.health.Today.serializer(), t.light()) }
    var naps: Map<String, List<com.wateen.shared.health.Nap>>
        get() = copy("last-naps", napType).orEmpty()
        set(v) = keep("last-naps", napType, v)

    /** The first day with anything saved. */
    fun firstDay(cal: Cal): Moment? {
        val record = folder.list().orEmpty().filter { it.startsWith("records-") }.minOrNull()?.substring(8, 16)?.let {
            Moment(java.time.LocalDate.parse(it, DateTimeFormatter.BASIC_ISO_DATE).atStartOfDay(ZoneId.systemDefault()).toEpochSecond().toDouble())
        }
        return (listOfNotNull(record) + nights().map { it.outOfBed } + days().map { it.day } + whoop()?.days.orEmpty().map { it.morning(cal) }).minOrNull()?.let(cal::startOfDay)
    }

    /** The highest heart rate seen, held for 2 minutes. */
    var highestSeen: Double?
        get() = highest.read().lastOrNull()
        set(v) { highest.change { listOfNotNull(v) } }

    /** Moves what's past the newest [keep] to the archive; if that can't be saved now, everything stays. */
    private fun <T> archive(all: List<T>, keep: Int, to: SealedList<T>, same: (T, T) -> Boolean): List<T> {
        if (all.size <= keep) return all
        val old = all.dropLast(keep)
        return if (to.change { kept -> kept.filter { k -> old.none { same(k, it) } } + old }) all.takeLast(keep) else all
    }

    @Synchronized override fun logRaw(bytes: ByteArray, channel: Channel, at: Moment) {
        raw.write(ByteBuffer.allocate(11).order(ByteOrder.LITTLE_ENDIAN).putLong((at.t * 1000).toLong()).put(channel.code.toByte()).putShort(bytes.size.toShort()).array())
        raw.write(bytes)
        if (raw.size() > 64_000) flushRaw()
    }

    @Synchronized override fun flushRaw(): Boolean {
        if (raw.size() == 0) return true
        val saved = attempt("raw") { file("raw", Moment.now()).append(raw.toByteArray()) }
        // Kept for the next try, up to 4 MB: a full phone must not also fill the memory.
        if (saved || raw.size() > 4_000_000) raw = java.io.ByteArrayOutputStream()
        return saved
    }

    @get:Synchronized val bytes: Long get() = folder.listFiles().orEmpty().sumOf { it.length() }

    /** Only when asked. The key stays. */
    fun eraseAll() {
        synchronized(this) {
            raw = java.io.ByteArrayOutputStream()
            folder.listFiles().orEmpty().filter { it.name.endsWith(".sealed") || it.name.endsWith(".tmp") }.forEach { it.delete() }
        }
        listOf(nights, oldNights, days, oldDays, zones, highest, insights, zoneSpans, vo2, imported, appleImport, tuning, labPicks, shots, breaths).forEach { it.forget() }
    }
}
