package com.wateen.app.alarm

import android.app.AlarmManager
import android.content.Context
import com.google.zxing.BarcodeFormat
import com.google.zxing.MultiFormatWriter
import com.wateen.app.WateenApp
import com.wateen.shared.time.Moment
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = WateenApp::class)
class WakerTest {
    private val app get() = RuntimeEnvironment.getApplication() as WateenApp
    private val clock get() = app.getSystemService(AlarmManager::class.java)
    private fun words() = shadowOf(clock).scheduledAlarms.map { shadowOf(it.operation).savedIntent.action }

    @Test fun setsAndClearsThePhonesAlarm() {
        org.robolectric.shadows.ShadowAlarmManager.setCanScheduleExactAlarms(true)
        val c = app.choices
        app.waker.schedule(); assertFalse(Waker.WAKE in words())
        c.phoneAlarmOn = true; app.waker.schedule()
        val next = c.alarmTimes.next(Moment.now())!!
        assertEquals((next.t * 1000).toLong(), clock.nextAlarmClock.triggerTime)
        app.waker.schedule(); assertEquals("once, however often it's set", 1, words().count { it == Waker.WAKE })
        c.phoneAlarmOn = false; app.waker.schedule(); assertFalse(Waker.WAKE in words())
    }

    @Test fun ringsUntilTheCheckIsDone() {
        app.choices.phoneAlarmOn = true
        app.waker.fired()
        assertTrue(app.waker.ring.value!!.check)
        assertEquals(WakeService::class.java.name, shadowOf(app).nextStartedService.component!!.className)
        assertFalse("no days picked: it rings once", app.choices.phoneAlarmOn)
        assertNotNull("still ringing after Android restarts the app", Waker(app).ring.value)
        app.waker.practise(); app.waker.endPractice()
        assertNotNull("a try-out can't end a real alarm", app.waker.ring.value)
        app.waker.finish()
        assertNull(app.waker.ring.value); assertNull(Waker(app).ring.value)
    }

    @Test fun keepsRepeatingOnPickedDays() {
        app.choices.phoneAlarmOn = true; app.choices.alarmDays = (1..7).toSet()
        app.waker.fired(); app.waker.finish()
        assertTrue(app.choices.phoneAlarmOn); assertTrue(Waker.WAKE in words())
    }

    @Test fun givesUpAfterAnHour() {
        app.getSharedPreferences("alarm", Context.MODE_PRIVATE).edit().putString("since", (Moment.now() - 3700.0).t.toString()).commit()
        assertNull(Waker(app).ring.value)
    }

    @Test fun bedtimeFollowsTheAlarm() {
        val c = app.choices; val now = Moment.now()
        c.usualWake = 8 * 60; c.alarmMinutes = 6 * 60
        assertEquals(8 * 60, c.wakeMinutes(now)); c.alarmOn = true; assertEquals(6 * 60, c.wakeMinutes(now))
    }

    @Test fun readsABarcodeEitherWayUp() {
        val m = MultiFormatWriter().encode("5901234123457", BarcodeFormat.EAN_13, 400, 200)
        val stride = 416
        val flat = ByteArray(stride * 200) { i -> if (i % stride < 400 && m.get(i % stride, i / stride)) 20 else -20 }
        assertEquals("5901234123457", barcode(flat, stride, 400, 200))
        val up = ByteArray(200 * 400) { i -> if (m.get(i / 200, i % 200)) 20 else -20 }
        assertEquals("5901234123457", barcode(up, 200, 200, 400))
        assertNull(barcode(ByteArray(200 * 400) { 90 }, 200, 200, 400))
    }

    @Test fun theSirenIsLoudAndLoopsCleanly() {
        val s = Siren.sound()
        assertEquals(Siren.RATE, s.size); assertTrue(s.max() > 31_000); assertEquals(0, s.first().toInt()); assertEquals(0, s.last().toInt())
    }
}
