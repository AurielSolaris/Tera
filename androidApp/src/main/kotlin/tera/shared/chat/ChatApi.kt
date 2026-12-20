package tera.chat

import com.google.gson.JsonArray
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import java.net.HttpURLConnection
import java.net.URI
import java.util.UUID

enum class ApiMode(val label: String, val route: String) {
    Responses("OpenAI Responses", "/v1/responses"),
    Completions("OpenAI Chat Completions", "/v1/chat/completions"),
    Claude("Anthropic Messages", "/v1/messages"),
}

data class ChatProvider(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val mode: ApiMode,
    val host: String,
    val path: String,
    val catalog: String? = null,
) {
    fun endpoint(route: String = path): URI {
        val base = URI(host)
        require(base.scheme == "https" && base.host != null && base.userInfo == null &&
            base.rawPath.orEmpty() in listOf("", "/") && base.rawQuery == null && base.rawFragment == null) {
            "Enter an HTTPS host without a path, for example https://api.example.com."
        }
        val target = URI(route)
        require(route.startsWith("/") && !route.startsWith("//") && !target.isAbsolute &&
            target.rawAuthority == null && target.rawQuery == null && target.rawFragment == null &&
            target.normalize() == target) { "Enter an API path starting with /." }
        return URI(base.toString().trimEnd('/') + route)
    }

    fun modelRoute(): String = catalog ?: path.substringBeforeLast('/').let { parent ->
        val prefix = if (mode == ApiMode.Completions && parent.endsWith("/chat")) {
            parent.removeSuffix("/chat")
        } else parent
        "$prefix/models"
    }
}

internal val defaultProviders = listOf(
    ChatProvider("openai", "OpenAI", ApiMode.Responses, "https://api.openai.com", "/v1/responses"),
    ChatProvider("claude", "Claude", ApiMode.Claude, "https://api.anthropic.com", "/v1/messages"),
    ChatProvider("deepseek", "DeepSeek", ApiMode.Completions, "https://api.deepseek.com", "/chat/completions", "/models"),
    ChatProvider("kimi", "Kimi", ApiMode.Completions, "https://api.moonshot.ai", "/v1/chat/completions"),
    ChatProvider("qwen", "Qwen", ApiMode.Completions, "https://dashscope-us.aliyuncs.com", "/compatible-mode/v1/chat/completions", "/api/v1/models"),
    ChatProvider("mistral", "Mistral", ApiMode.Completions, "https://api.mistral.ai", "/v1/chat/completions"),
    ChatProvider("siliconflow", "SiliconFlow", ApiMode.Completions, "https://api.siliconflow.com", "/v1/chat/completions"),
)

interface ChatSecrets {
    fun load(id: String): String?
    fun save(id: String, key: String?)
}

internal data class AiReply(val text: String, val tokens: Int)
internal data class ChatTurn(val role: String, val content: String)

internal object ChatApi {
    fun models(provider: ChatProvider, key: String): List<String> {
        val ids = mutableSetOf<String>()
        val endpoint = provider.endpoint(provider.modelRoute())
        var query = if (provider.id == "qwen") "?page_no=1&page_size=100&provider=qwen&capabilities=TG" else ""
        do {
            val result = request(provider, URI(endpoint.toString() + query), key)
            val catalog = result.get("output")?.takeIf { it.isJsonObject }?.asJsonObject ?: result
            val entries = catalog.items("data").ifEmpty { catalog.items("models") }
            val newIds = entries.mapNotNull { it.string("id") ?: it.string("model") }
            val added = ids.addAll(newIds)
            val cursor = result.string("last_id")
            val page = catalog.string("page_no")?.toIntOrNull() ?: 1
            val size = catalog.string("page_size")?.toIntOrNull() ?: 100
            val total = catalog.string("total")?.toIntOrNull() ?: 0
            query = when {
                !added -> ""
                provider.mode == ApiMode.Claude && result.string("has_more") == "true" && cursor != null ->
                    "?after_id=" + java.net.URLEncoder.encode(cursor, "UTF-8")
                provider.id == "qwen" && size > 0 && page < 100 && page * size < total ->
                    "?page_no=${page + 1}&page_size=$size&provider=qwen&capabilities=TG"
                else -> ""
            }
        } while (query.isNotEmpty())
        return ids.sorted()
    }

