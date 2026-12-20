package tera.chat

import java.util.UUID
import tera.backup.ImportDatabase

data class ChatThread(
    val id: String = UUID.randomUUID().toString(),
    val partnerId: String,
    val title: String = "",
    val providerId: String = "",
    val model: String = "",
    val prompt: String = "",
    val tags: String = "",
    val pinned: Boolean = false,
    val maxTokens: Int = 1024,
    val temperature: Int = -1,
    val updated: Long = System.currentTimeMillis(),
    val preview: String = "",
    val unread: Int = 0,
    val tokens: Int = 0,
)

enum class Speaker { You, Partner, Scene }

data class ChatMessage(val id: Long, val speaker: Speaker, val body: String, val timestamp: Long)

data class SavedReply(
    val id: String = UUID.randomUUID().toString(),
    val body: String = "",
    val trigger: String = "",
    val enabled: Boolean = true,
)

internal data class ChatTitleModel(val providerId: String = "qwen", val model: String = "qwen-flash")

internal data class ChatModelPreferences(
    val defaults: Map<String, String>,
    val title: ChatTitleModel,
) {
    fun modelFor(thread: ChatThread): String = thread.model.ifBlank { defaults[thread.providerId].orEmpty() }
}

class ChatStore(private val open: () -> ImportDatabase, internal val secrets: ChatSecrets) {
    private var ready = false

    @Synchronized
    private fun database(): ImportDatabase {
        val db = open()
        if (!ready) {
            try {
                db.transaction {
                    for (schema in schemas) db.insert(schema, emptyList())
                }
                ready = true
            } catch (failure: Exception) {
                db.close()
                throw failure
            }
        }
        return db
    }

    fun threads(owner: String): List<ChatThread> = database().use { db ->
        buildList {
            db.query("""
                SELECT t.*, COALESCE((SELECT group_concat(body, char(10)) FROM
                        (SELECT body FROM chat_messages WHERE thread_id = t.id ORDER BY id DESC LIMIT 2)), '') AS preview,
                    (SELECT count(*) FROM chat_messages WHERE thread_id = t.id AND speaker = 'Partner' AND id > t.last_read) AS unread,
                    (SELECT sum(tokens) FROM chat_messages WHERE thread_id = t.id) AS tokens
                FROM chat_threads t WHERE owner = ? ORDER BY pinned DESC, updated DESC, id
            """.trimIndent(), listOf(owner)) {
                add(ChatThread(
                    id = checkNotNull(it.text("id")), partnerId = checkNotNull(it.text("partner_id")),
                    title = it.text("title").orEmpty(), providerId = it.text("provider").orEmpty(),
                    model = it.text("model").orEmpty(), prompt = it.text("prompt").orEmpty(),
                    tags = it.text("tags").orEmpty(), pinned = it.number("pinned") == 1L,
                    maxTokens = checkNotNull(it.number("max_tokens")).toInt(),
                    temperature = checkNotNull(it.number("temperature")).toInt(),
                    updated = checkNotNull(it.number("updated")), preview = it.text("preview").orEmpty(),
                    unread = it.number("unread")?.toInt() ?: 0, tokens = it.number("tokens")?.toInt() ?: 0,
                ))
            }
        }
    }

    internal fun countForPartner(owner: String, partnerId: String): Int = database().use { db ->
        var count = 0
        db.query("SELECT count(*) AS total FROM chat_threads WHERE owner = ? AND partner_id = ?", listOf(owner, partnerId)) {
            count = it.number("total")?.toInt() ?: 0
        }
        count
    }

    fun unread(owner: String): Int = database().use { db ->
        var count = 0
        db.query("""
            SELECT count(*) AS total FROM chat_messages m JOIN chat_threads t ON t.id = m.thread_id
            WHERE t.owner = ? AND m.speaker = 'Partner' AND m.id > t.last_read
        """.trimIndent(), listOf(owner)) { count = it.number("total")?.toInt() ?: 0 }
        count
    }

