package tera.android

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import tera.partners.Partner
import tera.partners.soulSisterIds
import tera.partners.soulSisterLabel as loadSoulSisterLabel
import tera.partners.saveSoulSisterLabel
import tera.partners.linkSoulSisters
import tera.partners.unlinkSoulSister as removeSoulSister
import tera.partners.PartnerStore
import tera.partners.PartnerSummary
import tera.partners.RelationshipType
import tera.partners.partnerColumns
import tera.partners.partnerSummaryQuery
import tera.partners.starredPartner
import tera.partners.setStarredPartner
import java.time.LocalDate

class AndroidPartnerStore(private val context: Context) : PartnerStore {
    override fun list(userUuid: String): List<PartnerSummary> =
        AndroidProfileStore(context).use { store ->
            store.readableDatabase.rawQuery(
                partnerSummaryQuery,
                arrayOf(userUuid),
            ).use { rows ->
                buildList {
                    while (rows.moveToNext()) {
                        add(PartnerSummary(
                            rows.getString(0),
                            rows.getString(1),
                            rows.getString(3) ?: RelationshipType.fromId(rows.getInt(2)).label,
                            rows.getString(4),
                        ))
                    }
                }
            }
        }

    override fun load(userUuid: String, id: String): Partner? =
        AndroidProfileStore(context).use { store ->
            store.readableDatabase.rawQuery(
                "SELECT $partnerColumns, avatar FROM partners WHERE user_uuid = ? AND id = ?",
                arrayOf(userUuid, id),
            ).use { row -> if (row.moveToFirst()) row.partner(row.getBlob(11)) else null }
        }

    private fun partnerValues(partner: Partner) = ContentValues().apply {
        put("name", partner.name)
        put("display_name", partner.displayName)
        put("age", partner.age)
        put("race", partner.race)
        put("gender", partner.gender)
        put("pronouns", partner.pronouns)
        put("relationship_type_id", partner.relationship.id)
        put("relationship_label", partner.relationshipLabel)
        put("anniversary", partner.anniversary?.toString())
        put("description", partner.description)
        put("avatar", partner.avatar)
    }

    override fun create(userUuid: String, partner: Partner) {
        val values = partnerValues(partner).apply {
            put("id", partner.id)
            put("user_uuid", userUuid)
            put("created_at", System.currentTimeMillis())
        }
        AndroidProfileStore(context).use { it.writableDatabase.insertOrThrow("partners", null, values) }
    }

    override fun update(userUuid: String, partner: Partner) {
        AndroidProfileStore(context).use { store ->
            val changed = store.writableDatabase.update(
                "partners", partnerValues(partner), "user_uuid = ? AND id = ?", arrayOf(userUuid, partner.id),
            )
            check(changed == 1) { "Could not update this partner." }
        }
    }

    override fun delete(userUuid: String, id: String) {
        AndroidProfileStore(context).use { store ->
            val changed = store.writableDatabase.delete("partners", "user_uuid = ? AND id = ?", arrayOf(userUuid, id))
            check(changed == 1) { "Could not delete this partner." }
        }
    }

    override fun soulSisters(userUuid: String, id: String): Set<String> = AndroidProfileStore(context).use {
        soulSisterIds(AndroidImportDatabase(it.readableDatabase, false), userUuid, id)
    }

    override fun soulSisterLabel(userUuid: String, id: String): String? = AndroidProfileStore(context).use {
        loadSoulSisterLabel(AndroidImportDatabase(it.readableDatabase, false), userUuid, id)
    }

    override fun setSoulSisterLabel(userUuid: String, id: String, label: String?) {
        AndroidProfileStore(context).use { saveSoulSisterLabel(AndroidImportDatabase(it.writableDatabase, false), userUuid, id, label) }
    }

    override fun linkSoulSister(userUuid: String, id: String, alternateId: String) {
        AndroidProfileStore(context).use { linkSoulSisters(AndroidImportDatabase(it.writableDatabase, false), userUuid, id, alternateId) }
    }

    override fun unlinkSoulSister(userUuid: String, id: String) {
        AndroidProfileStore(context).use { removeSoulSister(AndroidImportDatabase(it.writableDatabase, false), userUuid, id) }
    }

    override fun starred(userUuid: String): String? = AndroidProfileStore(context).use {
        starredPartner(AndroidImportDatabase(it.readableDatabase, false), userUuid)
    }

    override fun setStarred(userUuid: String, id: String, starred: Boolean) {
        AndroidProfileStore(context).use {
            setStarredPartner(AndroidImportDatabase(it.writableDatabase, false), userUuid, id, starred)
        }
    }

    private fun Cursor.partner(avatar: ByteArray? = null) = Partner(
        id = getString(0),
        name = getString(1),
        displayName = getString(2),
        age = getString(3),
        race = getString(4),
        gender = getString(5),
        pronouns = getString(6),
        relationship = RelationshipType.fromId(getInt(7)),
        relationshipLabel = getString(8),
        anniversary = getString(9)?.let(LocalDate::parse),
        description = getString(10),
        avatar = avatar,
    )
}
