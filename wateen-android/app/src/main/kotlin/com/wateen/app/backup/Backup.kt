package com.wateen.app.backup

import com.wateen.app.band.SealedFile
import com.wateen.app.band.dataKey
import com.wateen.app.band.keystoreKey
import com.wateen.shared.time.Moment
import java.io.*
import java.time.Instant
import java.util.zip.*
import javax.crypto.SecretKey
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*

/**
 * One file with everything (Backup.swift): what you logged, the band's data, imports and settings. AI keys stay in the phone's
 * Keystore and aren't in it. An iPhone backup can be restored here too; the iPhone turns this phone's away (version 2) without
 * changing anything.
 *
 * Restoring first reads and seals the whole backup beside the old data. Only when all of it is saved is it marked ready, and the
 * app starts again and moves it into place before anything else is opened, so a full phone or a crash can't leave half of each.
 */
class Backup(private val home: File, private val cache: File, private val log: (String) -> Unit = {}, private val master: () -> SecretKey = ::keystoreKey) {
    @Serializable data class Manifest(val version: Int, val created: String, val app: String = "", val rawIncluded: Boolean = false, val platform: String = "iphone") { val at get() = Moment(Instant.parse(created).epochSecond.toDouble()) }
    @Serializable private data class Ready(val files: List<String>, val created: Double)
    class NotBackup : Exception()
    class Newer : Exception()
    class Unreadable : Exception()

    private val staged = File(home, "restoring")
    private val ready = File(home, "restoring.ready")
    private fun key(area: String) = dataKey(File(home, area).also { it.mkdirs() }, master)
    private fun lists(area: String) = File(home, area).listFiles().orEmpty().filter { f -> f.name.endsWith(".sealed") && DAILY.none(f.name::startsWith) && COPIES.none(f.name::startsWith) && ".damaged-" !in f.name }.sortedBy { it.name }

    /** Throws rather than leave something out. [settings]: name to value. */
    fun export(day: String, version: String, now: Moment, raw: Boolean, settings: Map<String, Any?>): File {
        val out = File(File(cache, "shared").also { it.mkdirs() }, "Wateen-backup-$day.zip"); val temp = File(out.path + ".tmp")
        try {
            ZipOutputStream(temp.outputStream().buffered()).use { z ->
                fun put(name: String, bytes: ByteArray) { z.putNextEntry(ZipEntry(name)); z.write(bytes); z.closeEntry() }
                put("manifest.json", Json.encodeToString(Manifest.serializer(), Manifest(2, Instant.ofEpochSecond(now.t.toLong()).toString(), version, raw, "android")).toByteArray())
                for (area in AREAS) { if (!File(home, "$area/key.bin").exists()) continue; val k = key(area)
                    for (f in lists(area)) put("$area/${f.name.removeSuffix(".sealed")}.json", SealedFile(f, k).blocks().singleOrNull() ?: throw Unreadable())
                    if (area == "band") for (f in File(home, area).listFiles().orEmpty().filter { it.name.endsWith(".sealed") && (it.name.startsWith("records-") || raw && it.name.startsWith("raw-")) }.sortedBy { it.name }) {
                        val blocks = SealedFile(f, k).blocks(); if (blocks.isEmpty() && f.length() > 0) throw Unreadable()
                        z.putNextEntry(ZipEntry("band/${f.name.removeSuffix(".sealed")}.bin")); blocks.forEach(z::write); z.closeEntry()
                    }
                }
                put("settings.json", JsonObject(settings.filterKeys { !IPhone.deviceOnly(it) }.mapNotNull { (k, v) -> when (v) { is Boolean -> k to JsonPrimitive(v); is Number -> k to JsonPrimitive(v); is String -> k to JsonPrimitive(v); else -> null } }.toMap()).toString().toByteArray())
            }
            if (!temp.renameTo(out)) throw IOException("rename")
        } finally { temp.delete() }
        return out
    }

