package tera.partners

import java.time.LocalDate
import java.util.UUID

enum class RelationshipType(val id: Int, val label: String) {
    Monogamy(1, "Monogamy"),
    MonogamyDlc(2, "Monogamy DLC"),
    Polygamy(3, "Polygamy"),
    Platonic(4, "Platonic"),
    Familial(5, "Familial"),
    Idol(6, "Idol");

    companion object {
        fun fromId(id: Int) = entries.firstOrNull { it.id == id } ?: Monogamy
    }
}

data class Partner(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val displayName: String? = null,
    val age: String? = null,
    val race: String? = null,
    val gender: String? = null,
    val pronouns: String? = null,
    val relationship: RelationshipType,
    val relationshipLabel: String? = null,
    val anniversary: LocalDate? = null,
    val description: String = "",
    val avatar: ByteArray? = null,
) {
    val title get() = displayName ?: name
    val relationshipTitle get() = relationshipLabel ?: relationship.label
}

data class PartnerSummary(
    val id: String,
    val title: String,
    val relationshipTitle: String,
    val searchDetails: String,
)

interface PartnerStore {
    fun list(userUuid: String): List<PartnerSummary>
    fun load(userUuid: String, id: String): Partner?
    fun create(userUuid: String, partner: Partner)
    fun update(userUuid: String, partner: Partner)
    fun delete(userUuid: String, id: String)
    fun soulSisters(userUuid: String, id: String): Set<String>
    fun soulSisterLabel(userUuid: String, id: String): String?
    fun setSoulSisterLabel(userUuid: String, id: String, label: String?)
    fun linkSoulSister(userUuid: String, id: String, alternateId: String)
    fun unlinkSoulSister(userUuid: String, id: String)
    fun starred(userUuid: String): String?
    fun setStarred(userUuid: String, id: String, starred: Boolean)
}

internal const val partnerSummaryQuery = """
    SELECT id, COALESCE(display_name, name) AS title, relationship_type_id, relationship_label,
        name || ' ' || COALESCE(race, '') || ' ' || COALESCE(gender, '') || ' ' ||
        COALESCE(pronouns, '') || ' ' || COALESCE(age, '') AS search_details
    FROM partners WHERE user_uuid = ? ORDER BY name COLLATE NOCASE, created_at, id
"""
internal const val partnerColumns =
    "id, name, display_name, age, race, gender, pronouns, relationship_type_id, relationship_label, anniversary, description"
internal const val createPartnersTable = """
    CREATE TABLE IF NOT EXISTS partners (
        id TEXT PRIMARY KEY NOT NULL,
        user_uuid TEXT NOT NULL REFERENCES user_profiles(uuid),
        name TEXT NOT NULL,
        display_name TEXT,
        age TEXT,
        race TEXT,
        gender TEXT,
        pronouns TEXT,
        relationship_type_id INTEGER NOT NULL,
        relationship_label TEXT,
        anniversary TEXT,
        description TEXT NOT NULL,
        avatar BLOB,
        created_at INTEGER NOT NULL
    )
"""
