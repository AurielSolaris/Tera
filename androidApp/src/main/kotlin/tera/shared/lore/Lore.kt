package tera.lore

import tera.backup.ImportDatabase
import java.util.UUID

enum class LoreFormat(val key: String, val label: String) {
    Paragraph("paragraph", "Paragraph"),
    Bullets("bulletPoints", "Bullets");

    companion object {
        fun fromKey(key: String?) = entries.firstOrNull { it.key == key } ?: Paragraph
    }
}

data class LoreEntry(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val subtitle: String? = null,
    val content: String = "",
    val format: LoreFormat = LoreFormat.Paragraph,
    val timeline: String? = null,
    val pinned: Boolean = false,
)

interface LoreStore {
    fun list(userUuid: String): List<LoreEntry>
    fun load(userUuid: String, id: String): LoreEntry?
    fun save(userUuid: String, entry: LoreEntry)
    fun setPinned(userUuid: String, id: String, pinned: Boolean)
    fun delete(userUuid: String, id: String)
}

internal const val createLoreTable = """
    CREATE TABLE IF NOT EXISTS lores (
        id TEXT PRIMARY KEY NOT NULL,
        user_uuid TEXT NOT NULL REFERENCES user_profiles(uuid),
        title TEXT NOT NULL,
        subtitle TEXT,
        content TEXT NOT NULL DEFAULT '',
        format TEXT NOT NULL,
        timeline_date TEXT,
        is_pinned INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
    )
"""

internal class SqlLoreStore(private val open: () -> ImportDatabase) : LoreStore {
    override fun list(userUuid: String): List<LoreEntry> = read(
        """
        SELECT id, title, subtitle, substr(content, 1, 360) AS content, format, timeline_date, is_pinned
        FROM lores WHERE user_uuid = ? ORDER BY is_pinned DESC, updated_at DESC, id
        """.trimIndent(),
        listOf(userUuid),
    )

    override fun load(userUuid: String, id: String): LoreEntry? = read(
        "SELECT id, title, subtitle, content, format, timeline_date, is_pinned FROM lores WHERE user_uuid = ? AND id = ?",
        listOf(userUuid, id),
    ).singleOrNull()

    private fun read(sql: String, args: List<String>): List<LoreEntry> = open().use { db ->
        buildList {
            db.query(sql, args) { row ->
                add(LoreEntry(
                    id = checkNotNull(row.text("id")),
                    title = checkNotNull(row.text("title")),
                    subtitle = row.text("subtitle"),
                    content = row.text("content").orEmpty(),
                    format = LoreFormat.fromKey(row.text("format")),
                    timeline = row.text("timeline_date"),
                    pinned = row.number("is_pinned") == 1L,
                ))
            }
        }
    }

    override fun save(userUuid: String, entry: LoreEntry) {
        val now = System.currentTimeMillis()
        open().use { db ->
            check(db.insert(
                """
                INSERT INTO lores (id, user_uuid, title, subtitle, content, format, timeline_date, is_pinned, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET title = excluded.title, subtitle = excluded.subtitle,
                    content = excluded.content, format = excluded.format, timeline_date = excluded.timeline_date,
                    updated_at = excluded.updated_at
                WHERE lores.user_uuid = excluded.user_uuid
                """.trimIndent(),
                listOf(entry.id, userUuid, entry.title, entry.subtitle, entry.content, entry.format.key, entry.timeline,
                    if (entry.pinned) 1 else 0, now, now),
            )) { "Unable to save this lore entry." }
        }
    }

    override fun setPinned(userUuid: String, id: String, pinned: Boolean) {
        open().use { db ->
            check(db.insert(
                "UPDATE lores SET is_pinned = ? WHERE user_uuid = ? AND id = ?",
                listOf(if (pinned) 1 else 0, userUuid, id),
            )) { "Unable to update this lore entry." }
        }
    }

    override fun delete(userUuid: String, id: String) {
        open().use { db ->
            check(db.insert("DELETE FROM lores WHERE user_uuid = ? AND id = ?", listOf(userUuid, id))) {
                "Unable to delete this lore entry."
            }
        }
    }
}
