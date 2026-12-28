package com.wateen.shared.band

import com.wateen.shared.time.Moment
import kotlin.math.abs

// The conversation with the band, ported from WhoopBLETransport.swift without its Bluetooth calls, so a
// made-up session can be replayed in tests. Wateen never forges, replays or extracts the WHOOP token.

/** Words for the screen: an English key and what fills it. */
data class Note(val key: String, val args: List<Any> = emptyList()) {
    constructor(key: String, vararg args: Any) : this(key, args.toList())
}

sealed interface SyncStatus {
    data object Idle : SyncStatus
    data class Syncing(val records: Int) : SyncStatus
    data class Done(val records: Int) : SyncStatus
    data class Failed(val why: Note) : SyncStatus
}

/** Where a raw frame came from. Codes as in the iPhone's raw files. */
enum class Channel(val code: Int) { RESPONSES(3), EVENTS(4), DATA(5), STANDARD_HR(0x37) }

/** The phone's storage. */
interface BandVault {
    /** True only once the records are safely on disk: the band may then delete its own copy. */
    fun save(records: List<BandRecord>): Boolean
    fun logRaw(bytes: ByteArray, channel: Channel, at: Moment)
    /** Same promise for the raw frames logged so far. */
    fun flushRaw(): Boolean
}

/** What is remembered between launches. */
interface BandMemory {
    /** Benchmark mode: Wateen only listens, so WHOOP's app keeps every night. On unless the person turned it off. */
    var listenOnly: Boolean
    /** The person let Wateen's own buzzes through in benchmark mode. Nothing else ever goes out then. */
    val buzzWhileListening: Boolean get() = false
    var wasLocked: Boolean
    var lastFirmware: String?
    var lastSync: Moment?
    var firstUnlocked: Moment?
    var lastUnlocked: Moment?
}

data class BandStatus(
    val firmware: String? = null, val serialSuffix: String? = null, val battery: Double? = null, val charging: Boolean = false,
    val bpm: Int? = null, val lock: LockDetector.State = LockDetector.State.Unknown, val sync: SyncStatus = SyncStatus.Idle,
    val problem: Note? = null, val lastSync: Moment? = null, val listenOnly: Boolean = true,
)

