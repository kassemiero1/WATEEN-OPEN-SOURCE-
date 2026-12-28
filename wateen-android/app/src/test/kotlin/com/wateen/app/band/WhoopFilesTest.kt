package com.wateen.app.band

import com.wateen.app.lab.WhoopFiles
import com.wateen.shared.imports.WhoopExport
import java.io.ByteArrayOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class WhoopFilesTest {
    private val cycles = "Cycle start time,Cycle end time,Cycle timezone,Recovery score %,Day Strain\n2026-11-02 23:10:00,2026-11-03 23:00:00,UTC+03:00,61,12.4\n"
    private fun zip(vararg files: Pair<String, String>) = ByteArrayOutputStream().also { o -> ZipOutputStream(o).use { z -> for ((n, t) in files) { z.putNextEntry(ZipEntry(n)); z.write(t.toByteArray()); z.closeEntry() } } }.toByteArray()

    @Test fun readsTheZipAndTheFilesInIt() {
        val whole = zip("my_whoop_data/__MACOSX/._physiological_cycles.csv" to "junk", "my_whoop_data/physiological_cycles.csv" to cycles, "readme.txt" to "x")
        // A phone can call the ZIP anything.
        val a = WhoopFiles.read(listOf("download (3)" to { whole.inputStream() }))
        val b = WhoopFiles.read(listOf("physiological_cycles.csv" to { cycles.byteInputStream() }))
        assertEquals(1, a.days.size); assertEquals(12.4, a.days[0].strain!!, 0.0); assertEquals(a.days, b.days)
    }

    @Test fun somethingElseIsRefused() {
        assertThrows(WhoopExport.NoWhoopFiles::class.java) { WhoopFiles.read(listOf("photo.jpg" to { byteArrayOf(-1, -40, 3).inputStream() })) }
        assertThrows(WhoopExport.NoWhoopFiles::class.java) { WhoopFiles.read(listOf("a.zip" to { zip("notes.txt" to "hi").inputStream() })) }
    }
}
