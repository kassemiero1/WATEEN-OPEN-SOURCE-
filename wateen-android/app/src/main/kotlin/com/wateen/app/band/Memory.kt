package com.wateen.app.band

import android.content.SharedPreferences
import androidx.core.content.edit
import com.wateen.shared.band.BandMemory
import com.wateen.shared.time.Moment
import kotlin.properties.ReadWriteProperty
import kotlin.reflect.KProperty

/** Small settings, no readings. Same names as the iPhone's. */
class Memory(private val prefs: SharedPreferences) : BandMemory {
    /** On unless the person turned it off: when unsure, Wateen never acknowledges. */
    override var listenOnly by Flag("band.benchmark", true)
    override var buzzWhileListening by Flag("bandAlerts.benchmarkBuzz", false)
    override var wasLocked by Flag("band.wasLocked", false)
    override var lastFirmware by Text("band.lastFirmware")
    override var lastSync by Time("band.lastSync")
    override var firstUnlocked by Time("band.unlockStart")
    override var lastUnlocked by Time("band.lastUnlocked")
    var address by Text("band.peripheralID")
    var membershipAsked by Flag("band.membershipAsked", false)
    var bandName by Text("band.displayName")
    var getStartedHidden by Flag("home.getStarted.hidden", false)
    var batteryAsked by Flag("band.batteryAsked", false)

    /** Setup was finished. */
    var onboarded by Flag("app.onboarded", false)
    /** "english" or "arabic"; null follows the phone. */
    var language by Text("app.language")
    var arabicDigits by Flag("app.digits.arabic", false)

    private inner class Flag(val key: String, val start: Boolean) : ReadWriteProperty<Any?, Boolean> {
        override fun getValue(thisRef: Any?, property: KProperty<*>) = prefs.getBoolean(key, start)
        // Written before going on: a flag that protects WHOOP's history must survive a crash.
        override fun setValue(thisRef: Any?, property: KProperty<*>, value: Boolean) = prefs.edit(commit = true) { putBoolean(key, value) }
    }
    private inner class Text(val key: String) : ReadWriteProperty<Any?, String?> {
        override fun getValue(thisRef: Any?, property: KProperty<*>) = prefs.getString(key, null)
        override fun setValue(thisRef: Any?, property: KProperty<*>, value: String?) = prefs.edit { putString(key, value) }
    }
    private inner class Time(val key: String) : ReadWriteProperty<Any?, Moment?> {
        override fun getValue(thisRef: Any?, property: KProperty<*>) = prefs.getString(key, null)?.toDoubleOrNull()?.let(::Moment)
        override fun setValue(thisRef: Any?, property: KProperty<*>, value: Moment?) = prefs.edit { putString(key, value?.t?.toString()) }
    }
}
