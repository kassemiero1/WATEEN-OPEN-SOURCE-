package com.wateen.app.band

import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.Channel
import com.wateen.shared.time.Moment
import java.io.File
import java.security.GeneralSecurityException
import javax.crypto.KeyGenerator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class BandStoreTest {
    @get:Rule val temp = TemporaryFolder()
    private val folder by lazy { File(temp.root, "band") }
    private val master = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()
    private fun store() = BandStore(folder) { master }
    private val start = Moment(1_790_000_000.0)
    private fun seconds(range: IntRange) = range.map { BandRecord(start + it.toDouble(), 60 + it % 10, listOf(1000.0)) }
    private fun read(s: BandStore) = s.records(start - 90_000.0, start + 90_000.0)
    private fun recordFile() = folder.listFiles()!!.single { it.name.startsWith("records") }

    @Test fun keepsWhatWasSavedAfterARestart() {
        assertTrue(store().save(seconds(0..9)))
        assertTrue(store().save(seconds(10..19)))
        assertEquals(seconds(0..19), read(store()))
    }

    @Test fun aNightOverMidnightIsWhole() {
        val night = (0 until 9 * 3600 step 30).map { BandRecord(start + it.toDouble(), 55) }
        assertTrue(store().save(night))
        assertEquals(night.size, read(store()).size)
        assertEquals(10, store().records(start, start + 270.0).size)
    }

    @Test fun nothingReadableIsOnDisk() {
        val s = store(); s.save(seconds(0..99)); s.logRaw("SERIAL-LIKE-TEXT".toByteArray(), Channel.EVENTS, start); s.flushRaw()
        for (f in folder.listFiles()!!) assertFalse(f.name, "SERIAL-LIKE-TEXT" in f.readBytes().toString(Charsets.ISO_8859_1))
        val plain = com.wateen.shared.band.RecordCodec.encode(seconds(0..0)).toString(Charsets.ISO_8859_1)
        assertFalse(plain in recordFile().readBytes().toString(Charsets.ISO_8859_1))
    }

    @Test fun aBlockCutShortLosesOnlyItself() {
        store().save(seconds(0..9)); store().save(seconds(10..19))
        recordFile().apply { writeBytes(readBytes().dropLast(7).toByteArray()) }
        assertTrue(store().save(seconds(20..29)))
        assertEquals(seconds(0..9) + seconds(20..29), read(store()))
    }

    @Test fun damageInTheMiddleLosesOnlyThatBlock() {
        store().save(seconds(0..9)); val first = recordFile().length().toInt(); store().save(seconds(10..19))
        recordFile().apply { writeBytes(readBytes().also { it[first / 2] = (it[first / 2] + 1).toByte() }) }
        assertEquals(seconds(10..19), read(store()))
    }

    @Test fun aKeyThatCantBeOpenedNeverReplacesTheOldOne() {
        store().save(seconds(0..9)); val key = File(folder, "key.bin").readBytes()
        val broken = BandStore(folder) { throw GeneralSecurityException("keystore") }
        assertFalse(broken.save(seconds(10..19)))
        assertTrue(broken.records(start, start + 60.0).isEmpty())
        assertTrue(key.contentEquals(File(folder, "key.bin").readBytes()))
        assertEquals(seconds(0..9), read(store()))
    }

    @Test fun aLostKeyIsNotQuietlyReplaced() {
        store().save(seconds(0..9)); File(folder, "key.bin").delete()
        assertFalse(store().save(seconds(10..19)))
    }

    @Test fun eraseThenSaveAgain() {
        val s = store(); s.save(seconds(0..9)); s.eraseAll()
        assertTrue(read(s).isEmpty()); assertTrue(s.save(seconds(0..4))); assertEquals(5, read(store()).size)
    }

    @Test fun aNightSavedWithTheAverageGetsTheMiddleSkinTemperatureOnce() {
        val s = store(); val cal = com.wateen.shared.time.Cal()
        val bed = cal.startOfDay(start) + 3600.0; val hours = 5 * 3600
        fun night(from: Moment, source: String? = null) = com.wateen.shared.health.SleepNight(from, from + hours.toDouble(), emptyList(), 300.0, 1.0, 0.0, 0, emptyMap(), 50.0, 55.0, 33.0, source)
        s.save((0 until hours step 10).map { BandRecord(bed + it.toDouble(), 55, skinTemp = if (it % 1200 < 300) 30.0 else 34.0) })
        // One with its records, one whose records are gone, one from WHOOP.
        val gone = night(cal.startOfDay(start, -3) + 3600.0); val whoop = night(cal.startOfDay(start, -5) + 3600.0, "whoop")
        listOf(whoop, gone, night(bed)).forEach { s.save(it, cal) }
        s.updateSkinTemps()
        val want = listOf(whoop, gone, night(bed).copy(skinTemp = 34.0, skinTempMean = 33.0))
        assertEquals(want, s.nights())
        s.updateSkinTemps(); store().updateSkinTemps()
        assertEquals(want, store().nights())
    }
}
