package tera.backup

import com.google.gson.JsonParser
import java.io.InputStream
import java.nio.file.Files
import java.nio.file.Path
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import java.util.zip.ZipFile
import tera.AppTheme
import tera.SharingMode
import tera.UserProfile
import tera.partners.RelationshipType

interface ImportRow {
    fun text(column: String): String?
    fun number(column: String): Long?
    fun blob(column: String): ByteArray?
}

interface ImportDatabase : AutoCloseable {
    fun query(sql: String, args: List<String> = emptyList(), read: (ImportRow) -> Unit)
    fun insert(sql: String, values: List<Any?>): Boolean
    fun transaction(action: () -> Unit)
}

interface BackupImporter {
    fun prepare(open: () -> InputStream): PreparedBackup
    fun apply(backup: PreparedBackup): ImportResult
}

data class ImportResult(val addedPartners: Int, val skippedPartners: Int, val importedProfile: UserProfile?)

class PreparedBackup internal constructor(
    internal val path: Path,
    val username: String,
    val partnerCount: Int,
) : AutoCloseable {
    override fun close() {
        Files.deleteIfExists(path)
    }
}

internal fun prepareBackup(
    directory: Path,
    open: () -> InputStream,
    sourceDatabase: (Path) -> ImportDatabase,
): PreparedBackup {
    Files.createDirectories(directory)
    val input = Files.createTempFile(directory, "tera-import-", ".source")
    val database = Files.createTempFile(directory, "tera-import-", ".db")
    try {
        open().use { source -> Files.newOutputStream(input).use { source.copyTo(it) } }
        val header = Files.newInputStream(input).use { it.readPrefix(16) }
        if (header.contentEquals("SQLite format 3\u0000".encodeToByteArray())) {
            Files.move(input, database, java.nio.file.StandardCopyOption.REPLACE_EXISTING)
        } else {
            ZipFile(input.toFile()).use { zip ->
                val files = zip.entries().asSequence().filter { !it.isDirectory }.toList()
                fun entry(name: String) = checkNotNull(files.singleOrNull { it.name == name }) {
                    "The archive must contain one $name file."
                }
                val manifestBytes = zip.getInputStream(entry("manifest.json")).use { it.readPrefix(65_537) }
                check(manifestBytes.size <= 65_536) { "The backup manifest is too large." }
                val manifest = runCatching {
                    JsonParser.parseString(manifestBytes.decodeToString()).asJsonObject
                }.getOrNull()
                check(manifest?.get("magic")?.asString == "tera-backup" && manifest["formatVersion"]?.asInt == 1) {
                    "Unsupported Tera backup format."
                }
                zip.getInputStream(entry("tera.db")).use { snapshot ->
                    Files.newOutputStream(database).use { snapshot.copyTo(it) }
                }
            }
        }
        sourceDatabase(database).use { source ->
            check(source.first("PRAGMA integrity_check(1)") { it.text("integrity_check") } == "ok") {
                "The backup database failed its integrity check."
            }
            val profile = readProfile(source)
            check(source.columns("partners").containsAll(listOf("id", "user_uuid", "name"))) {
                "The file doesn't contain a Tera partner table."
            }
            val count = source.first(
                "SELECT COUNT(*) AS total FROM partners WHERE user_uuid = ?", listOf(profile.uuid)
            ) { it.number("total") } ?: 0L
            return PreparedBackup(database, profile.username, count.toInt())
        }
    } catch (error: Throwable) {
        Files.deleteIfExists(database)
        throw error
    } finally {
        Files.deleteIfExists(input)
    }
}

private data class LegacyProfile(
    val uuid: String,
    val username: String,
    val age: Long?,
    val gender: String?,
    val pronouns: String?,
    val theme: String,
    val sharing: String,
    val created: Long,
)

private fun readProfile(source: ImportDatabase): LegacyProfile {
    val columns = source.columns("user_profiles")
    check(columns.containsAll(listOf("id", "uuid", "username", "app_theme", "sharing_mode"))) {
        "The file doesn't contain a Tera profile."
    }
    return checkNotNull(source.first(
        "SELECT ${columns.project("uuid", "username", "age", "gender", "pronouns", "app_theme", "sharing_mode", "created_at")} " +
            "FROM user_profiles ORDER BY id LIMIT 1"
    ) { row ->
        LegacyProfile(
            uuid = checkNotNull(row.text("uuid")?.takeIf { it.isNotBlank() }),
            username = checkNotNull(row.text("username")?.takeIf { it.isNotBlank() }),
            age = row.number("age"),
            gender = row.text("gender"),
            pronouns = row.text("pronouns"),
            theme = AppTheme.entries.firstOrNull { it.name == row.text("app_theme") }?.name
                ?: AppTheme.sapphireMist.name,
            sharing = SharingMode.entries.firstOrNull { it.name == row.text("sharing_mode") }?.name
                ?: SharingMode.partial.name,
            created = row.number("created_at") ?: System.currentTimeMillis(),
        )
    }) { "The backup doesn't contain a saved profile." }
}