    fun reply(
        provider: ChatProvider,
        key: String,
        model: String,
        prompt: String,
        turns: List<ChatTurn>,
        maxTokens: Int,
        temperature: Double?,
        stream: ChatStream? = null,
        onText: (String) -> Unit = {},
    ): AiReply {
        val messages = JsonArray().apply {
            if (provider.mode == ApiMode.Completions) add(message("system", prompt))
            turns.forEach { add(message(it.role, it.content)) }
        }
        val payload = JsonObject().apply {
            addProperty("model", model)
            when (provider.mode) {
                ApiMode.Responses -> {
                    addProperty("instructions", prompt)
                    add("input", messages)
                    addProperty("max_output_tokens", maxTokens)
                    addProperty("store", false)
                }
                ApiMode.Completions -> {
                    add("messages", messages)
                    addProperty("max_tokens", maxTokens)
                    temperature?.let { addProperty("temperature", it) }
                }
                ApiMode.Claude -> {
                    addProperty("system", prompt)
                    add("messages", messages)
                    addProperty("max_tokens", maxTokens)
                }
            }
        }
        if (stream != null) {
            payload.addProperty("stream", true)
            return exchange(provider, provider.endpoint(), key, payload, stream) { connection ->
                if (connection.contentType.orEmpty().startsWith("text/event-stream", ignoreCase = true)) {
                    connection.inputStream.bufferedReader(Charsets.UTF_8).use { readStream(it, provider.mode, onText) }
                } else {
                    parseReply(provider.mode, readJson(connection)).also { onText(it.text) }
                }
            }
        }
        return parseReply(provider.mode, request(provider, provider.endpoint(), key, payload))
    }

    private fun parseReply(mode: ApiMode, result: JsonObject): AiReply {
        val body = when (mode) {
            ApiMode.Responses -> result.string("output_text") ?: result.items("output")
                .filter { it.string("type") == "message" }.flatMap { it.items("content") }
                .mapNotNull { it.string("text") ?: it.string("refusal") }.joinToString("\n")
            ApiMode.Completions -> result.items("choices").firstOrNull()?.getAsJsonObject("message")
                ?.let { it.string("content") ?: it.string("refusal") }.orEmpty()
            ApiMode.Claude -> result.items("content").filter { it.string("type") == "text" }
                .mapNotNull { it.string("text") }.joinToString("\n")
        }.trim()
        check(body.isNotEmpty()) { "The model returned no text. Try another model or increase the response limit." }
        return AiReply(body, usage(result.getAsJsonObject("usage")))
    }

    internal fun readStream(reader: java.io.BufferedReader, mode: ApiMode, onText: (String) -> Unit): AiReply {
        val text = StringBuilder()
        val data = StringBuilder()
        var tokens = 0
        var inputTokens = 0
        var completed = false
        var done = false

        fun event() {
            if (data.isEmpty()) return
            val payload = data.toString()
            data.clear()
            if (payload == "[DONE]") {
                done = true
                completed = true
                return
            }
            val json = JsonParser.parseString(payload).asJsonObject
            val type = json.string("type")
            check(!json.has("error") && type !in listOf("error", "response.failed")) {
                "The provider reported a streaming error."
            }
            val delta = when (mode) {
                ApiMode.Responses -> when (type) {
                    "response.output_text.delta", "response.refusal.delta" -> json.string("delta")
                    "response.completed", "response.incomplete" -> {
                        completed = true
                        tokens = usage(json.getAsJsonObject("response")?.getAsJsonObject("usage"))
                        null
                    }
                    else -> null
                }
                ApiMode.Completions -> {
                    val choice = json.items("choices").firstOrNull()
                    if (choice?.string("finish_reason") != null) completed = true
                    tokens = usage(json.getAsJsonObject("usage")).takeIf { it > 0 } ?: tokens
                    choice?.getAsJsonObject("delta")?.let { it.string("content") ?: it.string("refusal") }
                }
                ApiMode.Claude -> when (type) {
                    "message_start" -> {
                        inputTokens = json.getAsJsonObject("message")?.getAsJsonObject("usage")
                            ?.string("input_tokens")?.toIntOrNull() ?: 0
                        null
                    }
                    "content_block_start" -> json.getAsJsonObject("content_block")
                        ?.takeIf { it.string("type") == "text" }?.string("text")
                    "content_block_delta" -> json.getAsJsonObject("delta")
                        ?.takeIf { it.string("type") == "text_delta" }?.string("text")
                    "message_delta" -> {
                        tokens = inputTokens + (json.getAsJsonObject("usage")?.string("output_tokens")?.toIntOrNull() ?: 0)
                        null
                    }
                    "message_stop" -> {
                        completed = true
                        null
                    }
                    else -> null
                }
            }
            if (!delta.isNullOrEmpty()) {
                check(text.length + delta.length <= 1_000_000) { "The streamed reply is too large." }
                text.append(delta)
                onText(delta)
            }
        }
        while (true) {
            val line = reader.readLine() ?: break
            if (line.isEmpty()) event()
            if (line.startsWith("data:")) {
                if (data.isNotEmpty()) data.append('\n')
                data.append(line.substring(5).removePrefix(" "))
                check(data.length <= 4 * 1024 * 1024) { "The stream event is too large." }
            }
            if (done || completed && mode != ApiMode.Completions) break
        }
        event()
        check(completed) { "The connection ended before the reply finished." }
        check(text.isNotBlank()) { "The model returned no text. Try another model or increase the response limit." }
        return AiReply(text.toString().trim(), tokens)
    }

