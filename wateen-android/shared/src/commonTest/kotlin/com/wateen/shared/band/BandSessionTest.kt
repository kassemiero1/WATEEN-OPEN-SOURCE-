package com.wateen.shared.band

import com.wateen.shared.time.Moment
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val T0 = 1_790_000_000L

/** Builds frames the way a band sends them (made-up values). */
object FakeFrames {
    fun frame(type: Int, seq: Int, rest: ByteArray): ByteArray {
        var inner = bytesOf(type, seq) + rest
        while (inner.size % 4 != 0) inner += 0.toByte()
        val head = bytesOf(0xAA, 0x01) + (inner.size + 4).let { bytesOf(it and 0xFF, it shr 8) } + bytesOf(0, 1)
        return head + WhoopFrame.crc16Modbus(head).let { bytesOf(it and 0xFF, it shr 8) } + inner + le(WhoopFrame.crc32(inner))
    }
    private fun le(v: Long) = ByteArray(4) { (v shr (8 * it)).toByte() }

    fun second(unix: Long, bpm: Int, layout: Int = 18, oxygen: Int = 0): ByteArray {
        val b = ByteArray(112)   // starts at frame byte 10
        le(unix).copyInto(b, 5); b[12] = bpm.toByte(); b[13] = 0; b[72] = oxygen.toByte()
        le(1f.toRawBits().toLong()).copyInto(b, 31)
        return frame(47, layout, b)
    }
    fun end(token: Int) = frame(49, 0, bytesOf(2) + ByteArray(10) + ByteArray(8) { token.toByte() } + ByteArray(4))
    fun complete() = frame(49, 0, bytesOf(3) + ByteArray(10))
    fun reply(command: Int, body: ByteArray) = frame(36, 1, bytesOf(command, 1, 1) + body)
    fun answer(command: Int, seq: Int, result: Int) = frame(36, 1, bytesOf(command, seq, result) + ByteArray(4))
}

private class Memory : BandMemory {
    override var listenOnly = false
    override var buzzWhileListening = false
    override var wasLocked = false
    override var lastFirmware: String? = null
    override var lastSync: Moment? = null
    override var firstUnlocked: Moment? = null
    override var lastUnlocked: Moment? = null
}

private class Vault : BandVault {
    val saved = mutableListOf<BandRecord>()
    val raw = mutableListOf<ByteArray>()
    var full = false
    override fun save(records: List<BandRecord>): Boolean { if (!full) saved += records; return !full }
    override fun logRaw(bytes: ByteArray, channel: Channel, at: Moment) { raw += bytes }
    override fun flushRaw() = !full
}

class BandSessionTest {
    private val memory = Memory()
    private val vault = Vault()
    private val sent = mutableListOf<ByteArray>()
    private var now = Moment(T0.toDouble())
    private val session = BandSession(vault, memory, { sent += it }, {})
    private fun commands() = sent.map { it.u8(10) }
    private fun wait(seconds: Int) = repeat(seconds) { now += 1.0; session.step(now) }
    private fun get(vararg frames: ByteArray) = frames.forEach { session.receive(it, Channel.DATA, now) }

    private fun connect() { session.connected(now); session.firmware("50.42.1.0"); session.ready(now) }
    private fun syncing() { connect(); wait(3) }

    @Test fun greetsThenAsksForHistory() {
        syncing()
        assertEquals(listOf(145, 26, 22), commands())
        assertIs<SyncStatus.Syncing>(session.status.sync)
    }

    private val replies = mutableListOf<BandReply>()
    private fun ask(c: BandCommand) = session.ask(c, now) { replies += it }
    private fun answer(result: Int) = sent.last().let { get(FakeFrames.answer(it.u8(10), it.u8(9), result)) }

