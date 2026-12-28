package com.wateen.app.backup

import com.wateen.app.band.SealedList
import com.wateen.app.band.BandStore
import com.wateen.app.band.dataKey
import com.wateen.app.pages.*
import com.wateen.app.settings.Profile
import com.wateen.shared.ai.ChatSession
import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.RecordCodec
import com.wateen.shared.health.SleepNight
import com.wateen.shared.health.SleepStage
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.intake.SavedFood
import com.wateen.shared.journal.JournalEntry
import com.wateen.shared.time.Moment
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.file.Files
import java.util.Base64
import java.util.zip.*
import javax.crypto.spec.SecretKeySpec
import kotlinx.serialization.KSerializer
import org.junit.Assert.*
import org.junit.Test

class BackupTest {
    private val master = { SecretKeySpec(ByteArray(32) { 7 }, "AES") }
    private val now = Moment(1_798_000_000.0)
    private fun folder(): File = Files.createTempDirectory("b").toFile()
    private fun backup(home: File) = Backup(home, folder(), { error(it) }, master)
    private fun store(home: File) = BandStore(File(home, "band"), { error(it) }, "1", master)
    private fun <T> list(home: File, area: String, name: String, t: KSerializer<T>) = SealedList(File(File(home, area).also { it.mkdirs() }, "$name.sealed"), t, { dataKey(File(home, area), master) }, { error(it) })
    private fun zip(vararg files: Pair<String, ByteArray>) = ByteArrayOutputStream().also { o -> ZipOutputStream(o).use { z -> for ((n, b) in files) { z.putNextEntry(ZipEntry(n)); z.write(b); z.closeEntry() } } }.toByteArray()
    private fun entry(label: String) = IntakeEntry("water", 250.0, now, label, id = label)
    private fun second(i: Int) = BandRecord(now + i.toDouble(), 60 + i)

    @Test fun everythingComesBack() {
        val a = folder(); val b = folder()
        store(a).save((0..3).map(::second)); store(a).save((4..5).map(::second)); store(a).highestSeen = 188.0
        list(a, "log", "intake", IntakeEntry.serializer()).change { listOf(entry("A")) }
        list(a, "profile", "profile", Profile.serializer()).change { listOf(Profile("Sara")) }
        val file = backup(a).export("2026-12-23", "1.0", now, false, mapOf("alarm.on" to true, "ai.connected" to true, "sleep.needHours" to "7.5", "alarm.minutesOfDay" to 400))
        val names = ZipInputStream(file.inputStream()).use { z -> generateSequence { z.nextEntry }.map { it.name }.toList() }
        assertTrue(names.none { "ai/" in it || "key" in it })

        // The other phone has data of its own: replaced, but only once the app starts again.
        store(b).save(listOf(BandRecord(now - 3 * 86400.0, 50))); list(b, "log", "intake", IntakeEntry.serializer()).change { listOf(entry("old")) }; list(b, "log", "labs", IntakeEntry.serializer()).change { listOf(entry("old")) }
        assertEquals(now, backup(b).prepare(file.inputStream(), emptyMap()).at)
        assertEquals("old", list(b, "log", "intake", IntakeEntry.serializer()).read().single().label)
        var settings = emptyMap<String, Any>()
        assertEquals(now, backup(b).finish { settings = it })
        assertEquals(mapOf("alarm.on" to true, "sleep.needHours" to "7.5", "alarm.minutesOfDay" to 400), settings)
        assertEquals((0..5).map(::second), store(b).records(now - 10 * 86400.0, now + 60.0)); assertEquals(188.0, store(b).highestSeen!!, 0.0)
        assertEquals(listOf(entry("A")), list(b, "log", "intake", IntakeEntry.serializer()).read()); assertEquals("Sara", list(b, "profile", "profile", Profile.serializer()).read().single().name)
        assertFalse(File(b, "log/labs.sealed").exists()); assertNull(backup(b).finish { fail() })
    }

