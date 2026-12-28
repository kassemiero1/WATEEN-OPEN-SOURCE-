package com.wateen.app.band

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.channels.FileChannel
import java.nio.file.StandardOpenOption
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray

private const val NONCE = 12
private const val TAG = 16

/** AES-256-GCM: a fresh nonce, then the ciphertext and its tag. [label] must be the same to open it. */
private fun seal(key: SecretKey, plain: ByteArray, label: ByteArray = ByteArray(0)): ByteArray {
    val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key); updateAAD(label) }
    return c.iv + c.doFinal(plain)
}

private fun open(key: SecretKey, sealed: ByteArray, label: ByteArray = ByteArray(0)): ByteArray =
    Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG * 8, sealed, 0, NONCE)); updateAAD(label) }
        .doFinal(sealed, NONCE, sealed.size - NONCE)

private fun syncFolder(dir: File) { FileChannel.open(dir.toPath(), StandardOpenOption.READ).use { it.force(true) } }

/** A key that never leaves the phone's Keystore. */
fun keystoreKey(): SecretKey {
    val alias = "wateen.data"
    (KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.getKey(alias, null) as? SecretKey)?.let { return it }
    return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
        init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
    }.generateKey()
}

/**
 * The key the files are written with, itself locked by [master]. An existing key is never replaced: if it
 * can't be opened this throws, nothing is saved, and the band keeps its data.
 */
fun dataKey(folder: File, master: () -> SecretKey): SecretKey {
    val file = File(folder, "key.bin")
    if (file.exists()) return SecretKeySpec(open(master(), file.readBytes()), "AES")
    if (folder.listFiles().orEmpty().any { it.name.endsWith(".sealed") }) throw IOException("The key is missing but saved data exists")
    val raw = ByteArray(32).also { SecureRandom().nextBytes(it) }
    val temp = File(folder, "key.tmp")
    FileOutputStream(temp).use { it.write(seal(master(), raw)); it.fd.sync() }
    if (!temp.renameTo(file)) throw IOException("The key couldn't be saved")
    syncFolder(folder)
    return SecretKeySpec(raw, "AES")
}

/**
 * An append-only file of sealed blocks: marker, length, then nonce + ciphertext + tag. A block cut short by a
 * crash or a full phone is skipped when reading, and nothing already written is ever changed.
 */
class SealedFile(private val file: File, private val key: SecretKey, name: String = file.name) {
    private val label = name.toByteArray()

    /** Returns only once the bytes are on disk; throws if they aren't. */
    fun append(plain: ByteArray) {
        val body = seal(key, plain, label)
        val isNew = !file.exists()
        FileOutputStream(file, true).use {
            it.write(ByteBuffer.allocate(MARK.size + 4 + body.size).put(MARK).putInt(body.size).put(body).array())
            it.fd.sync()
        }
        if (isNew) syncFolder(file.parentFile!!)
    }

    fun blocks(): List<ByteArray> {
        if (!file.exists()) return emptyList()
        val d = file.readBytes()
        val out = mutableListOf<ByteArray>()
        var at = 0
        while (at + MARK.size + 4 <= d.size) {
            val size = if (MARK.indices.all { d[at + it] == MARK[it] }) ByteBuffer.wrap(d, at + MARK.size, 4).int else 0
            val start = at + MARK.size + 4
            val plain = if (size < NONCE + TAG || size > d.size - start) null
                else try { open(key, d.copyOfRange(start, start + size), label) } catch (_: java.security.GeneralSecurityException) { null }
            if (plain == null) at += 1 else { out += plain; at = start + size }
        }
        return out
    }

    private companion object { val MARK = byteArrayOf(0x57, 0x54, 0x4E, 0x31) }   // "WTN1"
}

/**
 * A list saved whole (nights, days), replaced in one step so a crash leaves the old or the new one, never half.
 * As on the iPhone (SavedList.swift): a file that can't be opened now is never saved over, and a damaged one is
 * first copied aside, with the entries that still read kept.
 */
class SealedList<T>(private val file: File, private val type: KSerializer<T>, private val key: () -> SecretKey, private val log: (String) -> Unit) {
    private var known: List<T>? = null

    /** null when the file can't be opened now. */
    @Synchronized private fun load(): List<T>? {
        known?.let { return it }
        if (!file.exists()) return emptyList()
        val blocks = try { SealedFile(file, key()).blocks() } catch (e: Exception) { log("${file.name} can't be opened now: ${e.javaClass.simpleName}"); return null }
        val entries = blocks.singleOrNull()?.let { runCatching { Json.parseToJsonElement(it.decodeToString()).jsonArray }.getOrNull() }
        val items = entries.orEmpty().mapNotNull { runCatching { Json.decodeFromJsonElement(type, it) }.getOrNull() }
        if (entries == null || items.size < entries.size) {
            val copy = File(file.parentFile, "${file.name.removeSuffix(".sealed")}.damaged-${System.currentTimeMillis()}.sealed")
            try { file.copyTo(copy) } catch (e: IOException) { log("${file.name} is damaged and couldn't be copied aside"); return null }
            log("${file.name} is damaged, copied aside, ${items.size} entries kept")
        }
        return items.also { known = it }
    }

    fun read(): List<T> = load().orEmpty()

    /** [edit] returns the new list, or null to save nothing. True when it was saved or needed no saving. */
    @Synchronized fun change(edit: (List<T>) -> List<T>?): Boolean {
        val now = load() ?: return false
        val after = edit(now) ?: return true
        if (after == now) return true
        val temp = File(file.parentFile, file.name + ".tmp")
        return try {
            temp.delete()
            SealedFile(temp, key(), file.name).append(Json.encodeToString(ListSerializer(type), after).encodeToByteArray())
            if (!temp.renameTo(file)) throw IOException("rename")
            syncFolder(file.parentFile!!)
            known = after
            true
        } catch (e: Exception) { log("${file.name} couldn't be saved: ${e.javaClass.simpleName}"); false }
    }

    /** After the files were erased. */
    @Synchronized fun forget() { known = null }
}
