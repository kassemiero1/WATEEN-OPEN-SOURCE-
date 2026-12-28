package com.wateen.app.claude

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.wateen.app.ai.AIStore
import com.wateen.app.settings.Choices
import com.wateen.shared.band.Note
import com.wateen.shared.time.Moment
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.security.SecureRandom
import java.util.Base64
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json

/**
 * Your own connector (ClaudeConnector.swift): a small free server of yours (connector/ in the project) that Claude can read in any chat.
 * Off until you set it up. The key is sealed on this phone and is in no backup.
 */
class Connector(private val ai: AIStore, private val choices: Choices, private val export: () -> ClaudeExport, private val send: suspend (method: String, url: String, key: String, body: ByteArray?) -> Int = ::http) {
    class Failed(val note: Note) : Exception()

    private var typed by mutableStateOf(choices.text(SERVER) ?: "")
    /** As typed, like https://wateen.yourname.workers.dev */
    var server: String get() = typed; set(v) { typed = v; choices.text(SERVER, v) }
    val address: String? get() {
        var raw = typed.trim(); if (raw.isEmpty()) return null
        if (!raw.lowercase().startsWith("http")) raw = "https://$raw"
        raw = raw.trimEnd('/')
        return raw.takeIf { r -> runCatching { URI(r) }.getOrNull()?.let { it.scheme.equals("https", true) && !it.host.isNullOrEmpty() } == true }
    }
    var auto: Boolean get() = choices.on(AUTO, true); set(v) = choices.turn(AUTO, v)
    private var synced by mutableStateOf(choices.number(LAST))
    val lastSync: Moment? get() = synced.takeIf { it > 0 }?.let(::Moment)
    private fun synced(t: Double) { synced = t; choices.number(LAST, t) }

    /** Made on first use. Reads a file. */
    fun key(): String = ai.secret(KEY) ?: newKey()
    fun newKey(): String { val b = ByteArray(32).also(SecureRandom()::nextBytes); val k = Base64.getUrlEncoder().withoutPadding().encodeToString(b); if (!ai.keep(KEY, k)) throw IOException("not saved"); synced(0.0); return k }
    fun link(key: String) = address?.let { "$it/mcp/$key" }

    suspend fun sync(now: Moment = Moment.now()) {
        val to = address ?: throw Failed(Note("Add your server address first."))
        val (key, body) = withContext(Dispatchers.IO) { key() to json.encodeToString(ClaudeExport.Payload.serializer(), export().payload(DAYS, now)).encodeToByteArray() }
        go("PUT", to, key, body); synced(now.t)
    }
    suspend fun delete() { val to = address ?: throw Failed(Note("Add your server address first.")); go("DELETE", to, withContext(Dispatchers.IO) { key() }, null); synced(0.0) }
    private suspend fun go(method: String, to: String, key: String, body: ByteArray?) {
        val code = try { send(method, "$to/sync", key, body) } catch (e: IOException) { throw Failed(Note("Couldn't reach the server: %@", e.message ?: e.javaClass.simpleName)) }
        if (code !in 200..299) throw Failed(if (code == 401) Note("The server didn't accept the key. Check that WATEEN_KEY on Cloudflare matches the key here.") else Note("The server answered with an error (%lld). Check the setup steps.", code))
    }

    private val work = CoroutineScope(SupervisorJob() + Dispatchers.Main); private var running = false
    /** When the app is opened or left, at most every half hour. What goes wrong shows on "Sync now". */
    fun syncIfDue(now: Moment = Moment.now()) {
        if (choices.on(com.wateen.app.demo.DemoMode.KEY) || address == null || !auto || running || lastSync?.let { now.since(it) < 30 * 60 } == true) return
        running = true
        work.launch { try { sync(now) } catch (e: CancellationException) { throw e } catch (_: Exception) {} finally { running = false } }
    }

    companion object {
        const val DAYS = 90
        const val GUIDE = "https://github.com/kassemiero1/WATEEN-OPEN-SOURCE-/blob/main/connector/README.md"
        private const val SERVER = "claude.connector.server"; private const val AUTO = "claude.connector.auto"; private const val LAST = "claude.connector.lastSync"; private const val KEY = "claude-connector"
        private val json = Json { encodeDefaults = true; explicitNulls = false }

        private suspend fun http(method: String, url: String, key: String, body: ByteArray?): Int = withContext(Dispatchers.IO) {
            val c = URL(url).openConnection() as HttpURLConnection
            try {
                // A redirect would carry the key to another place.
                c.requestMethod = method; c.connectTimeout = 30_000; c.readTimeout = 30_000; c.instanceFollowRedirects = false; c.setRequestProperty("Authorization", "Bearer $key")
                if (body != null) { c.doOutput = true; c.setRequestProperty("Content-Type", "application/json"); c.setFixedLengthStreamingMode(body.size); c.outputStream.use { it.write(body) } }
                c.responseCode
            } finally { c.disconnect() }
        }
    }
}
val LocalConnector = staticCompositionLocalOf<Connector> { error("no connector") }
