package com.wateen.app.band

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.ParcelUuid
import android.os.PowerManager
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import com.wateen.shared.band.BandCommand
import com.wateen.shared.band.BandReply
import com.wateen.shared.band.BandSession
import com.wateen.shared.band.BandStatus
import com.wateen.shared.band.BandVault
import com.wateen.shared.band.Channel
import com.wateen.shared.band.Note
import com.wateen.shared.band.SyncStatus
import com.wateen.shared.time.Moment
import java.util.UUID
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

/** The band's services (WhoopUUID on the iPhone). FD4B... is WHOOP's own and unofficial; the rest are Bluetooth standards. */
object BandId {
    private fun whoop(n: Int) = UUID.fromString("fd4b%04x-cce1-4033-93ce-002d5875f58a".format(n))
    private fun standard(n: Int) = UUID.fromString("%08x-0000-1000-8000-00805f9b34fb".format(n))
    val service = whoop(1); val command = whoop(2); val responses = whoop(3); val events = whoop(4); val data = whoop(5)
    val pulse = standard(0x2A37); val battery = standard(0x2A19); val serial = standard(0x2A25); val firmware = standard(0x2A26)
    val notifySwitch = standard(0x2902)
    val channels = mapOf(responses to Channel.RESPONSES, events to Channel.EVENTS, data to Channel.DATA, pulse to Channel.STANDARD_HR)
}

sealed interface Phase {
    data class Unavailable(val why: Note) : Phase
    data object Idle : Phase
    data object Scanning : Phase
    data object Connecting : Phase
    data object Connected : Phase
}
data class Found(val id: String, val name: String, val rssi: Int)
data class BandState(val phase: Phase = Phase.Idle, val found: List<Found> = emptyList(), val savedId: String? = null, val band: BandStatus = BandStatus()) {
    val paired get() = savedId != null
}

/**
 * The Bluetooth half of the band connection; what is said over it is in [BandSession]. Everything runs on its own
 * thread, so saving never holds the screen. Android does one Bluetooth operation at a time, so they queue.
 */
@SuppressLint("MissingPermission")
class BandRadio(private val app: Context, private val memory: Memory, vault: BandVault, private val log: ConnectionLog) {
    val state = MutableStateFlow(BandState(savedId = memory.address))
    val current: StateFlow<BandState> get() = state

