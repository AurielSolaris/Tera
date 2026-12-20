package tera.android

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import tera.AppTheme
import tera.alarms.createAlarmsTable
import tera.alarms.createAlarmPartnersTable
import tera.SharingMode
import tera.UserProfile
import tera.partners.createPartnersTable
import tera.partners.createSoulSistersTable
import tera.partners.createSoulSisterLabelsTable
import tera.partners.createHomePartnerTable
import tera.worlds.addLoreWorldColumn
import tera.worlds.createWorldLinksTable
import tera.worlds.createWorldsTable
import tera.lore.createLoreTable
import tera.lore.addLorePartnerColumn

class AndroidProfileStore(context: Context) : SQLiteOpenHelper(context, "tera.sqlite", null, 8) {
    override fun onConfigure(db: SQLiteDatabase) {
        db.setForeignKeyConstraintsEnabled(true)
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE user_profiles (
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
            """.trimIndent()
        )
        db.execSQL(createPartnersTable)
        db.execSQL(createWorldsTable)
        db.execSQL(createLoreTable)
        db.execSQL(createWorldLinksTable)
        db.execSQL(createHomePartnerTable)
        db.execSQL(createSoulSistersTable)
        db.execSQL(createSoulSisterLabelsTable)
        db.execSQL(createAlarmsTable)
        db.execSQL(createAlarmPartnersTable)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) db.execSQL("ALTER TABLE user_profiles ADD COLUMN avatar BLOB")
        if (oldVersion < 3) db.execSQL(createPartnersTable)
        if (oldVersion < 5) {
            db.execSQL(createWorldsTable)
            if (oldVersion < 4) {
                db.execSQL(createLoreTable)
            } else {
                db.execSQL(addLoreWorldColumn)
                db.execSQL("ALTER TABLE lores ADD COLUMN source_file TEXT")
            }
            db.execSQL(createWorldLinksTable)
            db.execSQL(createHomePartnerTable)
        }
        if (oldVersion == 5) {
            db.execSQL("ALTER TABLE worlds ADD COLUMN avatar BLOB")
            db.execSQL("ALTER TABLE worlds ADD COLUMN background BLOB")
        }
        if (oldVersion < 7) {
            db.execSQL(createSoulSistersTable)
            db.execSQL(createSoulSisterLabelsTable)
        }
        if (oldVersion < 8) {
            db.execSQL(createAlarmsTable)
            db.execSQL(createAlarmPartnersTable)
        }
        if (oldVersion in 4..5) db.execSQL(addLorePartnerColumn)
    }

    fun load(): UserProfile? = readableDatabase.rawQuery(
        """
        SELECT uuid, username, age, gender, pronouns, app_theme, sharing_mode, avatar
        FROM user_profiles WHERE id = 1
        """.trimIndent(),
        null,
    ).use { row ->
        if (!row.moveToFirst()) return null
        UserProfile(
            uuid = row.getString(0),
            username = row.getString(1),
            age = if (row.isNull(2)) null else row.getInt(2),
            gender = row.getString(3),
            pronouns = row.getString(4),
            theme = AppTheme.valueOf(row.getString(5)),
            sharingMode = SharingMode.valueOf(row.getString(6)),
            avatar = row.getBlob(7),
        )
    }

    private fun profileValues(profile: UserProfile) = ContentValues().apply {
        put("username", profile.username)
        put("age", profile.age)
        put("gender", profile.gender)
        put("pronouns", profile.pronouns)
        put("avatar", profile.avatar)
        put("app_theme", profile.theme.name)
        put("sharing_mode", profile.sharingMode.name)
        put("updated_at", System.currentTimeMillis())
    }

    fun create(profile: UserProfile) {
        val values = profileValues(profile).apply {
            put("id", 1)
            put("uuid", profile.uuid)
            put("created_at", System.currentTimeMillis())
        }
        writableDatabase.insertOrThrow("user_profiles", null, values)
    }

    fun update(profile: UserProfile) {
        val rows = writableDatabase.update("user_profiles", profileValues(profile), "uuid = ?", arrayOf(profile.uuid))
        check(rows == 1) { "Could not update the local profile." }
    }
}