    @Test fun cutShortWhileMoving() {
        val a = folder(); val b = folder()
        for (n in listOf("intake", "foods2")) list(a, "log", n, IntakeEntry.serializer()).change { listOf(entry(n)) }
        val file = backup(a).export("d", "1", now, false, emptyMap()); backup(b).prepare(file.inputStream(), emptyMap())
        File(b, "restoring/log/intake.sealed").renameTo(File(b, "log/intake.sealed"))
        assertEquals(now, backup(b).finish {})
        for (n in listOf("intake", "foods2")) assertEquals(n, list(b, "log", n, IntakeEntry.serializer()).read().single().label)
    }

    @Test fun aBadFileChangesNothing() {
        val b = folder(); list(b, "log", "intake", IntakeEntry.serializer()).change { listOf(entry("old")) }
        val good = """{"version":1,"created":"2026-12-01T10:00:00Z","app":"1.0","rawIncluded":false}""".toByteArray()
        assertThrows(Backup.NotBackup::class.java) { backup(b).prepare("hello".byteInputStream(), emptyMap()) }
        assertThrows(Backup.NotBackup::class.java) { backup(b).prepare(zip("x.json" to "[]".toByteArray()).inputStream(), emptyMap()) }
        assertThrows(Backup.Newer::class.java) { backup(b).prepare(zip("manifest.json" to String(good).replace("\"version\":1", "\"version\":9").toByteArray()).inputStream(), emptyMap()) }
        assertThrows(Exception::class.java) { backup(b).prepare(zip("manifest.json" to good, "intake.json" to "[{\"kind\"".toByteArray()).inputStream(), emptyMap()) }
        // Names that point outside the folders are never used.
        backup(b).prepare(zip("manifest.json" to good, "band/../../evil.json" to "[]".toByteArray(), "ai/keys.json" to "[]".toByteArray()).inputStream(), emptyMap())
        assertFalse(File(b, "ai").exists()); File(b, "restoring.ready").delete()
        assertNull(backup(b).finish { fail() }); assertFalse(File(b, "restoring").exists())
        assertEquals("old", list(b, "log", "intake", IntakeEntry.serializer()).read().single().label)
    }

