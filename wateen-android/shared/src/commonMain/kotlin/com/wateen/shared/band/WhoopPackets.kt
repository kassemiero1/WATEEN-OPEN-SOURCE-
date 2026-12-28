package com.wateen.shared.band

import com.wateen.shared.time.Moment
import kotlin.math.abs

// Receiving side, ported from WateenCore/Band/WhoopPackets.swift (NOOP docs,
// whoop-rs, OpenStrap; firmware 50.42.1.0). Little-endian, offsets from the
// start of the reassembled frame. "verify" = not confirmed on a real band.

class WhoopPacket(val raw: ByteArray) {
    val type: Int get() = raw.u8(8)
    /** Sequence, or the record layout version for history records. */
    val seq: Int get() = raw.u8(9)
    val byte10: Int get() = raw.u8(10)
    val kind: Kind? get() = Kind.entries.firstOrNull { it.code == type }

    enum class Kind(val code: Int) {
        COMMAND(35), COMMAND_RESPONSE(36), REALTIME_HR(40), REALTIME_RAW(43),
        HISTORY(47), EVENT(48), METADATA(49), CONSOLE(50)
    }
}

/** Feeds BLE notification chunks, returns complete frames with both CRCs valid. */
class FrameAssembler {
    private var buffer = ByteArray(0)
    var droppedBytes = 0; private set
    var badFrames = 0; private set

    fun feed(bytes: ByteArray): List<WhoopPacket> {
        buffer += bytes
        val out = mutableListOf<WhoopPacket>()
        while (true) {
            val start = buffer.indexOfFirst { it == 0xAA.toByte() }
            if (start < 0) { droppedBytes += buffer.size; buffer = ByteArray(0); break }
            if (start > 0) { droppedBytes += start; buffer = buffer.copyOfRange(start, buffer.size) }
            if (buffer.size < 8) break
            if (buffer.u8(1) != 0x01 || WhoopFrame.crc16Modbus(buffer.copyOfRange(0, 6)) != buffer.u16(6)) {
                buffer = buffer.copyOfRange(1, buffer.size); droppedBytes += 1; continue
            }
            val total = buffer.u16(2) + 8
            if (total < 16 || total > MAX_FRAME) { buffer = buffer.copyOfRange(1, buffer.size); badFrames += 1; continue }
            if (buffer.size < total) break
            val frame = buffer.copyOfRange(0, total)
            buffer = buffer.copyOfRange(total, buffer.size)
            if (WhoopFrame.crc32(frame.copyOfRange(8, total - 4)) == frame.u32(total - 4)) out += WhoopPacket(frame) else badFrames += 1
        }
        return out
    }

    companion object { const val MAX_FRAME = 4096 }
}

/** Command responses (type 36). */
class CommandResponse private constructor(val command: Int, val originSeq: Int, val result: Int, val body: ByteArray) {
    val success: Boolean get() = result == 1

    companion object {
        fun from(p: WhoopPacket): CommandResponse? {
            if (p.kind != WhoopPacket.Kind.COMMAND_RESPONSE || p.raw.size < 17) return null
            return CommandResponse(p.raw.u8(10), p.raw.u8(11), p.raw.u8(12), p.raw.copyOfRange(13, p.raw.size - 4))
        }
    }
}

/**
 * GET_HELLO final body: revision at 0, battery tenths at 1, unix at 6,
 * optical id u32 at 87 (tells MG from 5.0), firmware at 91. The serial at 14
 * and the session token are never read out here.
 */
class HelloInfo(b: ByteArray) {
    val revision: Int? = if (b.isNotEmpty()) b.u8(0) else null
    val batteryPercent: Double? = if (b.size > 2) b.u16(1) / 10.0 else null
    val bandTimeUnix: Long? = b.u32(6).takeIf { it > 1_500_000_000L }
    /** OpenStrap's "optical discriminator": 0..37 MG, 48..85 5.0. Revision 1 only. */
    val opticalDiscriminator: Long? = if (b.size > 90) b.u32(87) else null
    val firmware: String? = if (b.size > 94) "${b.u8(91)}.${b.u8(92)}.${b.u8(93)}.${b.u8(94)}" else null
}

data class HeartBeat(val timeUnix: Long, val bpm: Int, val rrMs: List<Double>)

object HeartRateDecoder {
    fun rrMs(ticks: Int): Double = ((ticks * 1000 + 512) / 1024).toDouble()

    /** Type 40: unix u32 at 10, HR u8 at 16, R-R count at 17, u16 R-R at 18+2i (1/1024 s). */
    fun realtime(p: WhoopPacket): HeartBeat? {
        if (p.kind != WhoopPacket.Kind.REALTIME_HR || p.raw.size < 22) return null
        val r = p.raw
        val rr = (0 until r.u8(17)).mapNotNull { i -> r.u16(18 + 2 * i).takeIf { it != 0 }?.let(::rrMs) }
        return HeartBeat(r.u32(10), r.u8(16), rr)
    }

    /** Bluetooth SIG Heart Rate Measurement (0x2A37): flags, HR u8/u16, optional energy, R-R in 1/1024 s. */
    fun standard(d: ByteArray, nowUnix: Long): HeartBeat? {
        if (d.size < 2) return null
        val flags = d.u8(0)
        var i: Int
        val bpm: Int
        if (flags and 0x01 != 0) { if (d.size < 3) return null; bpm = d.u16(1); i = 3 } else { bpm = d.u8(1); i = 2 }
        if (flags and 0x08 != 0) i += 2
        val rr = mutableListOf<Double>()
        if (flags and 0x10 != 0) {
            while (i + 1 < d.size) { val v = d.u16(i); if (v > 0) rr += rrMs(v); i += 2 }
        }
        return HeartBeat(nowUnix, bpm, rr)
    }
}

