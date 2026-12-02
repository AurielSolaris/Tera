package tera

import java.nio.file.Files
import java.nio.file.Path
import java.sql.DriverManager

class ProfileStore(private val path: Path) {
    private fun connect() = DriverManager.getConnection("jdbc:sqlite:$path")

    fun load(): UserProfile? {
        if (Files.notExists(path)) return null
        return connect().use { connection ->
            connection.createStatement().use { statement ->
                if (!statement.executeQuery(
                        "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'user_profiles'"
                    ).use { it.next() }
                ) return null

                val hasAvatarColumn = statement.executeQuery(
                    "SELECT 1 FROM pragma_table_info('user_profiles') WHERE name = 'avatar'"
                ).use { it.next() }
                statement.executeQuery("SELECT * FROM user_profiles WHERE id = 1").use { row ->
                    if (!row.next()) return null
                    UserProfile(
                        uuid = row.getString("uuid"),
                        username = row.getString("username"),
                        age = row.getInt("age").let { if (row.wasNull()) null else it },
                        gender = row.getString("gender"),
                        pronouns = row.getString("pronouns"),
                        theme = AppTheme.valueOf(row.getString("app_theme")),
                        sharingMode = SharingMode.valueOf(row.getString("sharing_mode")),
                        avatar = if (hasAvatarColumn) row.getBytes("avatar") else null,
                    )
                }
            }
        }
    }

    fun create(profile: UserProfile) {
        Files.createDirectories(path.toAbsolutePath().parent)
        connect().use { connection ->
            connection.autoCommit = false
            connection.createStatement().use { statement ->
                statement.executeUpdate(createDesktopProfilesTable)
            }
            connection.prepareStatement(
                """
                INSERT INTO user_profiles
                    (id, uuid, username, age, gender, pronouns, app_theme, sharing_mode, created_at, updated_at)
                VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """.trimIndent()
            ).use { statement ->
                val now = System.currentTimeMillis()
                statement.setString(1, profile.uuid)
                statement.setString(2, profile.username)
                statement.setObject(3, profile.age)
                statement.setString(4, profile.gender)
                statement.setString(5, profile.pronouns)
                statement.setString(6, profile.theme.name)
                statement.setString(7, profile.sharingMode.name)
                statement.setLong(8, now)
                statement.setLong(9, now)
                statement.executeUpdate()
            }
            connection.commit()
        }
    }
    fun update(profile: UserProfile) {
        connect().use { connection ->
            connection.autoCommit = false
            connection.createStatement().use { statement ->
                val hasAvatarColumn = statement.executeQuery(
                    "SELECT 1 FROM pragma_table_info('user_profiles') WHERE name = 'avatar'"
                ).use { it.next() }
                if (!hasAvatarColumn) statement.executeUpdate("ALTER TABLE user_profiles ADD COLUMN avatar BLOB")
            }
            connection.prepareStatement(
                """
                UPDATE user_profiles
                SET username = ?, age = ?, gender = ?, pronouns = ?, avatar = ?, sharing_mode = ?, updated_at = ?
                WHERE uuid = ?
                """.trimIndent()
            ).use { statement ->
                statement.setString(1, profile.username)
                statement.setObject(2, profile.age)
                statement.setString(3, profile.gender)
                statement.setString(4, profile.pronouns)
                statement.setBytes(5, profile.avatar)
                statement.setString(6, profile.sharingMode.name)
                statement.setLong(7, System.currentTimeMillis())
                statement.setString(8, profile.uuid)
                check(statement.executeUpdate() == 1) { "Could not update the local profile." }
            }
            connection.commit()
        }
    }
}

internal const val createDesktopProfilesTable = """
CREATE TABLE IF NOT EXISTS user_profiles (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    uuid TEXT NOT NULL UNIQUE,
    username TEXT NOT NULL,
    age INTEGER,
    gender TEXT,
    pronouns TEXT,
    avatar BLOB,
    app_theme TEXT NOT NULL,
    sharing_mode TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
)

"""
