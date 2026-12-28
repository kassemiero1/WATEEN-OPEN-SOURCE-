package com.wateen.shared

import com.wateen.shared.labs.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.*

class LabsTest {
    private val cal = Cal()
    @Test fun aReportIsRead() {
        val p = Labs.parse("```{\"date\":\"2026-11-03\",\"lab\":null,\"results\":[{\"name\":\"Vitamin D\",\"value\":\"١٨٫٥\",\"unit\":\"ng/mL\",\"low\":30,\"high\":100},{\"name\":\"Note\",\"value\":\"negative\"},{\"name\":\"Ferritin\",\"value\":44,\"low\":null},{\"value\":3}]}```", cal)!!
        assertEquals(listOf("Vitamin D", "Ferritin"), p.markers.map { it.name }); assertEquals(18.5, p.markers[0].value); assertEquals(LabMarker.Flag.LOW, p.markers[0].flag); assertEquals(LabMarker.Flag.UNKNOWN, p.markers[1].flag)
        assertEquals(p.date, cal.startOfDay(p.date!!)); assertNull(p.lab); assertNull(Labs.parse("{\"a\":1}", cal)); assertNull(Labs.parse("{\"date\":\"soon\",\"results\":[]}", cal)!!.date)
    }
    @Test fun pagesJoinIntoOneReport() {
        val day = Moment(1_790_000_000.0); fun m(n: String, v: Double = 1.0) = LabMarker(n, v)
        val r = LabReport(Moment(0.0)).plus(LabPage(day, null, listOf(m("A"), m("B"))), true).plus(LabPage(Moment(5.0), "Al Borg", listOf(m("B", 9.0), m("C"))), false)
        assertEquals(day, r.date); assertEquals("Al Borg", r.lab); assertEquals(listOf("A", "B", "C"), r.markers.map { it.name }); assertEquals(1.0, r.markers[1].value)
        val older = LabReport(Moment(9.0), "", listOf(m("a", 5.0)))
        assertEquals(listOf(5.0, 1.0), Labs.history(listOf(r, older), "A").map { it.second }); assertEquals(listOf(1.0, 1.0, 1.0), Labs.latest(listOf(older, r)).map { it.value })
    }
}
