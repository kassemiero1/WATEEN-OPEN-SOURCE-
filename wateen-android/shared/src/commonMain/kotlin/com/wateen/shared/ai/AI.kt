package com.wateen.shared.ai

import com.wateen.shared.time.rounded
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import kotlin.io.encoding.Base64

// AIClient.swift and AIModels.swift without the network: what is sent, and how the answers are read.
// The person pastes their own key and requests go straight from the phone to the provider.

enum class AIProvider(val key: String, val title: String, val company: String, val keyURL: String?, val keyHint: String, val models: List<String>) {
    ANTHROPIC("anthropic", "Claude", "Anthropic", "https://console.anthropic.com/settings/keys", "sk-ant-…", listOf("claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5")),
    OPENAI("openAI", "ChatGPT", "OpenAI", "https://platform.openai.com/api-keys", "sk-…", listOf("gpt-5", "gpt-5-mini")),
    GEMINI("gemini", "Gemini", "Google", "https://aistudio.google.com/app/apikey", "AIza…", listOf("gemini-2.5-pro", "gemini-2.5-flash")),
    /** OpenRouter, Groq, a local server... */
    COMPATIBLE("compatible", "Other", "OpenAI-compatible API", null, "API key", emptyList());
    val defaultModel get() = models.firstOrNull() ?: ""
}

/** [baseURL] only for [AIProvider.COMPATIBLE]. */
data class AIConfig(val provider: AIProvider, val apiKey: String, val model: String, val baseURL: String = "") {
    /** The key never shows in a log. */
    override fun toString() = "AIConfig(${provider.key}, $model)"
}

/** [image]: JPEG bytes, yours only. */
@Serializable
class AIMessage(val mine: Boolean, val text: String, val image: ByteArray? = null)

sealed class AIError : Exception() {
    class NotConfigured : AIError()
    class BadURL : AIError()
    class Http(val code: Int, val detail: String) : AIError()
    class Refused : AIError()
    class EmptyReply : AIError()
    /** The model used its whole allowance (thinking included) before writing an answer. */
    class RanOutOfRoom : AIError()
}

class AIRequest(val url: String, val headers: Map<String, String>, val body: String)

private fun JsonElement?.obj() = this as? JsonObject
private fun JsonElement?.list() = (this as? JsonArray).orEmpty()
private fun JsonElement?.text() = (this as? JsonPrimitive)?.takeIf { it.isString }?.content
private fun parse(s: String) = runCatching { Json.parseToJsonElement(s) as? JsonObject }.getOrNull()

object AI {
    fun request(config: AIConfig, system: String, messages: List<AIMessage>, maxTokens: Int, effort: String = "medium", stream: Boolean = false): AIRequest {
        val headers = mutableMapOf("content-type" to "application/json")
        fun role(m: AIMessage) = if (m.mine) "user" else "assistant"
        val url: String
        val body = when (config.provider) {
            AIProvider.ANTHROPIC -> {
                url = "https://api.anthropic.com/v1/messages"
                headers += mapOf("x-api-key" to config.apiKey, "anthropic-version" to "2026-10-21", "anthropic-beta" to "server-side-fallback-2026-07-01")
                buildJsonObject {
                    put("model", config.model); put("max_tokens", maxTokens); put("system", system); put("fallbacks", "default")
                    putJsonObject("output_config") { put("effort", effort) }
                    putJsonArray("messages") { for (m in messages) addJsonObject {
                        put("role", role(m))
                        putJsonArray("content") {
                            m.image?.let { i -> addJsonObject { put("type", "image"); putJsonObject("source") { put("type", "base64"); put("media_type", "image/jpeg"); put("data", Base64.encode(i)) } } }
                            addJsonObject { put("type", "text"); put("text", m.text) }
                        }
                    } }
                    if (stream) put("stream", true)
                }
            }
            AIProvider.OPENAI, AIProvider.COMPATIBLE -> {
                url = (if (config.provider == AIProvider.OPENAI) "https://api.openai.com/v1" else base(config.baseURL)) + "/chat/completions"
                headers["Authorization"] = "Bearer ${config.apiKey}"
                buildJsonObject {
                    put("model", config.model)
                    putJsonArray("messages") {
                        addJsonObject { put("role", "system"); put("content", system) }
                        for (m in messages) addJsonObject {
                            put("role", role(m))
                            val i = m.image
                            if (i == null) put("content", m.text) else putJsonArray("content") {
                                addJsonObject { put("type", "text"); put("text", m.text) }
                                addJsonObject { put("type", "image_url"); putJsonObject("image_url") { put("url", "data:image/jpeg;base64," + Base64.encode(i)) } }
                            }
                        }
                    }
                    put(if (config.provider == AIProvider.OPENAI) "max_completion_tokens" else "max_tokens", maxTokens)
                    if (stream) put("stream", true)
                }
            }
            AIProvider.GEMINI -> {
                url = "https://generativelanguage.googleapis.com/v1beta/models/${pathSafe(config.model)}:" + if (stream) "streamGenerateContent?alt=sse" else "generateContent"
                headers["x-goog-api-key"] = config.apiKey
                buildJsonObject {
                    putJsonObject("systemInstruction") { putJsonArray("parts") { addJsonObject { put("text", system) } } }
                    putJsonArray("contents") { for (m in messages) addJsonObject {
                        put("role", if (m.mine) "user" else "model")
                        putJsonArray("parts") {
                            m.image?.let { i -> addJsonObject { putJsonObject("inline_data") { put("mime_type", "image/jpeg"); put("data", Base64.encode(i)) } } }
                            addJsonObject { put("text", m.text) }
                        }
                    } }
                    putJsonObject("generationConfig") { put("maxOutputTokens", maxTokens) }
                }
            }
        }
        return AIRequest(url, headers, body.toString())
    }