object HistoryDecoder {
    val known = setOf(18)

    fun record(p: WhoopPacket): BandRecord? {
        if (p.kind != WhoopPacket.Kind.HISTORY || p.seq != 18 || p.raw.size < 124) return null
        val r = p.raw
        val unix = r.u32(15)
        if (unix <= 1_500_000_000L) return null
        val n = minOf(r.u8(23), 4)
        val rr = (0 until n).mapNotNull { i -> r.u16(24 + 2 * i).takeIf { it != 0 }?.let(HeartRateDecoder::rrMs) }
        val hr = r.u8(22)
        val temp = r.u16(73) / 100.0
        val accel = Float.fromBits(r.u32(41).toInt()).toDouble()
        return BandRecord(
            time = Moment(unix.toDouble()),
            bpm = if (hr in 25..230) hr else null, rr = rr,
            steps = r.u16(57), activity = r.u8(63),
            skinTemp = if (temp in 5.0..45.0) temp else null,
            motion = MotionState.of((r.u8(81) shr 4) and 0x03),
            accel = if (accel.isFinite() && abs(accel) < 16) abs(accel) else null,
            oxygen = r.u8(82).takeIf { it != 0 },
        )
    }
}

/** History metadata (type 49): START, END with the 8-byte ack token, COMPLETE. verify. */
sealed class HistoryMeta {
    object Start : HistoryMeta()
    class End(val token: ByteArray) : HistoryMeta()
    object Complete : HistoryMeta()
    class Other(val code: Int) : HistoryMeta()

    companion object {
        fun from(p: WhoopPacket): HistoryMeta? {
            if (p.kind != WhoopPacket.Kind.METADATA && p.type != 56) return null
            return when (p.byte10) {
                1 -> Start
                2 -> if (p.raw.size >= 33) End(p.raw.copyOfRange(21, 29)) else Other(2)
                3 -> Complete
                else -> Other(p.byte10)
            }
        }
    }
}

/** Event 3: SoC tenths at 21, mV at 25, charging bit at 30. */
class BatteryEvent private constructor(val percent: Double, val millivolts: Int, val charging: Boolean) {
    companion object {
        fun from(p: WhoopPacket): BatteryEvent? {
            if (p.kind != WhoopPacket.Kind.EVENT || p.byte10 != 3 || p.raw.size <= 34) return null
            return BatteryEvent(p.raw.u16(21) / 10.0, p.raw.u16(25), p.raw.u8(30) and 1 != 0)
        }
    }
}

object ConsoleDecoder {
    private val longRun = Regex("[A-Za-z0-9+/=_-]{16,}")

    /** Printable text with long hex/base64 runs (serials, tokens) redacted. */
    fun text(p: WhoopPacket): String? {
        if (p.kind != WhoopPacket.Kind.CONSOLE) return null
        val from = minOf(10, p.raw.size)
        val bytes = p.raw.copyOfRange(from, maxOf(from, p.raw.size - 4)).filter { (it in 0x20..0x7E) || it == 0x0A.toByte() }
        return redact(bytes.toByteArray().decodeToString())
    }

    fun redact(s: String): String = s.replace(longRun, "[redacted]")
}

class FirmwareVersion private constructor(val parts: List<Int>) : Comparable<FirmwareVersion> {
    override fun compareTo(other: FirmwareVersion): Int {
        for (i in 0 until maxOf(parts.size, other.parts.size)) {
            val x = parts.getOrElse(i) { 0 }; val y = other.parts.getOrElse(i) { 0 }
            if (x != y) return x.compareTo(y)
        }
        return 0
    }

    override fun toString() = parts.joinToString(".")

    /** 50.43 and later need a WHOOP-signed token for history and type-40 HR. */
    val mayNeedToken: Boolean get() = this >= parse("50.43")!!

    companion object {
        fun parse(s: String?): FirmwareVersion? {
            val p = s?.split(Regex("[^0-9]+"))?.filter { it.isNotEmpty() }?.mapNotNull { it.toIntOrNull() } ?: return null
            return if (p.size >= 2) FirmwareVersion(p) else null
        }
    }
}

/** Decides whether the band is withholding data. Wateen never forges or replays the token. */
class LockDetector {
    sealed class State { object Unknown : State(); object Unlocked : State(); data class Locked(val reason: String) : State() }
    var state: State = State.Unknown; private set
    private var historyRequestedAt: Moment? = null
    private var gotHistory = false
    private var consoleSaysLocked = false

    fun historyRequested(at: Moment) { historyRequestedAt = at; gotHistory = false }
    fun sawHistoryData() { gotHistory = true; state = State.Unlocked }

    fun console(text: String) {
        val t = text.lowercase()
        if ("unlocked" in t) consoleSaysLocked = false
        else if ("lock" in t && ("locked" in t || "status" in t)) consoleSaysLocked = true
    }

    fun evaluate(now: Moment, firmware: FirmwareVersion?, timeout: Double = 45.0): State {
        if (gotHistory) { state = State.Unlocked; return state }
        val asked = historyRequestedAt ?: return state
        if (now.since(asked) < timeout) return state
        state = when {
            consoleSaysLocked -> State.Locked("The band reports it is locked.")
            firmware?.mayNeedToken == true -> State.Locked("Firmware $firmware holds back history without the official app's token.")
            else -> State.Locked("The band answered but sent no history.")
        }
        return state
    }
}
