package com.wateen.app.band

import android.Manifest
import android.app.Application
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Intent
import android.os.Build
import android.os.Looper
import com.wateen.app.MainActivity
import com.wateen.shared.band.BandCommand
import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.BandVault
import com.wateen.shared.band.Channel
import com.wateen.shared.time.Moment
import java.io.File
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

private const val ADDRESS = "AA:BB:CC:DD:EE:01"

/** The Bluetooth steps against Android's simulated radio, on the oldest, the Galaxy's first and the newest Android. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [29, 31, 36])
class BandRadioTest {
    private val app: Application = RuntimeEnvironment.getApplication()
    private val memory = Memory(app.getSharedPreferences("test", 0)).apply { listenOnly = false }
    private val saved = mutableListOf<BandRecord>()
    private val vault = object : BandVault {
        override fun save(records: List<BandRecord>): Boolean { saved += records; return true }
        override fun logRaw(bytes: ByteArray, channel: Channel, at: Moment) {}
        override fun flushRaw() = true
    }
    private val radio by lazy { BandRadio(app, memory, vault, ConnectionLog(File(app.filesDir, "log.txt"))) }
    private val device: BluetoothDevice get() = app.getSystemService(BluetoothManager::class.java).adapter.getRemoteDevice(ADDRESS)
    private val gatt: BluetoothGatt get() = shadowOf(device).bluetoothGatts.last()
    private val callback get() = shadowOf(gatt).gattCallback!!

    private fun settle(seconds: Long = 0) { shadowOf(radio.handler.looper).idleFor(Duration.ofSeconds(seconds)); shadowOf(Looper.getMainLooper()).idle() }
    private fun onBand(body: () -> Unit) { radio.handler.post(body); settle() }

    @Before fun allow() {
        shadowOf(app).grantPermissions(*BandRadio.permissions, Manifest.permission.BLUETOOTH, Manifest.permission.BLUETOOTH_ADMIN, Manifest.permission.BLUETOOTH_CONNECT)
        app.getSystemService(BluetoothManager::class.java).adapter.enable()
    }

    private fun bandServices(): List<BluetoothGattService> {
        fun service(id: java.util.UUID, vararg chars: java.util.UUID) = BluetoothGattService(id, 0).apply {
            for (c in chars) addCharacteristic(BluetoothGattCharacteristic(c, BluetoothGattCharacteristic.PROPERTY_NOTIFY or BluetoothGattCharacteristic.PROPERTY_READ or BluetoothGattCharacteristic.PROPERTY_WRITE, 0x11).apply {
                addDescriptor(BluetoothGattDescriptor(BandId.notifySwitch, 0x11))
            })
        }
        return listOf(service(BandId.service, BandId.command, BandId.responses, BandId.events, BandId.data), service(java.util.UUID.randomUUID(), BandId.pulse, BandId.firmware))
    }

    /** Pairs and answers like a band until its services are read. */
    private fun connect(bonded: Boolean = true) {
        shadowOf(device).setBondState(if (bonded) BluetoothDevice.BOND_BONDED else BluetoothDevice.BOND_NONE)
        shadowOf(device).setCreatedBond(true)
        radio.pair(ADDRESS); settle()
        assertEquals(Phase.Connecting, radio.state.value.phase)
        bandServices().forEach(shadowOf(gatt)::addDiscoverableService)
        onBand { callback.onConnectionStateChange(gatt, 0, BluetoothProfile.STATE_CONNECTED) }
    }

    private fun characteristic(id: java.util.UUID) = gatt.services.flatMap { it.characteristics }.first { it.uuid == id }

    /** Answers the queued steps one by one, as a band does: the firmware, then each notification switch. */
    @Suppress("DEPRECATION") private fun answerSetUp() {
        val firmware = characteristic(BandId.firmware)
        onBand {
            if (Build.VERSION.SDK_INT >= 33) callback.onCharacteristicRead(gatt, firmware, "50.42.1.0".toByteArray(), 0)
            else { firmware.value = "50.42.1.0".toByteArray(); callback.onCharacteristicRead(gatt, firmware, 0) }
        }
        for (id in BandId.channels.keys) onBand { callback.onDescriptorWrite(gatt, characteristic(id).getDescriptor(BandId.notifySwitch), 0) }
    }

    @Test fun setsUpAndGreetsTheBand() {
        connect(); answerSetUp(); settle(1)
        assertEquals("50.42.1.0", radio.state.value.band.firmware)
        assertEquals(Phase.Connected, radio.state.value.phase)
        assertEquals(ADDRESS, memory.address)
        // The first thing said is the hello, and nothing at all in listening mode.
        assertTrue(shadowOf(gatt).latestWrittenBytes.contentEquals(BandCommand.Hello.frame(1)))
    }

    @Test fun listeningWritesNothing() {
        memory.listenOnly = true
        connect(); answerSetUp(); settle(60)
        assertEquals(Phase.Connected, radio.state.value.phase)
        assertEquals(null, shadowOf(gatt).latestWrittenBytes)
    }

    @Test fun waitsForThePersonToAllowPairing() {
        connect(bonded = false); settle(5)
        assertEquals(Phase.Connecting, radio.state.value.phase)
        shadowOf(device).setBondState(BluetoothDevice.BOND_BONDED)
        app.sendBroadcast(Intent(BluetoothDevice.ACTION_BOND_STATE_CHANGED).putExtra(BluetoothDevice.EXTRA_DEVICE, device).putExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.BOND_BONDED))
        shadowOf(Looper.getMainLooper()).idle(); settle()
        assertEquals(Phase.Connected, radio.state.value.phase)
    }

    @Test fun aRefusedPairingStopsAndSaysSo() {
        connect(bonded = false)
        app.sendBroadcast(Intent(BluetoothDevice.ACTION_BOND_STATE_CHANGED).putExtra(BluetoothDevice.EXTRA_DEVICE, device).putExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.BOND_NONE))
        shadowOf(Looper.getMainLooper()).idle(); settle(120)
        assertEquals(Phase.Idle, radio.state.value.phase)
        assertTrue(radio.state.value.band.problem != null)
        assertEquals(1, shadowOf(device).bluetoothGatts.size)
    }

    @Test @Suppress("DEPRECATION") fun savesThePulseAndComesBackAfterADrop() {
        connect()
        val pulse = gatt.services.flatMap { it.characteristics }.first { it.uuid == BandId.pulse }
        onBand {
            if (Build.VERSION.SDK_INT >= 33) callback.onCharacteristicChanged(gatt, pulse, byteArrayOf(0, 66))
            else { pulse.value = byteArrayOf(0, 66); callback.onCharacteristicChanged(gatt, pulse) }
        }
        assertEquals(66, radio.state.value.band.bpm)
        onBand { callback.onConnectionStateChange(gatt, 8, BluetoothProfile.STATE_DISCONNECTED) }
        assertEquals(66, saved.single().bpm)
        assertEquals(Phase.Connecting, radio.state.value.phase)
        settle(5)
        assertEquals(2, shadowOf(device).bluetoothGatts.size)
    }

    @Test fun aBandThatStopsAnsweringIsReconnected() {
        connect(); settle(29)
        assertEquals(1, shadowOf(device).bluetoothGatts.size)
        settle(5)
        assertEquals(2, shadowOf(device).bluetoothGatts.size)
    }

    @Test fun disconnectAndForgetStay() {
        connect(); radio.disconnect(); settle(600)
        assertEquals(Phase.Idle, radio.state.value.phase)
        assertEquals(1, shadowOf(device).bluetoothGatts.size)
        radio.forget(); settle()
        assertFalse(radio.state.value.paired)
        assertEquals(null, memory.address)
    }

    @Test fun theAppOpensAndTheServiceStarts() {
        Robolectric.buildActivity(MainActivity::class.java).setup().use { it.get() }
        Robolectric.buildService(BandService::class.java).create().startCommand(0, 1)
    }
}
