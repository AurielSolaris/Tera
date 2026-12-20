package tera

import tera.partners.Partner
import tera.partners.soulSisterIds
import tera.partners.soulSisterLabel as loadSoulSisterLabel
import tera.partners.saveSoulSisterLabel
import tera.partners.linkSoulSisters
import tera.partners.unlinkSoulSister as removeSoulSister
import tera.partners.PartnerStore
import tera.partners.PartnerSummary
import tera.partners.RelationshipType
import tera.partners.createPartnersTable
import tera.partners.createSoulSistersTable
import tera.partners.createSoulSisterLabelsTable
import tera.partners.partnerColumns
import tera.partners.partnerSummaryQuery
import tera.partners.createHomePartnerTable
import tera.partners.starredPartner
import tera.partners.setStarredPartner
import java.nio.file.Path
import java.sql.Connection
import java.sql.DriverManager
import java.sql.ResultSet
import java.time.LocalDate

class DesktopPartnerStore(private val path: Path) : PartnerStore {
    private fun <T> withDatabase(action: (Connection) -> T): T =
        DriverManager.getConnection("jdbc:sqlite:$path").use { database ->
            database.createStatement().use { statement ->
                statement.execute("PRAGMA foreign_keys = ON")
                statement.executeUpdate(createPartnersTable)
                statement.executeUpdate(createHomePartnerTable)
                statement.executeUpdate(createSoulSistersTable)
                statement.executeUpdate(createSoulSisterLabelsTable)
            }
            action(database)
        }

    override fun list(userUuid: String): List<PartnerSummary> = withDatabase { database ->
        database.prepareStatement(partnerSummaryQuery).use { statement ->
            statement.setString(1, userUuid)
            statement.executeQuery().use { rows ->
                buildList {
                    while (rows.next()) {
                        add(PartnerSummary(
                            rows.getString("id"),
                            rows.getString("title"),
                            rows.getString("relationship_label")
                                ?: RelationshipType.fromId(rows.getInt("relationship_type_id")).label,
                            rows.getString("search_details"),
                        ))
                    }
                }
            }
        }
    }

    override fun load(userUuid: String, id: String): Partner? = withDatabase { database ->
        database.prepareStatement(
            "SELECT $partnerColumns, avatar FROM partners WHERE user_uuid = ? AND id = ?"
        ).use { statement ->
            statement.setString(1, userUuid)
            statement.setString(2, id)
            statement.executeQuery().use { row -> if (row.next()) row.partner(row.getBytes("avatar")) else null }
        }
    }

    override fun create(userUuid: String, partner: Partner) {
        withDatabase { database ->
            database.prepareStatement(
                """
                INSERT INTO partners (name, display_name, age, race, gender, pronouns, relationship_type_id,
                    relationship_label, anniversary, description, avatar, user_uuid, id, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """.trimIndent()
            ).use { statement ->
                statement.bindPartner(userUuid, partner)
                statement.setLong(14, System.currentTimeMillis())
                statement.executeUpdate()
            }
        }
    }

    override fun update(userUuid: String, partner: Partner) {
        withDatabase { database ->
            database.prepareStatement(
                """
                UPDATE partners SET name = ?, display_name = ?, age = ?, race = ?, gender = ?, pronouns = ?,
                    relationship_type_id = ?, relationship_label = ?, anniversary = ?, description = ?, avatar = ?
                WHERE user_uuid = ? AND id = ?
                """.trimIndent()
            ).use { statement ->
                statement.bindPartner(userUuid, partner)
                check(statement.executeUpdate() == 1) { "Could not update this partner." }
            }
        }
    }

    override fun delete(userUuid: String, id: String) {
        withDatabase { database ->
            database.prepareStatement("DELETE FROM partners WHERE user_uuid = ? AND id = ?").use { statement ->
                statement.setString(1, userUuid)
                statement.setString(2, id)
                check(statement.executeUpdate() == 1) { "Could not delete this partner." }
            }
        }
    }

    override fun soulSisters(userUuid: String, id: String): Set<String> = withDatabase {
        soulSisterIds(JdbcImportDatabase(it), userUuid, id)
    }

    override fun soulSisterLabel(userUuid: String, id: String): String? = withDatabase {
        loadSoulSisterLabel(JdbcImportDatabase(it), userUuid, id)
    }

    override fun setSoulSisterLabel(userUuid: String, id: String, label: String?) {
        withDatabase { saveSoulSisterLabel(JdbcImportDatabase(it), userUuid, id, label) }
    }

    override fun linkSoulSister(userUuid: String, id: String, alternateId: String) {
        withDatabase { linkSoulSisters(JdbcImportDatabase(it), userUuid, id, alternateId) }
    }

    override fun unlinkSoulSister(userUuid: String, id: String) {
        withDatabase { removeSoulSister(JdbcImportDatabase(it), userUuid, id) }
    }

    override fun starred(userUuid: String): String? = withDatabase { database ->
        starredPartner(JdbcImportDatabase(database), userUuid)
    }

    override fun setStarred(userUuid: String, id: String, starred: Boolean) {
        withDatabase { database -> setStarredPartner(JdbcImportDatabase(database), userUuid, id, starred) }
    }

    private fun java.sql.PreparedStatement.bindPartner(userUuid: String, partner: Partner) {
        setString(1, partner.name)
        setString(2, partner.displayName)
        setString(3, partner.age)
        setString(4, partner.race)
        setString(5, partner.gender)
        setString(6, partner.pronouns)
        setInt(7, partner.relationship.id)
        setString(8, partner.relationshipLabel)
        setString(9, partner.anniversary?.toString())
        setString(10, partner.description)
        setBytes(11, partner.avatar)
        setString(12, userUuid)
        setString(13, partner.id)
    }

    private fun ResultSet.partner(avatar: ByteArray? = null) = Partner(
        id = getString("id"),
        name = getString("name"),
        displayName = getString("display_name"),
        age = getString("age"),
        race = getString("race"),
        gender = getString("gender"),
        pronouns = getString("pronouns"),
        relationship = RelationshipType.fromId(getInt("relationship_type_id")),
        relationshipLabel = getString("relationship_label"),
        anniversary = getString("anniversary")?.let(LocalDate::parse),
        description = getString("description"),
        avatar = avatar,
    )
}
