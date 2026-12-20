package tera.worlds

import java.util.UUID
import tera.backup.ImportDatabase

data class World(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val subtitle: String? = null,
    val description: String = "",
    val notes: String = "",
    val avatar: ByteArray? = null,
    val background: ByteArray? = null,
)

interface WorldStore {
    fun list(owner: String): List<World>
    fun load(owner: String, id: String): World?
    fun forPartner(owner: String, partnerId: String): List<World>
    fun linkedPartners(owner: String, worldId: String): Set<String>
    fun linkPartner(owner: String, worldId: String, partnerId: String, linked: Boolean)
    fun save(owner: String, world: World)
    fun delete(owner: String, id: String)
}

internal const val createWorldsTable = """
    CREATE TABLE IF NOT EXISTS worlds (
        id TEXT PRIMARY KEY NOT NULL,
        user_uuid TEXT NOT NULL REFERENCES user_profiles(uuid),
        name TEXT NOT NULL,
        subtitle TEXT,
        description TEXT NOT NULL,
        notes TEXT NOT NULL,
        avatar BLOB,
        background BLOB
    )
"""
internal const val createWorldLinksTable = """
    CREATE TABLE IF NOT EXISTS world_partners (
        world_id TEXT NOT NULL REFERENCES worlds(id) ON DELETE CASCADE,
        partner_id TEXT NOT NULL REFERENCES partners(id) ON DELETE CASCADE,
        PRIMARY KEY (world_id, partner_id)
    )
"""
internal const val addLoreWorldColumn = "ALTER TABLE lores ADD COLUMN world_id TEXT REFERENCES worlds(id) ON DELETE SET NULL"

internal class SqlWorldStore(private val open: () -> ImportDatabase) : WorldStore {
    override fun list(owner: String): List<World> = read(
        "SELECT id, name, subtitle, '' AS description, '' AS notes, NULL AS avatar, NULL AS background FROM worlds WHERE user_uuid = ? ORDER BY name COLLATE NOCASE",
        listOf(owner),
    )

    override fun load(owner: String, id: String): World? = read(
        "SELECT id, name, subtitle, description, notes, avatar, background FROM worlds WHERE user_uuid = ? AND id = ?",
        listOf(owner, id),
    ).singleOrNull()

    override fun forPartner(owner: String, partnerId: String): List<World> = read(
        """
        SELECT w.id, w.name, w.subtitle, '' AS description, '' AS notes, NULL AS avatar, NULL AS background FROM worlds w
        JOIN world_partners link ON link.world_id = w.id
        WHERE w.user_uuid = ? AND link.partner_id = ? ORDER BY w.name COLLATE NOCASE
        """.trimIndent(), listOf(owner, partnerId),
    )

    private fun read(sql: String, args: List<String>): List<World> = open().use { database ->
        buildList {
            database.query(sql, args) { row ->
                add(World(
                    id = checkNotNull(row.text("id")),
                    name = checkNotNull(row.text("name")),
                    subtitle = row.text("subtitle"),
                    description = row.text("description").orEmpty(),
                    notes = row.text("notes").orEmpty(),
                    avatar = row.blob("avatar"),
                    background = row.blob("background"),
                ))
            }
        }
    }

    override fun linkedPartners(owner: String, worldId: String): Set<String> = open().use { database ->
        buildSet {
            database.query(
                "SELECT link.partner_id FROM world_partners link JOIN worlds w ON w.id = link.world_id WHERE w.user_uuid = ? AND w.id = ?",
                listOf(owner, worldId),
            ) { row -> add(checkNotNull(row.text("partner_id"))) }
        }
    }

    override fun linkPartner(owner: String, worldId: String, partnerId: String, linked: Boolean) {
        open().use { database ->
            if (linked) {
                database.insert(
                    """
                    INSERT INTO world_partners (world_id, partner_id)
                    SELECT w.id, p.id FROM worlds w CROSS JOIN partners p
                    WHERE w.user_uuid = ? AND w.id = ? AND p.user_uuid = w.user_uuid AND p.id = ?
                    ON CONFLICT(world_id, partner_id) DO NOTHING
                    """.trimIndent(), listOf(owner, worldId, partnerId),
                )
                var present = false
                database.query(
                    """SELECT 1 FROM world_partners l JOIN worlds w ON w.id = l.world_id
                       WHERE w.user_uuid = ? AND w.id = ? AND l.partner_id = ?""",
                    listOf(owner, worldId, partnerId),
                ) { present = true }
                check(present) { "Could not link this partner." }
            } else {
                database.insert(
                    "DELETE FROM world_partners WHERE world_id = (SELECT id FROM worlds WHERE user_uuid = ? AND id = ?) AND partner_id = ?",
                    listOf(owner, worldId, partnerId),
                )
            }
        }
    }

    override fun save(owner: String, world: World) {
        open().use { database ->
            check(database.insert(
                """
                INSERT INTO worlds (id, user_uuid, name, subtitle, description, notes, avatar, background)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET name = excluded.name, subtitle = excluded.subtitle,
                    description = excluded.description, notes = excluded.notes, avatar = excluded.avatar,
                    background = excluded.background WHERE worlds.user_uuid = excluded.user_uuid
                """.trimIndent(),
                listOf(world.id, owner, world.name, world.subtitle, world.description, world.notes, world.avatar, world.background),
            ))
        }
    }

    override fun delete(owner: String, id: String) {
        open().use { database ->
            check(database.insert("DELETE FROM worlds WHERE user_uuid = ? AND id = ?", listOf(owner, id)))
        }
    }
}
