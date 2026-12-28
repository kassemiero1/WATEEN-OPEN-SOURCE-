package com.wateen.app.health

import androidx.health.connect.client.records.HydrationRecord
import androidx.health.connect.client.records.NutritionRecord
import com.wateen.app.band.BandStore
import com.wateen.app.lab.AppleFiles
import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.SleepStage
import com.wateen.shared.imports.HealthExport
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.file.Files
import java.time.Instant
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import javax.crypto.spec.SecretKeySpec
import org.junit.Assert.*
import org.junit.Test

class HealthTest {
    private val cal = Cal(); private val today = cal.startOfDay(Moment(1_798_000_000.0))
    private fun night(back: Int, source: String?) = SleepNight(cal.startOfDay(today, -back) + 1800.0, cal.startOfDay(today, -back) + 7 * 3600.0, listOf(SleepStage.LIGHT), 380.0, 0.9, 5.0, 1, emptyMap(), null, null, null, source)
    private fun whoop(vararg back: Int) = WhoopImport(back.map { b -> com.wateen.shared.imports.WhoopDay(cal.startOfDay(today, -b) - 3600.0, sleepOnset = cal.startOfDay(today, -b) + 1800.0, wakeOnset = cal.startOfDay(today, -b) + 7 * 3600.0) }, emptyList(), 1)
    private fun store() = BandStore(Files.createTempDirectory("h").toFile(), { error(it) }, "1", { SecretKeySpec(ByteArray(32), "AES") })

    @Test fun whatIsSavedToHealthConnect() {
        val at = Moment(1_798_000_000.0); val end = Instant.ofEpochSecond(1_798_000_000)
        (HealthLink.record(IntakeEntry("water", 250.0, at, "Water", id = "w")) as HydrationRecord).let { assertEquals(250.0, it.volume.inMilliliters, 1e-6); assertEquals("w", it.metadata.clientRecordId); assertEquals(end, it.endTime); assertTrue(it.startTime < it.endTime) }
        (HealthLink.record(IntakeEntry("caffeine", 95.0, at, "Coffee", id = "c")) as NutritionRecord).let { assertEquals(95.0, it.caffeine!!.inMilligrams, 1e-6); assertNull(it.energy) }
        (HealthLink.record(IntakeEntry("meal", 640.0, at, "Kabsa", 35.0, 80.0, null, "m")) as NutritionRecord).let { assertEquals(640.0, it.energy!!.inKilocalories, 1e-6); assertEquals(35.0, it.protein!!.inGrams, 1e-6); assertNull(it.totalFat); assertEquals("Kabsa", it.name) }
        assertNull(HealthLink.record(IntakeEntry("water", 0.0, at, "Water")))
    }

    @Test fun appleNightsOnlyFillEmptyMornings() {
        val s = store(); s.save(night(1, null), cal)
        assertTrue(s.saveImport(whoop(2), today, cal))
        val apple = HealthExport((1..300).map { night(it, "apple") }, emptyList(), 300)
        assertTrue(s.saveApple(apple, cal))
        assertEquals(listOf("whoop", null), s.nights().takeLast(2).map { it.source }); assertEquals(200, s.nights().size)
        // The same again changes nothing; Whoop's own import takes its mornings back.
        assertTrue(s.saveApple(apple, cal)); assertEquals(200, s.nights().size); assertEquals(300, s.apple()!!.nights.size)
        assertTrue(s.saveImport(whoop(2, 3), today, cal)); assertEquals(listOf("whoop", "whoop", null), s.nights().takeLast(3).map { it.source })
        assertTrue(s.removeApple()); assertEquals(listOf("whoop", "whoop", null), s.nights().map { it.source }); assertNull(s.apple())
    }

    @Test fun readsTheZipAsAPhoneGetsIt() {
        val xml = "<HealthData><Record type=\"HKQuantityTypeIdentifierStepCount\" sourceName=\"iPhone\" startDate=\"2026-11-21 10:00:00 +0300\" endDate=\"2026-11-21 10:10:00 +0300\" value=\"1000\"/></HealthData>"
        val zip = ByteArrayOutputStream().also { o -> ZipOutputStream(o).use { z -> for ((n, t) in listOf("apple_health_export/export_cda.xml" to "<x/>", "apple_health_export/export.xml" to xml)) { z.putNextEntry(ZipEntry(n)); z.write(t.toByteArray()); z.closeEntry() } } }.toByteArray()
        assertEquals(1000.0, AppleFiles.read(zip.inputStream()).days.single().steps!!, 0.0); assertEquals(1, AppleFiles.read(xml.byteInputStream()).recordsRead)
        assertThrows(HealthExport.NotHealthExport::class.java) { AppleFiles.read("PK nothing".byteInputStream()) }
        assertThrows(HealthExport.NotHealthExport::class.java) { AppleFiles.read("hello".byteInputStream()) }
    }
}