    fun base(address: String): String = address.trim('/', ' ').also { if (!Regex("https?://\\S+").matches(it)) throw AIError.BadURL() }
    private fun pathSafe(s: String) = s.encodeToByteArray().joinToString("") { b -> val c = b.toInt().and(0xFF).toChar(); if (c.code < 128 && (c.isLetterOrDigit() || c in "-._~/:@!$&'()*+,;=")) "$c" else "%" + b.toInt().and(0xFF).toString(16).uppercase().padStart(2, '0') }

    fun reply(provider: AIProvider, data: String): String {
        val root = parse(data) ?: throw AIError.EmptyReply()
        val (text, stop) = when (provider) {
            AIProvider.ANTHROPIC -> root["content"].list().mapNotNull { it.obj() }.filter { it["type"].text() == "text" }.mapNotNull { it["text"].text() }.joinToString("") to root["stop_reason"].text()
            AIProvider.OPENAI, AIProvider.COMPATIBLE -> root["choices"].list().firstOrNull().obj().let { it?.get("message").obj()?.get("content").text() to it?.get("finish_reason").text() }
            AIProvider.GEMINI -> root["candidates"].list().firstOrNull().obj().let { c -> c?.get("content").obj()?.get("parts").list().mapNotNull { it.obj()?.get("text").text() }.joinToString("") to c?.get("finishReason").text() }
        }
        if (provider == AIProvider.ANTHROPIC && stop == "refusal") throw AIError.Refused()
        if (text.isNullOrBlank()) throw if (stop in cutOff) AIError.RanOutOfRoom() else AIError.EmptyReply()
        return text
    }

    fun errorMessage(data: String): String = parse(data)?.get("error").obj()?.get("message").text() ?: ""
}
private val cutOff = setOf("max_tokens", "length", "MAX_TOKENS")

/** Reads a provider's server-sent events line by line and gives back the text in them. */
class AIStreamParser(private val provider: AIProvider) {
    var text = ""; private set
    private var stop: String? = null

    /** The new text this line carries, if any. */
    fun feed(line: String): String? {
        val l = line.trim()
        if (!l.startsWith("data:")) return null
        val root = parse(l.drop(5).trim()) ?: return null
        root["error"].obj()?.let { throw AIError.Http((it["code"] as? JsonPrimitive)?.intOrNull ?: 0, it["message"].text() ?: "") }
        val piece = when (provider) {
            AIProvider.ANTHROPIC -> {
                val delta = root["delta"].obj()
                when (root["type"].text()) {
                    "content_block_delta" -> if (delta?.get("type").text() == "text_delta") delta?.get("text").text() else null
                    "message_delta" -> { delta?.get("stop_reason").text()?.let { stop = it }; null }
                    else -> null
                }
            }
            AIProvider.OPENAI, AIProvider.COMPATIBLE -> root["choices"].list().firstOrNull().obj().let { c -> c?.get("finish_reason").text()?.let { stop = it }; c?.get("delta").obj()?.get("content").text() }
            AIProvider.GEMINI -> root["candidates"].list().firstOrNull().obj().let { c ->
                c?.get("finishReason").text()?.let { stop = it }
                // Thought summaries are marked; only the answer is shown.
                c?.get("content").obj()?.get("parts").list().mapNotNull { it.obj() }.filter { (it["thought"] as? JsonPrimitive)?.booleanOrNull != true }.mapNotNull { it["text"].text() }.joinToString("")
            }
        }
        if (piece != null) text += piece
        return piece
    }

