package com.wateen.app.ai

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.wateen.app.band.SealedList
import com.wateen.app.design.Words
import com.wateen.app.settings.Choices
import com.wateen.shared.ai.*
import java.io.File
import java.io.IOException
import java.net.ConnectException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException
import javax.crypto.SecretKey
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable

/** Your own AI connection (AIStore.swift). The keys are sealed with one that never leaves the phone's Keystore, and are in no backup. */
class AIStore(folder: File, private val choices: Choices, log: (String) -> Unit, key: () -> SecretKey) {
    @Serializable private data class Key(val provider: String, val key: String)
    private val keys by lazy { folder.mkdirs(); SealedList(File(folder, "keys.sealed"), Key.serializer(), key, log) }
    var connected by mutableStateOf(choices.on("ai.connected")); private set
    var provider: AIProvider
        get() = choices.text("ai.provider").let { k -> AIProvider.entries.firstOrNull { it.key == k } ?: AIProvider.ANTHROPIC }
        private set(v) = choices.text("ai.provider", v.key)
    fun key(p: AIProvider) = keys.read().firstOrNull { it.provider == p.key }?.key ?: ""
    fun model(p: AIProvider) = choices.text("ai.model.${p.key}")?.ifEmpty { null } ?: p.defaultModel
    val baseURL get() = choices.text("ai.baseURL") ?: ""

    /** False when the key couldn't be saved. */
    fun connect(c: AIConfig): Boolean {
        if (!keys.change { all -> all.filter { it.provider != c.provider.key } + Key(c.provider.key, c.apiKey) }) return false
        provider = c.provider; choices.text("ai.model.${c.provider.key}", c.model); choices.text("ai.baseURL", c.baseURL.trim())
        choices.turn("ai.connected", true); connected = true
        return true
    }
    /** Another key kept the same way (the Claude connector's). */
    fun secret(name: String): String? = keys.read().firstOrNull { it.provider == name }?.key?.ifEmpty { null }
    fun keep(name: String, value: String): Boolean = keys.change { all -> all.filter { it.provider != name } + Key(name, value) }
    fun unlink() { val p = provider.key; keys.change { all -> all.filter { it.provider != p } }; choices.turn("ai.connected", false); connected = false }

    /** The connected AI, or null. Reads a file. */
    fun client(): AIClient? {
        if (!connected) return null
        val c = AIConfig(provider, key(provider), model(provider), baseURL)
        return if (c.apiKey.isEmpty() || c.model.isEmpty()) null else AIClient(c)
    }
    /** One whole answer. */
    suspend fun ask(system: String, messages: List<AIMessage>, maxTokens: Int = 8000, effort: String = "medium"): String =
        (withContext(Dispatchers.IO) { client() } ?: throw AIError.NotConfigured()).complete(system, messages, maxTokens, effort)
}

val LocalAI = staticCompositionLocalOf<AIStore> { error("no AI") }

/** The requests themselves (AIClient.swift): straight to the provider, no server of ours. */
class AIClient(private val config: AIConfig) {
    suspend fun complete(system: String, messages: List<AIMessage>, maxTokens: Int = 8000, effort: String = "medium"): String =
        withContext(Dispatchers.IO) { open(AI.request(config, system, messages, maxTokens, effort)) { AI.reply(config.provider, it.inputStream.bufferedReader().readText()) } }

    /** The answer piece by piece. */
    fun stream(system: String, messages: List<AIMessage>, maxTokens: Int = 16000, effort: String = "medium"): Flow<String> = flow {
        open(AI.request(config, system, messages, maxTokens, effort, stream = true)) { c ->
            val parser = AIStreamParser(config.provider)
            c.inputStream.bufferedReader().use { r -> while (true) { val line = r.readLine() ?: break; currentCoroutineContext().ensureActive(); parser.feed(line)?.takeIf { it.isNotEmpty() }?.let { emit(it) } } }
            parser.finish()
        }
    }.flowOn(Dispatchers.IO)

    companion object {
        suspend fun test(c: AIConfig) { AIClient(c).complete("Reply with the single word OK.", listOf(AIMessage(true, "Test")), 4000, "low") }
        suspend fun models(baseURL: String, key: String): List<AIModelInfo> = withContext(Dispatchers.IO) {
            open(AIRequest(AI.base(baseURL) + "/models", if (key.isEmpty()) emptyMap() else mapOf("Authorization" to "Bearer $key"), "")) { AIModelInfo.parseList(it.inputStream.bufferedReader().readText()) }
        }

        private suspend fun <T> open(r: AIRequest, read: suspend (HttpURLConnection) -> T): T = coroutineScope {
            val c = URL(r.url).openConnection() as HttpURLConnection
            // Stopping hangs up at once: a read that waits for the model doesn't notice it by itself.
            val hangUp = launch(Dispatchers.IO, CoroutineStart.UNDISPATCHED) { try { awaitCancellation() } finally { c.disconnect() } }
            val here = currentCoroutineContext().job
            try {
                c.connectTimeout = 30_000; c.readTimeout = 120_000; c.instanceFollowRedirects = r.body.isEmpty()
                for ((k, v) in r.headers) c.setRequestProperty(k, v)
                if (r.body.isNotEmpty()) { c.requestMethod = "POST"; c.doOutput = true; val b = r.body.encodeToByteArray(); c.setFixedLengthStreamingMode(b.size); c.outputStream.use { it.write(b) } }
                val code = c.responseCode
                if (code !in 200..299) throw AIError.Http(code, AI.errorMessage(c.errorStream?.use { s -> s.bufferedReader().readText().take(64_000) } ?: ""))
                read(c)
            } catch (e: IOException) { here.ensureActive(); throw e } finally { hangUp.cancel() }
        }
    }
}

/** What went wrong, in the app's language. */
fun aiErrorText(e: Throwable, w: Words): String = when (e) {
    is CancellationException -> ""
    is AIError.NotConfigured -> w.tr("No AI connected. Add one in Settings.")
    is AIError.BadURL -> w.tr("That address doesn't look right.")
    is AIError.Refused -> w.tr("The model declined to answer that.")
    is AIError.EmptyReply -> w.tr("The provider sent back an empty answer.")
    is AIError.RanOutOfRoom -> w.tr("The model ran out of room before it finished. Try again, or pick a faster model in Settings > AI.")
    is AIError.Http -> when {
        e.code == 401 || e.code == 403 -> w.tr("The key was rejected. Check it and try again.")
        e.code == 429 -> w.tr("The provider says you've hit a limit or are out of credit.")
        "chat/completions" in e.detail -> w.tr("That model can't chat (%lld). Pick a chat model instead, for example with Browse models.", e.code)
        else -> w.tr("The provider returned an error (%lld).", e.code) + " " + e.detail
    }
    // Without internet no address can be found either.
    is UnknownHostException, is ConnectException -> w.tr("Couldn't reach the AI provider. Check the address and your connection.")
    is SocketTimeoutException -> w.tr("The AI took too long to answer. Try again.")
    else -> w.tr("No internet connection. Connect to Wi-Fi and try again.")
}