    /** The shapes Swift writes: dates since 2001, stages as numbers, a dictionary by stage as a list, and Apple's settings file. */
    @Test fun anIPhoneBackup() {
        val t = now.t - IPhone.EPOCH; val day = 1_797_973_200.0
        // {"profile.name": "Sara", "alarm.on": true, "alarm.minutesOfDay": 400, "sleep.needHours": 7.5, "sleep.wakeSchedule": {"2": 390}, "vitals.resp": {"1797973200": 15.2},
        //  "journal.habits": ["nap", "caffeine"], "activities.types": {"29966666": "padel"}, "band.benchmark": false, "cycle.starts": "1797973200", "strength.templates": <json>}
        val prefs = Base64.getDecoder().decode(PLIST)
        val file = zip("manifest.json" to """{"version":1,"created":"2026-12-01T10:00:00Z","app":"1.0","rawIncluded":false}""".toByteArray(), "settings.plist" to prefs,
            "intake.json" to """[{"kind":"caffeine","amount":95,"date":"2026-12-23T04:26:40Z","label":"Coffee","syncID":"s1"},{"kind":"water","amount":250,"date":"2026-12-23T04:26:40Z","label":"Water"}]""".toByteArray(),
            "foods.json" to """[{"name":"Latte","serving":"1 cup","kcal":190,"protein":12,"carbs":18,"fat":7,"lastUsed":"2026-12-23T04:26:40Z","uses":3}]""".toByteArray(),
            "extra/journal.json" to """[{"day":${day - IPhone.EPOCH},"answers":{"nap":{"yes":true,"time":$t}},"notes":"x"}]""".toByteArray(),
            "extra/coach-chats.json" to """[{"id":"c","started":"2026-12-23T04:26:40Z","updated":"2026-12-23T04:26:40Z","messages":[{"id":"m","role":"user","text":"Hi"},{"id":"n","role":"assistant","text":"Hello"}]}]""".toByteArray(),
            "band/nights.json" to """[{"inBed":$t,"outOfBed":${t + 60},"stages":[0,3],"minutes":[0,0.5,3,0.5],"asleepMinutes":0.5,"efficiency":0.5,"latencyMinutes":0.5,"wakeups":0,"rmssd":40.5}]""".toByteArray(),
            "band/days.json" to """[{"day":${day - IPhone.EPOCH},"strain":12,"steps":900}]""".toByteArray(),
            "band/whoop-import.json" to """{"days":[{"cycleStart":$t,"recovery":60}],"workouts":[],"journalRows":2}""".toByteArray(),
            "band/records-20261223.bin" to RecordCodec.encode((0..3).map(::second)))
        val b = folder(); backup(b).prepare(file.inputStream(), mapOf("alarm.on" to false, "alarm.minutesOfDay" to 1, "sleep.needHours" to 8.0, "sleep.wakeSchedule" to ""))
        var settings = emptyMap<String, Any>(); assertNotNull(backup(b).finish { settings = it })
        assertEquals(mapOf("alarm.on" to true, "alarm.minutesOfDay" to 400, "sleep.needHours" to "7.5", "sleep.wakeSchedule" to "2=390", "t.journal.habits" to "nap,caffeine"), settings)
        val s = store(b); val n: SleepNight = s.nights().single()
        assertEquals(now, n.inBed); assertEquals(listOf(SleepStage.AWAKE, SleepStage.REM), n.stages); assertEquals(0.5, n.minutes[SleepStage.REM]!!, 0.0); assertEquals(40.5, n.rmssd!!, 0.0); assertNull(n.restingHR)
        assertEquals(Moment(day), s.days().single().day); assertEquals(12.0, s.days().single().strain!!, 0.0); assertEquals(now, s.whoop()!!.days.single().cycleStart); assertEquals(15.2, s.breathing().single().value, 0.0)
        assertEquals((0..3).map(::second), s.records(now, now + 60.0))
        val eaten = list(b, "log", "intake", IntakeEntry.serializer()).read(); assertEquals(listOf("s1", now), listOf(eaten[0].id, eaten[0].date)); assertEquals(2, eaten.map { it.id }.distinct().size)
        assertEquals(3, list(b, "log", "foods", SavedFood.serializer()).read().single().uses)
        assertEquals(now, list(b, "log", "journal", JournalEntry.serializer()).read().single().answers["nap"]!!.time)
        assertEquals(listOf(true, false), list(b, "log", "chats", ChatSession.serializer()).read().single().messages.map { it.mine })
        assertEquals("padel", list(b, "log", "activity-names", ActivityName.serializer()).read().single().type)
        assertEquals(Moment(day), list(b, "log", "cycle", Moment.serializer()).read().single())
        assertEquals("Push", list(b, "log", "workouts", com.wateen.shared.strength.Template.serializer()).read().single().name)
        assertEquals("Sara", list(b, "profile", "profile", Profile.serializer()).read().single().name)
    }
}

private const val PLIST = "YnBsaXN0MDDbAQIDBAUGBwgJCgsMDxAREhMWFxgbHF8QEGFjdGl2aXRpZXMudHlwZXNfEBJhbGFybS5taW51dGVzT2ZEYXlYYWxhcm0ub25eYmFuZC5iZW5jaG1hcmtcY3ljbGUuc3RhcnRzXmpvdXJuYWwuaGFiaXRzXHByb2ZpbGUubmFtZV8QD3NsZWVwLm5lZWRIb3Vyc18QEnNsZWVwLndha2VTY2hlZHVsZV8QEnN0cmVuZ3RoLnRlbXBsYXRlc1t2aXRhbHMucmVzcNENDlgyOTk2NjY2NlVwYWRlbBEBkAkIWjE3OTc5NzMyMDCiFBVTbmFwWGNhZmZlaW5lVFNhcmEjQB4AAAAAAADRGRpRMhEBhk8QfFt7ImlkIjogInQiLCAibmFtZSI6ICJQdXNoIiwgImV4ZXJjaXNlcyI6IFt7ImlkIjogImUiLCAibmFtZSI6ICJCZW5jaCIsICJzZXRzIjogW3siaWQiOiAicyIsICJkb25lIjogZmFsc2UsICJyZXBzIjogMTB9XX1dfV3REh0jQC5mZmZmZmYACAAfADIARwBQAF8AbAB7AIgAmgCvAMQA0ADTANwA4gDlAOYA5wDyAPUA+QECAQcBEAETARUBGAGXAZoAAAAAAAACAQAAAAAAAAAeAAAAAAAAAAAAAAAAAAABow=="