    /** Reads a backup and gets it ready beside the old data, which stays as it is until [finish]. [types]: this app's settings with their starting values. */
    fun prepare(from: InputStream, types: Map<String, Any>): Manifest {
        ready.delete(); staged.deleteRecursively()
        try {
            val small = HashMap<String, ByteArray>(); val keys = HashMap<String, SecretKey>()
            fun seal(name: String, bytes: ByteArray) {
                val (area, leaf) = name.split('/'); val f = File(staged, "$area/$leaf.sealed"); f.parentFile!!.mkdirs()
                SealedFile(f, keys.getOrPut(area) { key(area) }).append(bytes)
            }
            var room = 300_000_000L; var any = false
            ZipInputStream(from.buffered()).use { z ->
                while (true) {
                    val e = z.nextEntry ?: break; any = true
                    if (e.isDirectory) continue
                    val day = daily.matchEntire(e.name)
                    if (day != null) {
                        // A day's seconds are one block; raw frames can be cut anywhere.
                        val name = "band/${day.groupValues[1]}-${day.groupValues[2]}"
                        if (day.groupValues[1] == "records") read(z, 300_000_000L).let { if (it.isNotEmpty()) seal(name, it) }
                        else while (true) { val part = read(z, 4_000_000L, cut = true); if (part.isEmpty()) break; seal(name, part) }
                    } else if (known.matches(e.name)) read(z, room).let { room -= it.size; small[e.name] = it }
                }
            }
            val manifest = small["manifest.json"]?.let { runCatching { json.decodeFromString(Manifest.serializer(), it.decodeToString()).also { m -> m.at } }.getOrNull() }
            if (!any || manifest == null) throw NotBackup()
            if (manifest.version > 2) throw Newer()
            val settings: Map<String, JsonPrimitive>
            if (manifest.platform == "android") {
                for ((name, b) in small) list.matchEntire(name)?.let { m -> Json.parseToJsonElement(b.decodeToString()).jsonArray; seal("${m.groupValues[1]}/${m.groupValues[2]}", b) }
                settings = small["settings.json"]?.let { Json.parseToJsonElement(it.decodeToString()).jsonObject.mapValues { (_, v) -> v.jsonPrimitive } }.orEmpty()
            } else {
                val phone = IPhone(small)
                for ((name, v) in phone.lists()) seal(name, v.toString().toByteArray())
                settings = phone.settings(types).mapValues { (_, v) -> when (v) { is Boolean -> JsonPrimitive(v); is Number -> JsonPrimitive(v); else -> JsonPrimitive("$v") } }
            }
            staged.mkdirs(); File(staged, SETTINGS).writeText(JsonObject(settings.filterKeys { !IPhone.deviceOnly(it) }).toString())
            val files = AREAS.flatMap { a -> File(staged, a).listFiles().orEmpty().map { "$a/${it.name}" } }
            val temp = File(ready.path + ".tmp")
            FileOutputStream(temp).use { it.write(Json.encodeToString(Ready.serializer(), Ready(files, manifest.at.t)).toByteArray()); it.fd.sync() }
            if (!temp.renameTo(ready)) throw IOException("rename")
            return manifest
        } catch (e: Exception) { ready.delete(); staged.deleteRecursively(); throw e }
    }

    /** At the app's start, before any file is opened. Safe to run again after being cut short. Returns when the restored backup was made. */
    fun finish(settings: (Map<String, Any>) -> Unit): Moment? {
        if (!ready.exists()) { if (staged.exists()) staged.deleteRecursively(); return null }
        return try {
            val r = Json.decodeFromString(Ready.serializer(), ready.readText()); val new = r.files.toSet()
            // Raw frames that aren't in the backup, and copies of damaged files, stay.
            for (area in AREAS) for (f in File(home, area).listFiles().orEmpty()) if (f.name.endsWith(".sealed") && "$area/${f.name}" !in new && !f.name.startsWith("raw-") && ".damaged-" !in f.name) f.delete()
            for (name in r.files) { val from = File(staged, name); if (from.exists() && !from.renameTo(File(home, name))) throw IOException("$name couldn't be moved") }
            File(staged, SETTINGS).takeIf { it.exists() }?.let { f -> settings(Json.parseToJsonElement(f.readText()).jsonObject.mapValues { (_, v) -> v.jsonPrimitive.let { p -> if (p.isString) p.content else p.booleanOrNull ?: p.intOrNull ?: p.double } }) }
            ready.delete(); staged.deleteRecursively()
            Moment(r.created)
        } catch (e: Exception) { log("the restore couldn't be finished: ${e.javaClass.simpleName}"); null }
    }

    private fun read(from: InputStream, most: Long, cut: Boolean = false): ByteArray {
        val out = ByteArrayOutputStream(); val part = ByteArray(1 shl 16)
        while (true) { val n = from.read(part, 0, if (cut) minOf(part.size.toLong(), most - out.size()).toInt() else part.size); if (n <= 0) break; out.write(part, 0, n); if (out.size() > most) throw IOException("too big"); if (cut && out.size() >= most) break }
        return out.toByteArray()
    }

    private companion object {
        /** Not "ai": that's where the keys are. */
        val AREAS = listOf("band", "log", "profile")
        val DAILY = listOf("records-", "raw-")
        /** Worked out again after a restore. */
        val COPIES = listOf("last-today", "last-naps")
        const val SETTINGS = "settings.json"
        val json = Json { ignoreUnknownKeys = true }
        val daily = Regex("band/(records|raw)-(\\d{8})\\.bin")
        val list = Regex("(band|log|profile)/([a-z0-9-]+)\\.json")
        val known = Regex("(manifest|intake|foods|settings)\\.(json|plist)|(band|log|profile|extra)/[a-z0-9-]+\\.json")
    }
}