    @Test fun tellsHowTheBandAnswered() {
        ask(BandCommand.StopHaptics); assertEquals<BandReply>(BandReply.NotConnected, replies.last())
        connect(); wait(1)
        ask(BandCommand.StopHaptics); answer(2); assertEquals(1, replies.size, "still coming")
        answer(1); assertEquals<BandReply>(BandReply.Done, replies.last())
        ask(BandCommand.DisableAlarm(1)); answer(0); assertEquals<BandReply>(BandReply.Rejected(0), replies.last())
        ask(BandCommand.StopHaptics); wait(7); assertEquals(3, replies.size)
        wait(2); assertEquals<BandReply>(BandReply.Timeout, replies.last())
        ask(BandCommand.StopHaptics); session.disconnected(); assertEquals<BandReply>(BandReply.NotConnected, replies.last()); assertEquals(5, replies.size)
    }

    @Test fun onlyAllowedBuzzesGoOutWhileListening() {
        memory.listenOnly = true; connect()
        ask(BandCommand.RunHaptics(HapticPattern.strong)); assertEquals<BandReply>(BandReply.ListenOnly, replies.last())
        assertTrue(sent.isEmpty())
        memory.buzzWhileListening = true
        ask(BandCommand.DisableAlarm(1)); assertEquals<BandReply>(BandReply.ListenOnly, replies.last()); assertTrue(sent.isEmpty())
        ask(BandCommand.RunHaptics(HapticPattern.strong)); assertEquals(1, sent.size); answer(1); assertEquals<BandReply>(BandReply.Done, replies.last())
    }

    @Test fun waitsTwoSecondsForAnUnknownFirmware() {
        session.connected(now); session.ready(now)
        wait(1); assertTrue(sent.isEmpty())
        wait(1); assertEquals(listOf(145), commands())
    }

    @Test fun acknowledgesOnlyWhatIsSaved() {
        syncing()
        get(FakeFrames.second(T0, 60), FakeFrames.second(T0 + 1, 61))
        assertTrue(vault.saved.isEmpty() && 23 !in commands())
        get(FakeFrames.end(7))
        assertEquals(listOf(60, 61), vault.saved.map { it.bpm })
        assertEquals(23, commands().last())
        assertTrue(sent.last().copyOfRange(12, 20).all { it == 7.toByte() })
        get(FakeFrames.complete())
        assertEquals(SyncStatus.Done(2), session.status.sync)
        assertEquals(now, memory.lastSync)
    }

    @Test fun aFullPhoneKeepsTheDataOnTheBand() {
        syncing(); vault.full = true
        get(FakeFrames.second(T0, 60), FakeFrames.end(7))
        assertFalse(23 in commands())
        assertIs<SyncStatus.Failed>(session.status.sync)
        // Space again: the band sends the same seconds once more and now they are kept.
        vault.full = false; session.syncNow(now)
        get(FakeFrames.second(T0, 60), FakeFrames.end(7))
        assertEquals(1, vault.saved.size); assertEquals(23, commands().last())
    }

    @Test fun aDropInTheMiddleLosesNothing() {
        syncing()
        get(FakeFrames.second(T0, 60), FakeFrames.end(1), FakeFrames.second(T0 + 1, 61))
        session.disconnected()
        assertIs<SyncStatus.Failed>(session.status.sync)
        sent.clear(); syncing()
        get(FakeFrames.second(T0 + 1, 61), FakeFrames.second(T0 + 2, 62), FakeFrames.end(2), FakeFrames.complete())
        assertEquals(listOf(60, 61, 62), RecordCodec.merge(vault.saved).map { it.bpm })
    }

    @Test fun framesSplitAcrossNotificationsAreJoined() {
        syncing()
        val all = FakeFrames.second(T0, 60) + FakeFrames.end(3)
        all.toList().chunked(20).forEach { get(it.toByteArray()) }
        assertEquals(1, vault.saved.size)
    }

    @Test fun listeningNeverWritesAndStillKeepsACopy() {
        memory.listenOnly = true
        connect(); wait(120); session.syncNow(now)
        get(FakeFrames.second(T0, 60), FakeFrames.end(7), FakeFrames.complete())
        assertTrue(sent.isEmpty())
        assertEquals(1, vault.saved.size)
    }