    fun save(owner: String, thread: ChatThread) {
        database().use { db ->
            db.insert("""
                INSERT INTO chat_threads (id, owner, partner_id, title, provider, model, prompt, tags, pinned, max_tokens, temperature, updated)
                SELECT ?, ?, id, ?, ?, ?, ?, ?, ?, ?, ?, ? FROM partners WHERE id = ? AND user_uuid = ?
                ON CONFLICT(id) DO UPDATE SET title = excluded.title, provider = excluded.provider, model = excluded.model,
                    prompt = excluded.prompt, tags = excluded.tags, pinned = excluded.pinned,
                    max_tokens = excluded.max_tokens, temperature = excluded.temperature
                WHERE chat_threads.owner = excluded.owner
            """.trimIndent(), listOf(thread.id, owner, thread.title, thread.providerId, thread.model, thread.prompt,
                thread.tags, if (thread.pinned) 1 else 0, thread.maxTokens, thread.temperature, thread.updated, thread.partnerId, owner))
        }
    }

    fun messages(owner: String, thread: String): List<ChatMessage> = database().use { db ->
        buildList {
            db.query("""
                SELECT m.* FROM chat_messages m JOIN chat_threads t ON t.id = m.thread_id
                WHERE t.owner = ? AND t.id = ? ORDER BY m.id
            """.trimIndent(), listOf(owner, thread)) {
                add(ChatMessage(checkNotNull(it.number("id")), Speaker.valueOf(checkNotNull(it.text("speaker"))),
                    checkNotNull(it.text("body")), checkNotNull(it.number("sent"))))
            }
        }
    }

    fun append(
        owner: String,
        thread: String,
        speaker: Speaker,
        body: String,
        tokens: Int = 0,
        automaticReply: String? = null,
    ) {
        val now = System.currentTimeMillis()
        database().use { db ->
            db.transaction {
                val messages = listOf(speaker to body) + listOfNotNull(automaticReply?.let { Speaker.Partner to it })
                for ((sender, content) in messages) {
                    db.insert("""
                        INSERT INTO chat_messages (thread_id, speaker, body, sent, tokens)
                        SELECT id, ?, ?, ?, ? FROM chat_threads WHERE owner = ? AND id = ?
                    """.trimIndent(), listOf(sender.name, content, now, tokens, owner, thread))
                }
                db.insert("""
                    UPDATE chat_threads SET updated = ? WHERE owner = ? AND id = ?
                """.trimIndent(), listOf(now, owner, thread))
            }
        }
    }

    fun markRead(owner: String, thread: String) {
        database().use { it.insert("""
            UPDATE chat_threads SET last_read = COALESCE((SELECT max(id) FROM chat_messages WHERE thread_id = ?), 0)
            WHERE owner = ? AND id = ?
        """.trimIndent(), listOf(thread, owner, thread)) }
    }

    fun deleteMessage(owner: String, thread: String, message: Long) {
        database().use {
            it.insert("""
                DELETE FROM chat_messages WHERE id = ? AND thread_id IN (SELECT id FROM chat_threads WHERE owner = ? AND id = ?)
            """.trimIndent(), listOf(message, owner, thread))
        }
    }

    fun delete(owner: String, thread: String) {
        database().use { it.insert("DELETE FROM chat_threads WHERE owner = ? AND id = ?", listOf(owner, thread)) }
    }

    fun replies(owner: String, partner: String): List<SavedReply> = database().use { db ->
        buildList {
            db.query("""
                SELECT r.* FROM chat_replies r JOIN partners p ON p.id = r.partner_id
                WHERE p.user_uuid = ? AND p.id = ? ORDER BY r.rowid
            """.trimIndent(), listOf(owner, partner)) {
                add(SavedReply(checkNotNull(it.text("id")), checkNotNull(it.text("body")),
                    checkNotNull(it.text("trigger_text")), it.number("enabled") == 1L))
            }
        }
    }

