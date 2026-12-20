package tera.partners

import tera.backup.ImportDatabase

internal const val createHomePartnerTable = """
    CREATE TABLE IF NOT EXISTS home_partner (
        user_uuid TEXT PRIMARY KEY NOT NULL REFERENCES user_profiles(uuid),
        partner_id TEXT NOT NULL REFERENCES partners(id) ON DELETE CASCADE
    )
"""

internal fun starredPartner(database: ImportDatabase, owner: String): String? {
    var id: String? = null
    database.query("SELECT partner_id FROM home_partner WHERE user_uuid = ?", listOf(owner)) {
        id = it.text("partner_id")
    }
    return id
}

internal fun setStarredPartner(database: ImportDatabase, owner: String, id: String, starred: Boolean) {
    if (starred) {
        check(database.insert(
            """
            INSERT INTO home_partner (user_uuid, partner_id)
            SELECT user_uuid, id FROM partners WHERE user_uuid = ? AND id = ?
            ON CONFLICT(user_uuid) DO UPDATE SET partner_id = excluded.partner_id
            """.trimIndent(), listOf(owner, id),
        ))
    } else {
        database.insert("DELETE FROM home_partner WHERE user_uuid = ? AND partner_id = ?", listOf(owner, id))
    }
}