    private fun usage(data: JsonObject?): Int = data?.string("total_tokens")?.toIntOrNull()
        ?: ((data?.string("input_tokens")?.toIntOrNull() ?: 0) +
            (data?.string("output_tokens")?.toIntOrNull() ?: 0))

    private fun request(provider: ChatProvider, url: URI, key: String, body: JsonObject? = null): JsonObject =
        exchange(provider, url, key, body, null, ::readJson)

    private fun <T> exchange(
        provider: ChatProvider,
        url: URI,
        key: String,
        body: JsonObject?,
        stream: ChatStream?,
        read: (HttpURLConnection) -> T,
    ): T {
        val connection = url.toURL().openConnection() as HttpURLConnection
        try {
            stream?.attach(connection)
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 15_000
            connection.readTimeout = 90_000
            connection.setRequestProperty("Accept", if (stream == null) "application/json" else "text/event-stream")
            if (provider.mode == ApiMode.Claude) {
                connection.setRequestProperty("x-api-key", key)
                connection.setRequestProperty("anthropic-version", "2023-06-01")
            } else if (key.isNotEmpty()) connection.setRequestProperty("Authorization", "Bearer $key")
            if (body != null) {
                connection.requestMethod = "POST"
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                val bytes = body.toString().toByteArray(Charsets.UTF_8)
                connection.setFixedLengthStreamingMode(bytes.size)
                connection.outputStream.use { it.write(bytes) }
            }
            val status = connection.responseCode
            if (status !in 200..299) {
                val hint = when (status) {
                    401, 403 -> "Check your API key and model access."
                    429 -> "Check your quota or try again shortly."
                    in 300..399 -> "Use the final HTTPS endpoint."
                    else -> "Check the model and API route."
                }
                error("${provider.name} returned HTTP $status. $hint")
            }
            return read(connection)
        } finally {
            stream?.detach()
            connection.disconnect()
        }
    }

    private fun readJson(connection: HttpURLConnection): JsonObject {
        val bytes = connection.inputStream.use { stream ->
            val output = java.io.ByteArrayOutputStream()
            val chunk = ByteArray(8192)
            while (true) {
                val size = stream.read(chunk)
                if (size == -1) break
                check(output.size() + size <= 4 * 1024 * 1024) { "The provider response is too large." }
                output.write(chunk, 0, size)
            }
            output.toByteArray()
        }
        return try {
            JsonParser.parseString(bytes.toString(Charsets.UTF_8)).asJsonObject
        } catch (_: RuntimeException) {
            error("The provider returned an invalid JSON response.")
        }
    }

    private fun message(role: String, content: String) = JsonObject().apply {
        addProperty("role", role)
        addProperty("content", content)
    }

    private fun JsonObject.items(name: String) = get(name)?.takeIf { it.isJsonArray }?.asJsonArray
        ?.filter { it.isJsonObject }?.map { it.asJsonObject }.orEmpty()

    private fun JsonObject.string(name: String) = get(name)?.takeIf { it.isJsonPrimitive }?.asString
}

internal class ChatStream {
    private val connection = java.util.concurrent.atomic.AtomicReference<HttpURLConnection?>()
    @Volatile private var stopped = false

    fun attach(value: HttpURLConnection) {
        connection.set(value)
        if (stopped) throw java.util.concurrent.CancellationException()
    }

    fun detach() { connection.set(null) }

    fun stop(): HttpURLConnection? {
        stopped = true
        return connection.getAndSet(null)
    }

    fun checkRunning() {
        if (stopped) throw java.util.concurrent.CancellationException()
    }
}
