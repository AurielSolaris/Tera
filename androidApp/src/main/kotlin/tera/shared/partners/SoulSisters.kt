package tera.partners

import java.util.UUID
import tera.backup.ImportDatabase

internal const val createSoulSistersTable = """
    CREATE TABLE IF NOT EXISTS soul_sisters (
        partner_id TEXT PRIMARY KEY NOT NULL REFERENCES partners(id) ON DELETE CASCADE,
        group_id TEXT NOT NULL
    )
"""

internal const val createSoulSisterLabelsTable = """
    CREATE TABLE IF NOT EXISTS soul_sister_labels (
        partner_id TEXT PRIMARY KEY NOT NULL REFERENCES partners(id) ON DELETE CASCADE,
        label TEXT NOT NULL
    )
"""

internal fun soulSisterLabel(database: ImportDatabase, owner: String, id: String): String? {
    var label: String? = null
    database.query(
        "SELECT label FROM soul_sister_labels JOIN partners ON partners.id = partner_id WHERE user_uuid = ? AND id = ?",
        listOf(owner, id),
    ) { label = it.text("label") }
    return label
}

internal fun saveSoulSisterLabel(database: ImportDatabase, owner: String, id: String, label: String?) {
    if (label == null) {
        database.insert(
            "DELETE FROM soul_sister_labels WHERE partner_id IN (SELECT id FROM partners WHERE user_uuid = ? AND id = ?)",
            listOf(owner, id),
        )
    } else {
        check(database.insert(
            """
            INSERT OR REPLACE INTO soul_sister_labels (partner_id, label)
            SELECT id, ? FROM partners WHERE user_uuid = ? AND id = ?
            """.trimIndent(), listOf(label, owner, id),
        ))
    }
}

internal fun soulSisterIds(database: ImportDatabase, owner: String, id: String): Set<String> = buildSet {
    database.query(
        """
        SELECT member.partner_id
        FROM soul_sisters AS current
        JOIN soul_sisters AS member ON member.group_id = current.group_id
        JOIN partners ON partners.id = member.partner_id
        WHERE current.partner_id = ? AND member.partner_id <> ? AND partners.user_uuid = ?
        """.trimIndent(), listOf(id, id, owner),
    ) { add(checkNotNull(it.text("partner_id"))) }
}

internal fun linkSoulSisters(database: ImportDatabase, owner: String, id: String, alternateId: String) {
    require(id != alternateId)
    database.transaction {
        database.insert(
            """
            INSERT OR REPLACE INTO soul_sisters (partner_id, group_id)
            WITH selected AS (
                SELECT partners.id, soul_sisters.group_id
                FROM partners LEFT JOIN soul_sisters ON soul_sisters.partner_id = partners.id
                WHERE partners.user_uuid = ? AND partners.id IN (?, ?)
            )
            SELECT partners.id, COALESCE((SELECT MIN(group_id) FROM selected), ?)
            FROM partners LEFT JOIN soul_sisters ON soul_sisters.partner_id = partners.id
            WHERE (SELECT COUNT(*) FROM selected) = 2 AND partners.user_uuid = ?
                AND (partners.id IN (SELECT id FROM selected)
                    OR soul_sisters.group_id IN (SELECT group_id FROM selected))
            """.trimIndent(), listOf(owner, id, alternateId, UUID.randomUUID().toString(), owner),
        )
        check(alternateId in soulSisterIds(database, owner, id)) { "Could not link these partners." }
    }
}

internal fun unlinkSoulSister(database: ImportDatabase, owner: String, id: String) {
    database.insert(
        "DELETE FROM soul_sisters WHERE partner_id IN (SELECT id FROM partners WHERE user_uuid = ? AND id = ?)",
        listOf(owner, id),
    )
}