    fun saveReply(owner: String, partner: String, reply: SavedReply) {
        database().use { it.insert("""
            INSERT INTO chat_replies (id, partner_id, body, trigger_text, enabled)
            SELECT ?, id, ?, ?, ? FROM partners WHERE user_uuid = ? AND id = ?
            ON CONFLICT(id) DO UPDATE SET body = excluded.body, trigger_text = excluded.trigger_text, enabled = excluded.enabled
            WHERE chat_replies.partner_id = excluded.partner_id
        """.trimIndent(), listOf(reply.id, reply.body, reply.trigger, if (reply.enabled) 1 else 0, owner, partner)) }
    }

    fun deleteReply(owner: String, partner: String, id: String) {
        database().use { it.insert("""
            DELETE FROM chat_replies WHERE id = ? AND partner_id IN (SELECT id FROM partners WHERE user_uuid = ? AND id = ?)
        """.trimIndent(), listOf(id, owner, partner)) }
    }

    fun personality(owner: String, partner: String): String = database().use { db ->
        var prompt = ""
        db.query("""
            SELECT p.prompt FROM chat_personalities p JOIN partners c ON c.id = p.partner_id
            WHERE c.user_uuid = ? AND c.id = ?
        """.trimIndent(), listOf(owner, partner)) { prompt = it.text("prompt").orEmpty() }
        prompt
    }

    fun savePersonality(owner: String, partner: String, prompt: String) {
        database().use { db ->
            db.insert("""
                INSERT INTO chat_personalities (partner_id, prompt)
                SELECT id, ? FROM partners WHERE user_uuid = ? AND id = ?
                ON CONFLICT(partner_id) DO UPDATE SET prompt = excluded.prompt
            """.trimIndent(), listOf(prompt, owner, partner))
        }
    }

    fun providers(owner: String): List<ChatProvider> = database().use { db ->
        defaultProviders + buildList {
            db.query("SELECT * FROM chat_providers WHERE owner = ? ORDER BY name COLLATE NOCASE", listOf(owner)) {
                add(ChatProvider(checkNotNull(it.text("id")), checkNotNull(it.text("name")),
                    ApiMode.valueOf(checkNotNull(it.text("mode"))), checkNotNull(it.text("host")), checkNotNull(it.text("path"))))
            }
        }
    }

    internal fun modelPreferences(owner: String): ChatModelPreferences = database().use { db ->
        val defaults = buildMap {
            db.query("SELECT provider, model FROM chat_provider_models WHERE owner = ?", listOf(owner)) {
                put(checkNotNull(it.text("provider")), checkNotNull(it.text("model")))
            }
        }
        var title = ChatTitleModel()
        db.query("SELECT provider, model FROM chat_title_model WHERE owner = ?", listOf(owner)) {
            title = ChatTitleModel(checkNotNull(it.text("provider")), checkNotNull(it.text("model")))
        }
        ChatModelPreferences(defaults, title)
    }

    internal fun saveDefaultModel(owner: String, provider: String, model: String) {
        database().use { db ->
            if (model.isBlank()) {
                db.insert("DELETE FROM chat_provider_models WHERE owner = ? AND provider = ?", listOf(owner, provider))
            } else {
                db.insert("""
                    INSERT INTO chat_provider_models (owner, provider, model) VALUES (?, ?, ?)
                    ON CONFLICT(owner, provider) DO UPDATE SET model = excluded.model
                """.trimIndent(), listOf(owner, provider, model.trim()))
            }
        }
    }

    internal fun saveTitleModel(owner: String, model: ChatTitleModel) {
        require(model.model.isNotBlank())
        database().use {
            it.insert("""
                INSERT INTO chat_title_model (owner, provider, model) VALUES (?, ?, ?)
                ON CONFLICT(owner) DO UPDATE SET provider = excluded.provider, model = excluded.model
            """.trimIndent(), listOf(owner, model.providerId, model.model.trim()))
        }
    }