    /** The stream ended: throws when nothing usable came. */
    fun finish() {
        if (stop == "refusal" && text.isEmpty()) throw AIError.Refused()
        if (text.isBlank()) throw if (stop in cutOff) AIError.RanOutOfRoom() else AIError.EmptyReply()
    }
}

/** One model of an OpenAI-compatible list. */
data class AIModelInfo(val id: String, val name: String, val free: Boolean, val images: Boolean) {
    /** Families known to write Arabic well (a rule of thumb, not a test). */
    val goodAtArabic: Boolean get() = id.lowercase().let { s -> arabic.any { it in s } }
    companion object {
        private val arabic = listOf("anthropic/", "openai/", "google/gemini", "google/gemma-3", "qwen/qwen3", "qwen/qwen-2.5-72", "deepseek/", "meta-llama/llama-4", "meta-llama/llama-3.3", "mistralai/mistral-large", "mistralai/mistral-medium", "mistralai/mistral-saba", "cohere/command-a", "cohere/command-r", "jais", "allam", "fanar")
        private val excluded = listOf("decision", "decider", "embed", "rerank", "moderation", "guard", "tts", "voice", "whisper", "transcri", "speech", "audio", "image-gen", "dall-e", "imagen", "flux", "stable-diffusion")
        /** Only models that answer in a chat. */
        fun isChat(id: String, name: String) = "$id $name".lowercase().let { t -> excluded.none { it in t } }
        fun parseList(data: String): List<AIModelInfo> = parse(data)?.get("data").list().mapNotNull { e ->
            val m = e.obj() ?: return@mapNotNull null; val id = m["id"].text() ?: return@mapNotNull null
            val pricing = m["pricing"].obj(); fun zero(k: String) = pricing?.get(k).text()?.toDoubleOrNull() == 0.0
            val shape = m["architecture"].obj(); fun kinds(k: String) = (shape?.get(k) as? JsonArray)?.mapNotNull { it.text() }
            val name = m["name"].text()
            if ("text" !in (kinds("output_modalities") ?: listOf("text")) || !isChat(id, name ?: "")) return@mapNotNull null
            AIModelInfo(id, name ?: id, id.endsWith(":free") || (zero("prompt") && zero("completion")), "image" in kinds("input_modalities").orEmpty())
        }.sortedBy { it.name.lowercase() }
    }
}

/** Calories and macros of a meal, from words or a photo. */
data class MealEstimate(val name: String, val kcal: Double, val protein: Double, val carbs: Double, val fat: Double, val note: String?) {
    companion object {
        val INSTRUCTIONS = """
            You estimate the nutrition of a meal for a food log. Besides common foods, expect Saudi, Gulf and Arabic dishes and Arabic names, and typical local portion sizes. Use metric units.
            Reply with ONLY one JSON object, no other text, in this shape:
            {"name": "short English name of the whole meal", "kcal": number, "protein": grams, "carbs": grams, "fat": grams, "note": "one short sentence on what you assumed, e.g. portion size"}
            Totals are for everything described or shown. If it isn't food, use kcal 0 and say so in note.
        """.trimIndent()

        fun parse(reply: String): MealEstimate? {
            val o = jsonIn(reply) ?: return null
            // First number only: "450-600" is 450, not 450600.
            fun num(k: String) = (o[k] as? JsonPrimitive)?.let { p -> p.doubleOrNull ?: Regex("[0-9]+(\\.[0-9]+)?").find(p.content)?.value?.toDoubleOrNull() }?.rounded() ?: 0.0
            return MealEstimate(o["name"].text() ?: "Meal", num("kcal"), num("protein"), num("carbs"), num("fat"), o["note"].text())
        }
    }
}

/** The first {...} in a model's reply. */
fun jsonIn(reply: String): JsonObject? {
    val a = reply.indexOf('{'); val b = reply.lastIndexOf('}')
    return if (a < 0 || b <= a) null else parse(reply.substring(a, b + 1))
}
/** ١٢٣ and ۱۲۳ to 123. */
fun latinDigits(s: String) = s.map { c -> when (c) { in '٠'..'٩' -> '0' + (c - '٠'); in '۰'..'۹' -> '0' + (c - '۰'); '٫' -> '.'; else -> c } }.joinToString("")
