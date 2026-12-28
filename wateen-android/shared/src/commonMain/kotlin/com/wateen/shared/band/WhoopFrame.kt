package com.wateen.shared.band

import com.wateen.shared.time.Moment
import com.wateen.shared.time.Cal
import kotlin.math.floor

// Whoop 5.0 / MG command framing ("Format 1"), ported from
// WateenCore/Band/WhoopFrame.swift. Protocol facts from the public NOOP /
// whoop-rs research (firmware 50.42.1.0), see research/whoop5-ble-protocol.md.
//
//   0     AA            start byte
//   1     01            format
//   2..3  u16           declared length = total length - 8
//   4..5  00 01         header (requests)
//   6..7  u16           CRC16-Modbus over bytes 0...5
//   8     23            packet type 35 = command
//   9     seq
//   10    command number
//   11... body, zero-padded so that (type..body) is a multiple of 4
//   end-4 u32           CRC32 (zlib) over byte 8 up to the CRC

object WhoopFrame {
    const val COMMAND_PACKET_TYPE = 35

    fun command(number: Int, sequence: Int, body: ByteArray): ByteArray {
        var inner = bytesOf(COMMAND_PACKET_TYPE, sequence and 0xFF, number and 0xFF) + body
        while (inner.size % 4 != 0) inner += 0.toByte()
        val declared = inner.size + 4
        var frame = bytesOf(0xAA, 0x01) + declared.le16() + bytesOf(0x00, 0x01)
        frame += crc16Modbus(frame).le16()
        frame += inner
        frame += crc32(inner).le32()
        return frame
    }

    /** CRC16-Modbus: reflected, poly 0xA001, init 0xFFFF. */
    fun crc16Modbus(bytes: ByteArray): Int {
        var crc = 0xFFFF
        for (b in bytes) {
            crc = crc xor (b.toInt() and 0xFF)
            repeat(8) { crc = if (crc and 1 != 0) (crc ushr 1) xor 0xA001 else crc ushr 1 }
        }
        return crc and 0xFFFF
    }

    /** Standard zlib CRC32 (poly 0xEDB88320). */
    fun crc32(bytes: ByteArray): Long {
        var crc = 0xFFFFFFFFL
        for (b in bytes) {
            crc = crc xor (b.toLong() and 0xFF)
            repeat(8) { crc = if (crc and 1L != 0L) (crc ushr 1) xor 0xEDB88320L else crc ushr 1 }
        }
        return crc.inv() and 0xFFFFFFFFL
    }
}

/** Vibration shape (BandAlarm.swift). [47, 152] is the observed single buzz. */
data class HapticPattern(val effects: List<Int>, val loopControl: Int = 0, val repeats: Int) {
    val isValid: Boolean get() = effects.size <= 8 && effects.all { it in 0..251 } && repeats in 0..7
    internal val effectBytes: ByteArray get() = ByteArray(8) { (effects.getOrNull(it) ?: 0).toByte() }

    companion object {
        val notification = HapticPattern(listOf(47, 152), repeats = 0)
        val gentle = HapticPattern(listOf(47, 152), repeats = 3)
        val strong = HapticPattern(listOf(47, 152), repeats = 7)
        /** The same buzz with no pauses. Not yet felt on a real band. */
        val max = HapticPattern(List(8) { 47 }, repeats = 7)
    }
}

/** One alarm slot on the band. */
data class BandAlarmRecord(
    val id: Int = 1,
    val fireAt: Moment,
    val pattern: HapticPattern = HapticPattern.strong,
    val duration: Int = 60,
    val crescendo: Boolean = false,
) {
    val isValid: Boolean get() = id in 1..6 && pattern.isValid && (pattern.repeats != 7 || duration in 30..120)
}

/** Safe commands only: nothing that can wipe, reboot or load firmware. */
sealed class BandCommand(val number: Int) {
    abstract val body: ByteArray

    class SetAlarm(val alarm: BandAlarmRecord) : BandCommand(66) {
        override val body: ByteArray get() {
            val seconds = maxOf(0.0, floor(alarm.fireAt.t)).toLong()
            return bytesOf(4, alarm.id) + seconds.le32() + 0.le16() + alarm.pattern.effectBytes +
                alarm.pattern.loopControl.le16() + bytesOf(alarm.pattern.repeats, alarm.duration, if (alarm.crescendo) 1 else 0)
        }
    }
    class ReadAlarm(val id: Int) : BandCommand(67) { override val body get() = bytesOf(4, id) }
    class DisableAlarm(val id: Int) : BandCommand(69) { override val body get() = bytesOf(2, id) }
    object DisableAllAlarms : BandCommand(69) { override val body get() = bytesOf(2, 255) }
    class RunHaptics(val pattern: HapticPattern) : BandCommand(19) {
        override val body get() = bytesOf(1) + pattern.effectBytes + pattern.loopControl.le16() + bytesOf(pattern.repeats)
    }
    object StopHaptics : BandCommand(122) { override val body get() = bytesOf(1) }
    /** Revision 1 gives the known 16-byte CLIENT_HELLO. */
    object Hello : BandCommand(145) { override val body get() = bytesOf(1) }
    object Battery : BandCommand(26) { override val body get() = bytesOf(0) }
    object DataRange : BandCommand(34) { override val body get() = bytesOf(0) }
    object StartHistory : BandCommand(22) { override val body get() = bytesOf(0) }
    /** Lets the band delete a history chunk. Guest mode never sends it. */
    class HistoryAck(val token: ByteArray) : BandCommand(23) { override val body get() = bytesOf(1) + token }
    class RealtimeHR(val on: Boolean) : BandCommand(3) { override val body get() = bytesOf(if (on) 1 else 0) }

    /** Commands that change the band (never sent in guest or listen-only mode). */
    val writes: Boolean get() = this is SetAlarm || this is DisableAlarm || this is DisableAllAlarms ||
        this is RunHaptics || this is StopHaptics || this is HistoryAck

    fun frame(sequence: Int): ByteArray = WhoopFrame.command(number, sequence, body)
}

/** What the person sets in the app. The band only holds the next occurrence. */
data class WakeAlarm(val hour: Int, val minute: Int, /** 1 = Sunday ... 7 = Saturday; empty = once. */ val weekdays: Set<Int> = emptySet()) {
    fun nextOccurrence(after: Moment, cal: Cal = Cal()): Moment? =
        (0..7).map { cal.at(after, plusDays = it, hour, minute) }
            .firstOrNull { it > after + 1.0 && (weekdays.isEmpty() || cal.weekday(it) in weekdays) }
}
