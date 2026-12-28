package com.wateen.app.demo

import com.wateen.app.band.BandStore
import com.wateen.app.pages.sleepFiles
import com.wateen.shared.band.BandRecord
import com.wateen.shared.demo.DemoData
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import java.nio.file.Files
import javax.crypto.spec.SecretKeySpec
import org.junit.Assert.*
import org.junit.Test

class DemoTest {
    private val cal = Cal(); private val end = cal.startOfDay(Moment(1_795_860_000.0)) + 21 * 3600.0

    @Test fun demoNightsLookReal() {
        val all = mutableListOf<BandRecord>(); val set = DemoData.make(end, 5, cal = cal) { all += it }
        assertEquals(5, set.whoop.days.size); assertEquals(5, set.screenshots.size); assertTrue(all.size > 100_000)
        assertTrue(all.zipWithNext().all { (a, b) -> a.time < b.time && a.steps!! <= b.steps!! })
        val day = cal.startOfDay(end); val n = SleepAnalyzer.analyze(Epoch.build(all.filter { it.time >= day - 6 * 3600.0 && it.time < day + 14 * 3600.0 }))!!
        assertTrue("${n.asleepMinutes}", n.asleepMinutes in 280.0..560.0); assertNotNull(n.rmssd); assertNotNull(n.restingHR); assertFalse(n.lowQuality)
        assertEquals(set.whoop, DemoData.make(end, 5, cal = cal) {}.whoop)
    }

    @Test fun fillsAFolderOfItsOwn() {
        val home = Files.createTempDirectory("demo").toFile(); File(home, "band").mkdirs(); File(home, "band/nights.sealed").writeText("mine")
        val store = BandStore(File(home, DemoMode.BAND), { error(it) }, "demo", { SecretKeySpec(ByteArray(32), "AES") })
        DemoMode.fill(store, Person(30), end, cal, 7)
        assertEquals(6, store.nights().count { it.source == null }); assertEquals(7, store.whoop()!!.days.size); assertEquals(5, store.screenshots().size)
        assertEquals(6, store.days().size); assertTrue(store.days().all { it.strain!! > 0 && it.kcal!! > 1000 && it.steps!! > 0 }); assertTrue(store.days().count { it.recovery != null } >= 2)
        val t = Today.of(store, NapFinder(store), Person(30), end, cal); assertNotNull(t.night); assertNotNull(t.recovery); assertNotNull(t.strain)
        val files = sleepFiles(File(home, "shared"), com.wateen.app.design.Words(false, emptyMap()), t, store.nights(), store.days())!!
        assertEquals(3, files.size); assertTrue(files[0].name.startsWith("Wateen sleep 20")); assertTrue(files[1].readText().startsWith("[{"))
        DemoMode.erase(home); assertFalse(File(home, DemoMode.BAND).exists()); assertEquals("mine", File(home, "band/nights.sealed").readText())
    }
}
