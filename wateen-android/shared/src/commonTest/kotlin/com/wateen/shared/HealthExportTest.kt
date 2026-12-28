package com.wateen.shared

import com.wateen.shared.health.SleepStage
import com.wateen.shared.imports.HealthExport
import com.wateen.shared.time.Cal
import kotlin.test.*
import kotlinx.datetime.TimeZone

/** The same export as AppleHealthImportTests in Swift. */
class HealthExportTest {
    private fun record(type: String, source: String, from: String, to: String, value: String, more: String = "") = "<Record type=\"$type\" sourceName=\"$source\" $more startDate=\"$from +0300\" endDate=\"$to +0300\" value=\"$value\"/>\n"
    private fun sleep(source: String, from: String, to: String, stage: String) = record("HKCategoryTypeIdentifierSleepAnalysis", source, from, to, "HKCategoryValueSleepAnalysis$stage")
    private val text = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE HealthData [
<!-- Apple's own notes: don't read them -->
<!ELEMENT HealthData (ExportDate,Me)>
<!ATTLIST HealthData locale CDATA #REQUIRED>
]>
<HealthData locale="en_SA">
""" + sleep("Someone&apos;s &lt;Watch&gt;", "2026-11-20 23:00:00", "2026-11-20 23:20:00", "Awake") + sleep("Someone&apos;s &lt;Watch&gt;", "2026-11-20 23:20:00", "2026-11-21 02:00:00", "AsleepCore") +
        sleep("Someone&apos;s &lt;Watch&gt;", "2026-11-21 02:00:00", "2026-11-21 03:00:00", "AsleepDeep") + sleep("Someone&apos;s &lt;Watch&gt;", "2026-11-21 03:00:00", "2026-11-21 06:00:00", "AsleepREM") +
        sleep("iPhone", "2026-11-20 23:30:00", "2026-11-21 03:00:00", "AsleepUnspecified") +
        record("HKQuantityTypeIdentifierStepCount", "iPhone", "2026-11-21 10:00:00", "2026-11-21 10:10:00", "1000") + record("HKQuantityTypeIdentifierStepCount", "a > b", "2026-11-21 10:00:00", "2026-11-21 10:10:00", "1200") +
        record("HKQuantityTypeIdentifierRestingHeartRate", "Watch", "2026-11-21 08:00:00", "2026-11-21 08:00:00", "58") + record("HKQuantityTypeIdentifierHeartRate", "Watch", "2026-11-21 08:00:00", "2026-11-21 08:00:00", "70") +
        record("HKQuantityTypeIdentifierBodyMass", "Watch", "2026-11-22 08:00:00", "2026-11-22 08:00:00", "100", "unit=\"lb\"") + record("HKQuantityTypeIdentifierHeartRateVariabilitySDNN", "WHOOP", "2026-11-22 08:00:00", "2026-11-22 08:00:00", "50") + "</HealthData>"
    private val cal = Cal(TimeZone.of("Asia/Riyadh"))

    @Test fun readsSleepAndStepsFromOneSource() {
        val r = HealthExport.parse(text, cal)
        assertEquals(10, r.recordsRead)
        val n = r.nights.single()
        assertEquals("apple", n.source); assertEquals(1795204800.0, n.inBed.t); assertEquals(23 * 60, cal.minuteOfDay(n.inBed))
        assertEquals(400.0, n.asleepMinutes, 0.5); assertEquals(60.0, n.minutes[SleepStage.DEEP]!!, 0.5); assertEquals(20.0, n.latencyMinutes, 0.5); assertEquals(840, n.stages.size)
        assertEquals(2, r.days.size); assertEquals(1200.0, r.days[0].steps); assertEquals(58.0, r.days[0].restingHR)
        assertEquals(45.3592, r.days[1].weightKg!!, 1e-6); assertNull(r.days[1].sdnn)
        assertTrue(cal.sameDay(r.days[0].day, n.outOfBed))
    }
    @Test fun turnsAwayOtherFiles() { assertFailsWith<HealthExport.NotHealthExport> { HealthExport.parse("<foo/>") } }
}