    fun saveProvider(owner: String, provider: ChatProvider, key: String?) {
        provider.endpoint()
        if (defaultProviders.none { it.id == provider.id }) {
            require(provider.mode != ApiMode.Claude)
            database().use {
                it.insert("""
                    INSERT INTO chat_providers (id, owner, name, mode, host, path) VALUES (?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET name = excluded.name, mode = excluded.mode, host = excluded.host, path = excluded.path
                    WHERE chat_providers.owner = excluded.owner
                """.trimIndent(), listOf(provider.id, owner, provider.name, provider.mode.name, provider.host, provider.path))
            }
        }
        secrets.save(secretId(owner, provider), key)
    }

    fun deleteProvider(owner: String, provider: ChatProvider) {
        secrets.save(secretId(owner, provider), null)
        database().use {
            it.transaction {
                if (it.insert("DELETE FROM chat_providers WHERE owner = ? AND id = ?", listOf(owner, provider.id))) {
                    it.insert("DELETE FROM chat_provider_models WHERE owner = ? AND provider = ?", listOf(owner, provider.id))
                    it.insert("DELETE FROM chat_title_model WHERE owner = ? AND provider = ?", listOf(owner, provider.id))
                }
            }
        }
    }

    fun clearKey(owner: String, provider: ChatProvider) = secrets.save(secretId(owner, provider), null)

    fun key(owner: String, provider: ChatProvider): String? = secrets.load(secretId(owner, provider))

    // Bind credentials to the origin so edits cannot silently forward a saved key elsewhere.
    private fun secretId(owner: String, provider: ChatProvider) =
        "$owner:${provider.id}:${provider.endpoint().rawAuthority}"

    private companion object {
        val schemas = listOf(
            """
            CREATE TABLE IF NOT EXISTS chat_threads (
                id TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES user_profiles(uuid) ON DELETE CASCADE,
                partner_id TEXT NOT NULL REFERENCES partners(id) ON DELETE CASCADE, title TEXT NOT NULL,
                provider TEXT NOT NULL, model TEXT NOT NULL, prompt TEXT NOT NULL, tags TEXT NOT NULL,
                pinned INTEGER NOT NULL, max_tokens INTEGER NOT NULL, temperature INTEGER NOT NULL,
                updated INTEGER NOT NULL, last_read INTEGER NOT NULL DEFAULT 0
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS chat_messages (
                id INTEGER PRIMARY KEY AUTOINCREMENT, thread_id TEXT NOT NULL REFERENCES chat_threads(id) ON DELETE CASCADE,
                speaker TEXT NOT NULL, body TEXT NOT NULL, sent INTEGER NOT NULL, tokens INTEGER NOT NULL
            )
            """,
            "CREATE INDEX IF NOT EXISTS chat_messages_thread ON chat_messages(thread_id, id)",
            "CREATE INDEX IF NOT EXISTS chat_threads_owner ON chat_threads(owner, pinned, updated)",
            """
            CREATE TABLE IF NOT EXISTS chat_replies (
                id TEXT PRIMARY KEY, partner_id TEXT NOT NULL REFERENCES partners(id) ON DELETE CASCADE,
                body TEXT NOT NULL, trigger_text TEXT NOT NULL, enabled INTEGER NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS chat_personalities (
                partner_id TEXT PRIMARY KEY REFERENCES partners(id) ON DELETE CASCADE, prompt TEXT NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS chat_provider_models (
                owner TEXT NOT NULL REFERENCES user_profiles(uuid) ON DELETE CASCADE,
                provider TEXT NOT NULL, model TEXT NOT NULL, PRIMARY KEY (owner, provider)
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS chat_title_model (
                owner TEXT PRIMARY KEY REFERENCES user_profiles(uuid) ON DELETE CASCADE,
                provider TEXT NOT NULL, model TEXT NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS chat_providers (
                id TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES user_profiles(uuid) ON DELETE CASCADE,
                name TEXT NOT NULL, mode TEXT NOT NULL, host TEXT NOT NULL, path TEXT NOT NULL
            )
            """,
        )
    }
}