    internal val handler = Handler(HandlerThread("band").apply { start() }.looper)
    private val manager = app.getSystemService(BluetoothManager::class.java)
    private val adapter: BluetoothAdapter? get() = manager?.adapter
    private val awake = app.getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "wateen:sync").apply { setReferenceCounted(false) }
    private val session = BandSession(vault, memory, { enqueue(Op.Write(it)) }, ::show)

    /** Set before connecting; both are called on the band's thread. */
    fun listen(beat: (Int, Moment) -> Unit, sign: (String) -> Unit) { session.onBeat = beat; session.onSign = sign }

    private var gatt: BluetoothGatt? = null
    private var stopped = false
    private var listening = false
    private var chars = mapOf<UUID, BluetoothGattCharacteristic>()
    private var discovering = false
    private var settingUp = false
    private var failures = 0
    private var connectingSince = 0L
    private var lastValue = 0L
    private var lastKick = 0L

    private var phase: Phase
        get() = state.value.phase
        set(v) = state.update { it.copy(phase = v) }

    init { state.update { it.copy(band = session.status) } }

    private fun show(status: BandStatus) {
        val was = state.value.band.sync is SyncStatus.Syncing
        val now = status.sync is SyncStatus.Syncing
        state.update { it.copy(band = status) }
        if (was == now) return
        // The phone stays awake and the link fast only while history is coming in.
        if (now) awake.acquire(30 * 60_000L) else if (awake.isHeld) awake.release()
        gatt?.requestConnectionPriority(if (now) BluetoothGatt.CONNECTION_PRIORITY_HIGH else BluetoothGatt.CONNECTION_PRIORITY_BALANCED)
    }

    private fun run(body: () -> Unit) { handler.post(body) }

    // MARK: What the screens ask for

    /** Launch, a restart of the phone, or the Connect button. */
    fun resume() = run { if (memory.address != null) { stopped = false; if (available()) reconnect(direct = true); watch() } }

    /** Coming back to the app: look at the link without undoing a disconnect the person asked for. */
    fun check() = run { if (memory.address != null && !stopped) { if (available()) watchOnce(); watch() } }

    fun search() = run {
        state.update { it.copy(found = emptyList()) }
        if (available()) scan()
    }
    fun stopSearch() = run { endScan(); if (phase == Phase.Scanning) phase = Phase.Idle }

    fun pair(id: String) = run {
        if (!available()) return@run
        endScan()
        stopped = false; failures = 0
        memory.address = id
        state.update { it.copy(savedId = id) }
        log.add("pair")
        connect(direct = true); watch()
    }

    fun disconnect() = run {
        stopped = true
        log.add("disconnect tapped")
        close(); phase = Phase.Idle
    }

    /** Forgets the band. Saved data stays. */
    fun forget() = run {
        stopped = true
        close()
        memory.address = null
        session.forget()
        state.value = BandState(band = session.status)
    }

    /** Sends one command; the answer comes on the caller's coroutine. */
    suspend fun ask(command: BandCommand): BandReply = suspendCancellableCoroutine { c -> run { session.ask(command, Moment.now()) { r -> if (c.isActive) c.resume(r) } } }

    fun sync() = run { session.syncNow(Moment.now()) }
    fun listenOnly(on: Boolean) = run { session.listenOnly(on, Moment.now()) }

    companion object {
        /** Android 11 and older ask for location to search for Bluetooth devices. */
        val permissions: Array<String> = if (Build.VERSION.SDK_INT >= 31) arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
            else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        fun allowed(c: Context) = permissions.all { ContextCompat.checkSelfPermission(c, it) == PackageManager.PERMISSION_GRANTED }

        private const val OPERATION_MS = 30_000L
        private const val PAIRING_MS = 60_000L
    }

    // MARK: Bluetooth on and off, searching

    private fun available(): Boolean {
        val why = when {
            adapter == null -> "This iPhone doesn't support Bluetooth LE."
            !allowed(app) -> "Bluetooth is off for Wateen. Allow Nearby devices for Wateen in Settings."
            !adapter!!.isEnabled -> "Bluetooth is off. Turn it on in Quick Settings."
            else -> null
        }
        if (!listening && allowed(app)) {
            listening = true
            val filter = IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED).apply { addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED) }
            ContextCompat.registerReceiver(app, receiver, filter, null, handler, ContextCompat.RECEIVER_EXPORTED)
        }
        if (why != null) phase = Phase.Unavailable(Note(why)) else if (phase is Phase.Unavailable) phase = Phase.Idle
        return why == null
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            if (i.action == BluetoothAdapter.ACTION_STATE_CHANGED) when (i.getIntExtra(BluetoothAdapter.EXTRA_STATE, -1)) {
                BluetoothAdapter.STATE_ON -> { log.add("bluetooth on"); if (available() && !stopped) reconnect(direct = true) }
                BluetoothAdapter.STATE_OFF -> { log.add("bluetooth off"); close(); available() }
            } else {
                val device = IntentCompat.getParcelableExtra(i, BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                val g = gatt ?: return
                if (device?.address != g.device.address || !settingUp) return
                when (i.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, -1)) {
                    BluetoothDevice.BOND_BONDED -> { log.add("paired with the phone"); discover(g) }
                    BluetoothDevice.BOND_NONE -> {
                        // Refused or out of step. Asking again by itself would only bring the pairing question back.
                        log.add("pairing refused")
                        stopped = true; close(); phase = Phase.Idle
                        session.problem(outOfStep)
                    }
                }
            }
        }
    }
    private val outOfStep = Note("The band and this phone are out of step. In Settings > Connections > Bluetooth, unpair the band. Make sure no other app or phone is using it, then pair again here.")

    private fun scan() {
        val scanner = adapter?.bluetoothLeScanner ?: return
        phase = Phase.Scanning
        // A band this phone already knows doesn't always advertise: list it too.
        adapter?.bondedDevices.orEmpty().filter { it.name?.contains("whoop", ignoreCase = true) == true }.forEach { add(Found(it.address, it.name ?: "Whoop 5.0", -100)) }
        scanner.startScan(listOf(ScanFilter.Builder().setServiceUuid(ParcelUuid(BandId.service)).build()),
            ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(), scanned)
    }
    private fun endScan() { if (phase == Phase.Scanning && adapter?.isEnabled == true) adapter?.bluetoothLeScanner?.stopScan(scanned) }
    private fun add(f: Found) = state.update { s -> s.copy(found = (s.found.filter { it.id != f.id } + f).sortedByDescending { it.rssi }) }

    private val scanned = object : ScanCallback() {
        override fun onScanResult(type: Int, r: ScanResult) = run { if (phase == Phase.Scanning) add(Found(r.device.address, r.scanRecord?.deviceName ?: r.device.name ?: "Whoop 5.0", r.rssi)) }
        override fun onScanFailed(code: Int) = run { log.add("search failed $code"); phase = Phase.Idle; session.problem(Note("Couldn't search for bands. Turn Bluetooth off and on, then try again.")) }
    }

    // MARK: Connecting

    private fun reconnect(direct: Boolean) { if (memory.address != null && !stopped && gatt == null && available()) connect(direct) }

    /** A direct connect gives up after about 30 s; otherwise Android waits for the band to come into range. */
    private fun connect(direct: Boolean) {
        val id = memory.address ?: return
        close()
        val device = adapter?.getRemoteDevice(id) ?: return
        phase = Phase.Connecting
        connectingSince = SystemClock.elapsedRealtime()
        log.add("connect ${if (direct) "now" else "when in range"}")
        gatt = device.connectGatt(app, !direct, callback, BluetoothDevice.TRANSPORT_LE, BluetoothDevice.PHY_LE_1M_MASK, handler)
    }

    private fun close() {
        handler.removeCallbacks(timeout); handler.removeCallbacks(step); handler.removeCallbacks(pairingTimeout)
        queue.clear(); running = null; chars = emptyMap(); discovering = false; settingUp = false
        session.disconnected()
        gatt?.let { it.disconnect(); it.close() }
        gatt = null
    }

    private fun lost(why: String) {
        log.add("disconnected: $why")
        val wasUp = phase == Phase.Connected
        close()
        if (stopped) { phase = Phase.Idle; return }
        phase = Phase.Connecting
        connectingSince = SystemClock.elapsedRealtime()
        failures = if (wasUp) 0 else failures + 1
        if (failures >= 3) session.problem(Note("Couldn't connect to the band. Keep it close and try again."))
        // One quick try, then let Android wait for it.
        handler.postDelayed({ reconnect(direct = failures == 0) }, minOf(60_000L, 1_000L + 3_000L * failures))
    }

    private fun discover(g: BluetoothGatt) {
        if (discovering) return
        discovering = true
        handler.removeCallbacks(pairingTimeout)
        handler.postDelayed(timeout, OPERATION_MS)
        if (!g.requestMtu(247)) g.discoverServices()
    }

    private val pairingTimeout = Runnable { gatt?.let { log.add("no pairing answer, going on"); discover(it) } }

    private fun setUp(g: BluetoothGatt) {
        settingUp = false
        chars = g.services.flatMap { it.characteristics }.associateBy { it.uuid }
        if (BandId.command !in chars && BandId.pulse !in chars) return lost("services missing")
        phase = Phase.Connected
        failures = 0
        lastValue = SystemClock.elapsedRealtime()
        log.add("connected")
        session.connected(Moment.now())
        handler.post(step)
        // Device details first: the firmware decides how to greet the band.
        for (id in listOf(BandId.firmware, BandId.serial, BandId.battery)) if (id in chars) enqueue(Op.Read(id))
        for (id in BandId.channels.keys + BandId.battery) if (id in chars) enqueue(Op.Notify(id))
    }

    private val step = object : Runnable {
        override fun run() { session.step(Moment.now()); if (gatt != null) handler.postDelayed(this, 1_000) }
    }

    // MARK: Watching

    private val watcher = object : Runnable { override fun run() { watchOnce(); if (memory.address != null && !stopped) handler.postDelayed(this, 15_000) } }
    private fun watch() { handler.removeCallbacks(watcher); handler.postDelayed(watcher, 15_000) }

    /** Catches a link that went quiet without saying so. */
    private fun watchOnce() {
        if (memory.address == null || stopped || !available()) return
        val now = SystemClock.elapsedRealtime()
        when (phase) {
            Phase.Idle -> reconnect(direct = true)
            Phase.Connecting -> if (gatt != null && !settingUp && now - connectingSince > 300_000) { log.add("connect pending too long"); connect(direct = false) }
            Phase.Connected -> {
                val quiet = now - lastValue
                if (quiet > 300_000) lost("no data for ${quiet / 1000} s")
                else if (quiet > 120_000 && now - lastKick > 120_000) {
                    lastKick = now
                    log.add("no data for ${quiet / 1000} s, asking again")
                    for (id in BandId.channels.keys) if (id in chars) enqueue(Op.Notify(id))
                }
            }
            else -> {}
        }
    }

    // MARK: One operation at a time

    private sealed interface Op {
        data class Read(val id: UUID) : Op
        data class Notify(val id: UUID) : Op
        class Write(val bytes: ByteArray) : Op
    }
    private val queue = ArrayDeque<Op>()
    private var running: Op? = null
    private val timeout = Runnable { lost("an operation got no answer") }

    private fun enqueue(op: Op) { queue += op; next() }
    private fun finished() { handler.removeCallbacks(timeout); running = null; next() }

    private fun next() {
        val g = gatt ?: return
        while (running == null) {
            val op = queue.removeFirstOrNull() ?: return
            running = op
            if (start(g, op)) handler.postDelayed(timeout, OPERATION_MS) else { log.add("couldn't start ${op.javaClass.simpleName}"); running = null }
        }
    }

    @Suppress("DEPRECATION")
    private fun start(g: BluetoothGatt, op: Op): Boolean = when (op) {
        is Op.Read -> chars[op.id]?.let(g::readCharacteristic) ?: false
        is Op.Notify -> {
            val c = chars[op.id]
            val d = c?.getDescriptor(BandId.notifySwitch)
            if (d == null || !g.setCharacteristicNotification(c, true)) false else {
                val on = if (c.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY != 0) BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE else BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
                if (Build.VERSION.SDK_INT >= 33) g.writeDescriptor(d, on) == BluetoothStatusCodes.SUCCESS else { d.value = on; g.writeDescriptor(d) }
            }
        }
        is Op.Write -> chars[BandId.command]?.let { c ->
            if (Build.VERSION.SDK_INT >= 33) g.writeCharacteristic(c, op.bytes, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT) == BluetoothStatusCodes.SUCCESS
            else { c.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT; c.value = op.bytes; g.writeCharacteristic(c) }
        } ?: false
    }

    // MARK: Answers (on the band's thread)

    private val callback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
            if (g !== gatt) return
            if (newState != BluetoothProfile.STATE_CONNECTED) { if (newState == BluetoothProfile.STATE_DISCONNECTED) lost("status $status"); return }
            log.add("link up")
            settingUp = true
            // The band's own messages need a paired link. Pairing first, on its own, so no read has to wait for the person's answer.
            if (g.device.bondState == BluetoothDevice.BOND_BONDED) discover(g)
            else if (g.device.bondState == BluetoothDevice.BOND_BONDING || g.device.createBond()) handler.postDelayed(pairingTimeout, PAIRING_MS)
            else discover(g)
        }

        override fun onMtuChanged(g: BluetoothGatt, mtu: Int, status: Int) { if (g === gatt && settingUp && chars.isEmpty()) g.discoverServices() }

        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
            if (g !== gatt || !settingUp) return
            handler.removeCallbacks(timeout)
            if (status == BluetoothGatt.GATT_SUCCESS) setUp(g) else lost("services: status $status")
        }

        override fun onCharacteristicRead(g: BluetoothGatt, c: BluetoothGattCharacteristic, value: ByteArray, status: Int) {
            if (g !== gatt) return
            if (status == BluetoothGatt.GATT_SUCCESS) read(c.uuid, value)
            finished()
        }

        override fun onDescriptorWrite(g: BluetoothGatt, d: BluetoothGattDescriptor, status: Int) {
            if (g !== gatt) return
            if (status == BluetoothGatt.GATT_SUCCESS) { if (d.characteristic.uuid == BandId.data) session.ready(Moment.now()) }
            else {
                log.add("notify status $status")
                if (status == BluetoothGatt.GATT_INSUFFICIENT_AUTHENTICATION || status == BluetoothGatt.GATT_INSUFFICIENT_ENCRYPTION || status == 137) session.problem(outOfStep)
            }
            finished()
        }

        override fun onCharacteristicWrite(g: BluetoothGatt, c: BluetoothGattCharacteristic, status: Int) {
            if (g !== gatt) return
            if (status != BluetoothGatt.GATT_SUCCESS) { log.add("write status $status"); session.problem(Note("The band refused a command: %@", "$status")) }
            finished()
        }

        override fun onCharacteristicChanged(g: BluetoothGatt, c: BluetoothGattCharacteristic, value: ByteArray) {
            if (g !== gatt) return
            lastValue = SystemClock.elapsedRealtime()
            val channel = BandId.channels[c.uuid]
            if (channel != null) session.receive(value, channel, Moment.now()) else read(c.uuid, value)
        }

        // Android 12 and older call these two instead.
        @Deprecated("Android 12 and older") @Suppress("DEPRECATION")
        override fun onCharacteristicRead(g: BluetoothGatt, c: BluetoothGattCharacteristic, status: Int) { if (Build.VERSION.SDK_INT < 33) onCharacteristicRead(g, c, c.value ?: ByteArray(0), status) }
        @Deprecated("Android 12 and older") @Suppress("DEPRECATION")
        override fun onCharacteristicChanged(g: BluetoothGatt, c: BluetoothGattCharacteristic) { if (Build.VERSION.SDK_INT < 33) onCharacteristicChanged(g, c, c.value ?: return) }
    }

    private fun read(id: UUID, value: ByteArray) {
        fun text() = value.decodeToString().trim { it.isWhitespace() || it.isISOControl() }
        when (id) {
            BandId.firmware -> session.firmware(text())
            BandId.serial -> session.serial(text())
            BandId.battery -> value.firstOrNull()?.let { session.standardBattery(it.toInt() and 0xFF) }
        }
    }
}