/** Call everything from one thread. [write] queues a frame for the band; [changed] gets every new status. */
class BandSession(
    private val vault: BandVault, private val memory: BandMemory, private val write: (ByteArray) -> Unit, private val changed: (BandStatus) -> Unit,
) {
    /** Every heart rate message: the pulse, 0 when it felt none, and when. */
    var onBeat: (Int, Moment) -> Unit = { _, _ -> }
    /** Every message that could be a tap on the band ([TapLearner]). */
    var onSign: (String) -> Unit = {}
    var status = BandStatus(lastSync = memory.lastSync, listenOnly = memory.listenOnly)
        private set(v) { if (v != field) { field = v; changed(v) } }

    private var connected = false
    private var ready = false
    private var helloSent = false
    private var sequence = 1
    private var assemblers = mutableMapOf<Channel, FrameAssembler>()
    private var offload = HistoryOffload()
    private var detector = LockDetector()
    private var lastRealtime: Moment? = null
    private var standardBattery: Double? = null
    private val live = mutableListOf<BandRecord>()
    private var helloBy: Moment? = null
    private var batteryAt: Moment? = null
    private var syncAt: Moment? = null
    private var lastTick: Moment? = null
    private var countShown: Moment? = null

    private class Waiting(val number: Int, val sequence: Int, val until: Moment, val reply: (BandReply) -> Unit)
    private val waiting = mutableListOf<Waiting>()

    // MARK: The link

    fun connected(now: Moment) {
        connected = true; ready = false; helloSent = false; sequence = 1
        assemblers = mutableMapOf(); offload = HistoryOffload(); detector = LockDetector()
        lastRealtime = null; standardBattery = null
        helloBy = null; batteryAt = null; syncAt = null; lastTick = now
        status = status.copy(problem = null, lock = LockDetector.State.Unknown)
    }

    /** The command and data characteristics are set up. The hello waits up to 2 s for the firmware. */
    fun ready(now: Moment) { ready = true; helloBy = now + 2.0; step(now) }

    fun disconnected() {
        if (!connected) return
        connected = false; ready = false; helloSent = false
        waiting.toList().also { waiting.clear() }.forEach { it.reply(BandReply.NotConnected) }
        flushLive()
        status = status.copy(bpm = null,
            sync = if (status.sync is SyncStatus.Syncing) SyncStatus.Failed(Note("The band disconnected. Sync resumes next time.")) else status.sync)
    }

    fun forget() { disconnected(); status = BandStatus(lastSync = memory.lastSync, listenOnly = memory.listenOnly) }
    fun problem(note: Note?) { status = status.copy(problem = note) }

    fun listenOnly(on: Boolean, now: Moment) {
        memory.listenOnly = on
        status = status.copy(listenOnly = on)
        step(now)
    }

    fun firmware(version: String) {
        memory.lastFirmware?.let { if (it != version) protectHistory(Note("the band's firmware changed (%@ to %@)", it, version)) }
        memory.lastFirmware = version
        status = status.copy(firmware = version)
    }

    /** Only the last four characters are kept, for matching the sensor. */
    fun serial(text: String) { status = status.copy(serialSuffix = text.takeLast(4)) }

    fun standardBattery(percent: Int) { if (percent in 0..100) { standardBattery = percent.toDouble(); battery(percent.toDouble()) } }

    fun syncNow(now: Moment) {
        if (memory.listenOnly || !connected || !helloSent) return
        offload = HistoryOffload()
        detector.historyRequested(now)
        status = status.copy(sync = SyncStatus.Syncing(0))
        send(BandCommand.StartHistory)
    }

    /** Runs what is due. Called about once a second and after every notification. */
    fun step(now: Moment) {
        if (!connected) return
        if (ready && !helloSent && !memory.listenOnly && (status.firmware != null || helloBy.due(now))) {
            helloSent = true
            write(BandCommand.Hello.frame(1))
            batteryAt = now + 1.0; syncAt = now + 2.0
        }
        if (waiting.isNotEmpty()) waiting.filter { now >= it.until }.forEach { waiting.remove(it); it.reply(BandReply.Timeout) }
        if (batteryAt.due(now)) { batteryAt = null; send(BandCommand.Battery) }
        if (syncAt.due(now)) { syncAt = null; syncNow(now) }
        if (now.since(lastTick ?: now) >= 5) { lastTick = now; tick(now) }
    }

    /** Sends a command and tells how the band answered, within 8 seconds. In benchmark mode only a buzz and its stop, if allowed. */
    fun ask(command: BandCommand, now: Moment, reply: (BandReply) -> Unit) {
        val buzz = memory.listenOnly && memory.buzzWhileListening && (command is BandCommand.RunHaptics || command is BandCommand.StopHaptics)
        if (memory.listenOnly && !buzz) return reply(BandReply.ListenOnly)
        if (!connected || !(helloSent || buzz && ready)) return reply(BandReply.NotConnected)
        waiting += Waiting(command.number, nextSequence(), now + 8.0, reply)
        write(command.frame(sequence))
    }

    private fun Moment?.due(now: Moment) = this != null && now >= this

    private fun send(command: BandCommand) {
        if (memory.listenOnly) return
        write(command.frame(nextSequence()))
    }
    private fun nextSequence(): Int { sequence = if (sequence == 255) 2 else sequence + 1; return sequence }

    private fun tick(now: Moment) {
        val recentlyOpen = memory.lastUnlocked?.let { now.since(it) < 3 * 86400 } ?: false
        val lock = detector.evaluate(now, FirmwareVersion.parse(status.firmware))
        if (lock is LockDetector.State.Locked) {
            // A band that gave its history in the last three days most likely has nothing new. Noting it as
            // locked would make its next history look like a new WHOOP membership.
            if (!recentlyOpen) memory.wasLocked = true
            if (status.sync is SyncStatus.Syncing) {
                if (recentlyOpen) finishSync(offload.totalRecords, now)
                else status = status.copy(sync = SyncStatus.Failed(Note("The band didn't send history. Live heart rate still works.")))
            }
        }
        status = status.copy(lock = lock)
        if (status.sync is SyncStatus.Syncing && offload.isIdle(now)) finishSync(offload.totalRecords, now)
        flushLive()
    }

    private fun flushLive() {
        if (live.isNotEmpty() && vault.save(live.toList())) live.clear()
        vault.flushRaw()
    }

    private fun finishSync(records: Int, now: Moment) {
        vault.flushRaw()
        memory.lastSync = now
        status = status.copy(sync = SyncStatus.Done(records), lastSync = now)
    }

    /** Signs that a WHOOP membership just started: stop asking for history before it is taken from WHOOP's app. */
    private fun protectHistory(why: Note) {
        if (memory.listenOnly) return
        memory.listenOnly = true
        status = status.copy(listenOnly = true, sync = SyncStatus.Failed(
            Note("Switched to benchmark mode: %@. Wateen won't touch history so the Whoop app keeps every night.", why)))
    }

    private fun battery(v: Double) { status = status.copy(battery = v) }
    /** The standard reading wins when the band's own message is more than 15 points off. */
    private fun ownBattery(v: Double) = battery(standardBattery?.takeIf { abs(v - it) > 15 } ?: v)

    // MARK: Incoming

    fun receive(bytes: ByteArray, channel: Channel, now: Moment) {
        if (!connected) return
        if (channel == Channel.STANDARD_HR) {
            vault.logRaw(bytes, channel, now)
            // The band's own message is richer; the standard one fills in when it's absent.
            if (lastRealtime?.let { now.since(it) > 5 } != false) HeartRateDecoder.standard(bytes, now.t.toLong())?.let { beat(it); onBeat(it.bpm, now) }
        } else for (p in assemblers.getOrPut(channel) { FrameAssembler() }.feed(bytes)) handle(p, channel, now)
        step(now)
    }

    private fun handle(p: WhoopPacket, channel: Channel, now: Moment) {
        val hello = p.kind == WhoopPacket.Kind.COMMAND_RESPONSE && p.byte10 == BandCommand.Hello.number
        // Hello replies and console text carry the serial and the session token: never stored.
        if (!hello && p.kind != WhoopPacket.Kind.CONSOLE) vault.logRaw(p.raw, channel, now)

        if (p.kind == WhoopPacket.Kind.COMMAND_RESPONSE) CommandResponse.from(p)?.let { r ->
            // 2 means the answer is still coming.
            waiting.firstOrNull { r.result != 2 && it.number == r.command && it.sequence == r.originSeq }?.let { waiting.remove(it); it.reply(if (r.success) BandReply.Done else BandReply.Rejected(r.result)) }
        }
        TapLearner.signature(p)?.let(onSign)
        when (p.kind) {
            WhoopPacket.Kind.COMMAND_RESPONSE -> CommandResponse.from(p)?.takeIf { it.success }?.let { r ->
                if (hello) {
                    val info = HelloInfo(r.body)
                    info.batteryPercent?.let { if (it > 0 && it <= 100) ownBattery(it) }
                    if (status.firmware == null) info.firmware?.let { status = status.copy(firmware = it) }
                } else if (r.command == BandCommand.Battery.number && r.body.size >= 2) {
                    val percent = r.body.u16(0) / 10.0
                    if (percent > 0 && percent <= 100) ownBattery(percent)
                }
            }
            WhoopPacket.Kind.REALTIME_HR -> HeartRateDecoder.realtime(p)?.let { lastRealtime = now; beat(it); onBeat(it.bpm, now) }
            WhoopPacket.Kind.HISTORY -> {
                if (memory.wasLocked) { memory.wasLocked = false; protectHistory(Note("the band unlocked after being locked")) }
                detector.sawHistoryData()
                sawUnlocked(now)
                status = status.copy(lock = LockDetector.State.Unlocked)
                offload.handle(p, now)
            }
            WhoopPacket.Kind.EVENT -> BatteryEvent.from(p)?.let { ownBattery(it.percent); status = status.copy(charging = it.charging) }
            WhoopPacket.Kind.CONSOLE -> ConsoleDecoder.text(p)?.let(detector::console)
            else -> {}
        }
        if (p.kind != WhoopPacket.Kind.HISTORY && HistoryMeta.from(p) != null) when (val event = offload.handle(p, now)) {
            is HistoryOffload.Event.Persist -> persist(event.chunk, now)
            is HistoryOffload.Event.Finished -> finishSync(event.totalRecords, now)
            null -> {}
        }
    }

    private fun persist(chunk: HistoryChunk, now: Moment) {
        // Both: a frame this version can't read yet is only in the raw log.
        val saved = vault.save(chunk.records) and vault.flushRaw()
        // Only listening: these are WHOOP's app's frames. Keep a copy, never acknowledge.
        if (memory.listenOnly) return
        if (!saved) { status = status.copy(sync = SyncStatus.Failed(Note("Couldn't save to the iPhone. The band keeps the data until next time."))); return }
        offload.saved(chunk.token)?.let(::send)
        if (countShown?.let { now.since(it) >= 0.5 } != false) { countShown = now; status = status.copy(sync = SyncStatus.Syncing(offload.totalRecords)) }
    }

    private fun sawUnlocked(now: Moment) {
        val last = memory.lastUnlocked
        if (last != null && now.since(last) in 0.0..60.0) return
        if (memory.firstUnlocked == null || last == null || now.since(last) > 60 * 86400) memory.firstUnlocked = now
        memory.lastUnlocked = now
    }

    private fun beat(b: HeartBeat) {
        status = status.copy(bpm = b.bpm)
        if (b.bpm in 25..230) live += BandRecord(time = Moment(b.timeUnix.toDouble()), bpm = b.bpm, rr = b.rrMs)
    }
}

/** What a stretch of saved seconds holds, to check that a night arrived whole. */
class Coverage(records: List<BandRecord>, from: Moment, to: Moment) {
    private val seconds = records.filter { it.time >= from && it.time <= to }.sortedBy { it.time.t }
    val first = seconds.firstOrNull()?.time
    val last = seconds.lastOrNull()?.time
    /** From the band's own memory (with movement), not only the live pulse. */
    val stored = seconds.count { it.motion != null }
    val withPulse = seconds.count { it.bpm != null }
    /** Seconds missing in gaps over a minute, between the first and the last record. */
    val missing = seconds.zipWithNext { a, b -> b.time.since(a.time) }.filter { it > 60 }.sum()
}