    @Test fun historyAfterALockStopsBeforeAnyAcknowledgement() {
        memory.wasLocked = true
        syncing()
        get(FakeFrames.second(T0, 60), FakeFrames.end(7))
        assertTrue(memory.listenOnly && 23 !in commands())
    }

    @Test fun nothingNewSoonAfterASyncIsNotALock() {
        memory.lastUnlocked = now - 3600.0
        syncing(); wait(60)
        assertEquals(SyncStatus.Done(0), session.status.sync)
        assertFalse(memory.wasLocked)
    }

    @Test fun silenceFromAnUnknownBandIsALock() {
        syncing(); wait(60)
        assertIs<SyncStatus.Failed>(session.status.sync)
        assertTrue(memory.wasLocked)
    }

    @Test fun newFirmwareSwitchesToListening() {
        memory.lastFirmware = "50.41.0.0"
        connect(); wait(5)
        assertTrue(memory.listenOnly && sent.isEmpty())
    }

    @Test fun livePulseIsSavedAndClearedOnDisconnect() {
        connect()
        session.receive(bytesOf(0, 72), Channel.STANDARD_HR, now)
        assertEquals(72, session.status.bpm)
        session.disconnected()
        assertNull(session.status.bpm)
        assertEquals(72, vault.saved.single().bpm)
    }

    @Test fun helloRepliesAreNeverLogged() {
        syncing(); vault.raw.clear()
        session.receive(FakeFrames.reply(145, ByteArray(100)), Channel.RESPONSES, now)
        assertTrue(vault.raw.isEmpty())
        session.receive(FakeFrames.reply(26, bytesOf(0xE8, 0x01)), Channel.RESPONSES, now)
        assertEquals(48.8, session.status.battery)
    }

    @Test fun theStandardBatteryWinsABigDisagreement() {
        syncing(); session.standardBattery(95)
        session.receive(FakeFrames.reply(26, bytesOf(100, 0)), Channel.RESPONSES, now)
        assertEquals(95.0, session.status.battery)
    }

    @Test fun coverageCountsGaps() {
        val r = (0L..100L).filter { it !in 11..89 }.map { BandRecord(Moment((T0 + it).toDouble()), 60, motion = MotionState.of(0)) }
        val c = Coverage(r, Moment(T0.toDouble()), Moment(T0 + 1000.0))
        assertEquals(80.0, c.missing); assertEquals(22, c.stored)
    }

    @Test fun secondsAreReadInOrderAndOnlyTheOnesAskedFor() {
        val t = 1_800_000_000.0
        val history = BandRecord(Moment(t), 55, listOf(1090.0), motion = MotionState.SLEEP); val live = BandRecord(Moment(t), 57)
        assertEquals(listOf(55), RecordCodec.merge(listOf(history, live)).map { it.bpm }); assertEquals(listOf(55), RecordCodec.merge(listOf(live, history)).map { it.bpm })
        assertEquals(listOf(58, 60), RecordCodec.merge(listOf(BandRecord(Moment(t + 1), 60), live, BandRecord(Moment(t), 58))).map { it.bpm })
        assertEquals(listOf(63, 64, 65), RecordCodec.decode(RecordCodec.encode(List(10) { BandRecord(Moment(t + it), 60 + it) }), t + 3, t + 5).map { it.bpm })
    }

    @Test fun thePossibleOxygenByteIsKept() {
        val records = listOf(FakeFrames.second(T0, 60, oxygen = 96), FakeFrames.second(T0 + 1, 60)).map { HistoryDecoder.record(WhoopPacket(it))!! }
        assertEquals(listOf(96, null), records.map { it.oxygen })
        assertEquals(records, RecordCodec.decode(RecordCodec.encode(records)))
        val plain = records[0].copy(oxygen = null)
        assertEquals(RecordCodec.encode(listOf(records[0])).size, RecordCodec.encode(listOf(plain)).size + 1)
        assertEquals(listOf(plain), RecordCodec.decode(RecordCodec.encode(listOf(plain))))
    }
}