internal fun importBackup(source: ImportDatabase, target: ImportDatabase): ImportResult {
    val profile = readProfile(source)
    val columns = source.columns("partners")
    check(columns.containsAll(listOf("id", "user_uuid", "name"))) { "The file doesn't contain a Tera partner table." }
    val existingUuid = target.first("SELECT uuid FROM user_profiles ORDER BY id LIMIT 1") { it.text("uuid") }
    val owner = existingUuid ?: profile.uuid
    if (existingUuid == null) {
        check(target.insert(
            """
            INSERT INTO user_profiles (id, uuid, username, age, gender, pronouns, app_theme, sharing_mode, created_at, updated_at)
            VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """.trimIndent(),
            listOf(owner, profile.username, profile.age, profile.gender, profile.pronouns, profile.theme, profile.sharing,
                profile.created, System.currentTimeMillis()),
        ))
    }

    val customTypes = mutableMapOf<Long, String>()
    if (source.columns("relationship_types").containsAll(listOf("id", "name"))) {
        source.query("SELECT id, name FROM relationship_types WHERE id > 6") {
            val name = it.text("name")
            if (name != null) customTypes[it.number("id") ?: 0] = name
        }
    }
    val fields = columns.project(
        "id", "name", "display_name", "age", "race", "gender", "pronouns", "description", "avatar",
        "relationship_type_id", "relationship_label", "anniversary", "variant_name", "created_at",
    )
    var added = 0
    var skipped = 0
    source.query("SELECT $fields FROM partners WHERE user_uuid = ? ORDER BY id", listOf(profile.uuid)) { row ->
        val legacyId = checkNotNull(row.text("id"))
        val id = UUID.nameUUIDFromBytes("tera-flutter\u0000$owner\u0000${profile.uuid}\u0000$legacyId".encodeToByteArray()).toString()
        val name = checkNotNull(row.text("name")?.trim()?.takeIf { it.isNotEmpty() })
        val variant = row.text("variant_name")?.takeIf { it.isNotBlank() }
        val displayName = row.text("display_name")?.takeIf { it.isNotBlank() }
        val title = variant?.let { "${displayName ?: name} ($it)" } ?: displayName
        val typeId = row.number("relationship_type_id") ?: 1
        val label = row.text("relationship_label")?.takeIf { it.isNotBlank() } ?: customTypes[typeId]
        val date = row.number("anniversary")?.let {
            Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).toLocalDate().toString()
        }
        val inserted = target.insert(
            """
            INSERT INTO partners (id, user_uuid, name, display_name, age, race, gender, pronouns, relationship_type_id,
                relationship_label, anniversary, description, avatar, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO NOTHING
            """.trimIndent(),
            listOf(id, owner, name, title, row.text("age"), row.text("race"), row.text("gender"), row.text("pronouns"),
                RelationshipType.fromId(typeId.toInt()).id, label, date, descriptionText(row.text("description")),
                row.blob("avatar"), row.number("created_at") ?: System.currentTimeMillis()),
        )
        if (inserted) added++ else skipped++
    }
    val importedProfile = if (existingUuid != null) null else UserProfile(
        uuid = profile.uuid,
        username = profile.username,
        age = profile.age?.toInt(),
        gender = profile.gender,
        pronouns = profile.pronouns,
        theme = AppTheme.valueOf(profile.theme),
        sharingMode = SharingMode.valueOf(profile.sharing),
    )
    return ImportResult(added, skipped, importedProfile)
}

private fun descriptionText(description: String?): String {
    if (description.isNullOrBlank()) return ""
    return runCatching {
        val operations = JsonParser.parseString(description).asJsonArray
        buildString {
            for (operation in operations) {
                val inserted = operation.asJsonObject.get("insert") ?: continue
                if (inserted.isJsonPrimitive && inserted.asJsonPrimitive.isString) append(inserted.asString)
            }
        }.trim()
    }.getOrDefault(description)
}

private fun ImportDatabase.columns(table: String): Set<String> = buildSet {
    query("PRAGMA table_info($table)") { row -> row.text("name")?.let(::add) }
}

private fun Set<String>.project(vararg columns: String) =
    columns.joinToString { if (it in this) it else "NULL AS $it" }

private fun <T> ImportDatabase.first(sql: String, args: List<String> = emptyList(), map: (ImportRow) -> T): T? {
    var result: T? = null
    query(sql, args) { if (result == null) result = map(it) }
    return result
}


private fun InputStream.readPrefix(limit: Int): ByteArray {
    val buffer = ByteArray(limit)
    var total = 0
    while (total < limit) {
        val count = read(buffer, total, limit - total)
        if (count == -1) break
        total += count
    }
    return buffer.copyOf(total)
}
