package com.wateen.shared.band

import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt

// RecordCodec.swift and HistoryOffload.swift.

private class ByteSink {
    private var bytes = ByteArray(256)
    var size = 0; private set
    fun write(b: Int) { if (size == bytes.size) bytes = bytes.copyOf(size * 2); bytes[size++] = b.toByte() }
    fun write(b: ByteArray) = b.forEach { write(it.toInt()) }
    fun toByteArray(): ByteArray = bytes.copyOf(size)
}

/** About 20 bytes per second of data, append-only. Same layout as the iPhone's records.bin. */
object RecordCodec {
    fun encode(records: List<BandRecord>): ByteArray {
        val out = ByteSink()
        for (r in records) {
            val b = ByteSink()
            b.write(maxOf(0.0, r.time.t).toLong().coerceAtMost(0xFFFFFFFFL).le32())
            b.write((r.bpm ?: 0).coerceIn(0, 255))
            val rr = r.rr.take(8)
            b.write(rr.size)
            for (v in rr) b.write(v.roundedInt().coerceIn(0, 0xFFFF).le16())
            b.write((r.steps ?: 0xFFFF).coerceIn(0, 0xFFFF).le16())
            b.write(r.activity?.coerceIn(0, 255) ?: 0xFF)
            val t = r.skinTemp?.let { (it * 100).roundedInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()) } ?: Short.MIN_VALUE.toInt()
            b.write((t and 0xFFFF).le16())
            b.write(r.motion?.raw ?: 0xFF)
            b.write((r.accel?.toFloat() ?: Float.NaN).toRawBits().toLong().and(0xFFFFFFFFL).le32())
            // Only when there is one: older files and most seconds end before it.
            r.oxygen?.let { b.write(it.coerceIn(0, 255)) }
            val bytes = b.toByteArray()
            out.write(bytes.size)
            out.write(bytes)
        }
        return out.toByteArray()
    }

    /** The records from [from] to [to] (unix time); a day holds up to 86,400 and many days are read when the app opens, so the others are skipped first. */
    fun decode(d: ByteArray, from: Double = Double.NEGATIVE_INFINITY, to: Double = Double.POSITIVE_INFINITY): List<BandRecord> {
        val out = ArrayList<BandRecord>(d.size / 20)
        var i = 0
        while (i < d.size) {
            val n = d.u8(i); i += 1
            if (n < 16 || i + n > d.size) break
            val r = i; i += n
            val rrCount = d.u8(r + 5)
            if (6 + rrCount * 2 + 10 > n) continue
            val time = d.u32(r).toDouble()
            if (time < from || time > to) continue
            var o = r + 6 + rrCount * 2
            val steps = d.u16(o); o += 2
            val activity = d.u8(o); o += 1
            val temp = d.u16(o).toShort().toInt(); o += 2
            val motion = d.u8(o); o += 1
            val accel = Float.fromBits(d.u32(o).toInt()); o += 4
            val oxygen = if (o < r + n) d.u8(o) else 0
            val bpm = d.u8(r + 4)
            out += BandRecord(
                time = Moment(time), bpm = if (bpm == 0) null else bpm,
                rr = if (rrCount == 0) emptyList() else List(rrCount) { d.u16(r + 6 + 2 * it).toDouble() },
                steps = if (steps == 0xFFFF) null else steps,
                activity = if (activity == 0xFF) null else activity,
                skinTemp = if (temp == Short.MIN_VALUE.toInt()) null else temp / 100.0,
                motion = if (motion == 0xFF) null else MotionState.of(motion),
                accel = if (accel.isNaN()) null else accel.toDouble(),
                oxygen = if (oxygen == 0) null else oxygen,
            )
        }
        return out
    }

    /** One record per second; a history record (has motion) beats a live one, else the last one wins. */
    fun merge(records: List<BandRecord>): List<BandRecord> {
        fun second(r: BandRecord) = maxOf(0.0, r.time.t).toLong()
        // Usually already in order, one a second.
        var ordered = true
        for (i in 1 until records.size) if (second(records[i - 1]) >= second(records[i])) { ordered = false; break }
        if (ordered) return records
        val out = ArrayList<BandRecord>(records.size)
        for (r in records.sortedBy(::second)) {
            val last = out.lastOrNull()
            if (last == null || second(last) != second(r)) out += r
            else if (last.motion == null || r.motion != null) out[out.size - 1] = r
        }
        return out
    }
}

class HistoryChunk(val records: List<BandRecord>, val rawFrames: List<ByteArray>, val token: ByteArray)

/** Save-then-ack history offload. The ack is only released after the chunk is saved. */
class HistoryOffload {
    sealed class Event {
        class Persist(val chunk: HistoryChunk) : Event()
        class Finished(val totalRecords: Int) : Event()
    }

    private var records = mutableListOf<BandRecord>()
    private var raw = mutableListOf<ByteArray>()
    private val seen = HashSet<Double>()
    private var awaitingSave: ByteArray? = null
    var totalRecords = 0; private set
    var unknownLayouts = 0; private set
    var lastFrameAt: Moment? = null; private set

    fun handle(p: WhoopPacket, now: Moment = Moment.now()): Event? {
        lastFrameAt = now
        if (p.kind == WhoopPacket.Kind.HISTORY) {
            raw += p.raw
            val r = HistoryDecoder.record(p)
            if (r != null) { if (seen.add(r.time.t)) records += r } else unknownLayouts += 1
            return null
        }
        val meta = HistoryMeta.from(p) ?: return null
        raw += p.raw
        return when (meta) {
            is HistoryMeta.End -> {
                val chunk = HistoryChunk(records, raw, meta.token)
                totalRecords += records.size
                records = mutableListOf(); raw = mutableListOf()
                awaitingSave = meta.token
                Event.Persist(chunk)
            }
            HistoryMeta.Complete -> Event.Finished(totalRecords)
            else -> null
        }
    }

    fun saved(token: ByteArray): BandCommand? {
        val a = awaitingSave ?: return null
        if (!a.contentEquals(token)) return null
        awaitingSave = null
        return BandCommand.HistoryAck(token)
    }

    fun isIdle(now: Moment, limit: Double = 60.0): Boolean {
        val last = lastFrameAt ?: return false
        return now.since(last) > limit
    }
}

