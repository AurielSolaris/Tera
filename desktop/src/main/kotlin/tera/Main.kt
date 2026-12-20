package tera

import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.platform.Font
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.application
import androidx.compose.ui.window.rememberWindowState
import java.nio.file.Path
import java.sql.DriverManager
import tera.alarms.AlarmStore
import tera.alarms.createAlarmsTable
import tera.alarms.createAlarmPartnersTable
import tera.lore.SqlLoreStore
import tera.lore.createLoreTable
import tera.lore.addLorePartnerColumn
import tera.partners.createPartnersTable
import tera.worlds.SqlWorldStore
import tera.worlds.addLoreWorldColumn
import tera.worlds.createWorldLinksTable
import tera.worlds.createWorldsTable
import java.util.prefs.Preferences
import tera.materials.TeraMaterial
import tera.chat.ChatStore
import tera.gallery.GalleryStore

fun main() {
    val path = Path.of(System.getProperty("user.home"), ".tera-compose", "tera.sqlite")
    val store = ProfileStore(path)
    val partners = DesktopPartnerStore(path)
    val libraryLock = Any()
    var libraryReady = false
    val openLibrary = {
        val database = DriverManager.getConnection("jdbc:sqlite:$path")
        try {
            database.createStatement().use { it.execute("PRAGMA foreign_keys = ON") }
            synchronized(libraryLock) {
                if (!libraryReady) {
                    database.autoCommit = false
                    database.createStatement().use { statement ->
                        statement.executeUpdate(createPartnersTable)
                        statement.executeUpdate(createAlarmsTable)
                        statement.executeUpdate(createAlarmPartnersTable)
                        statement.executeUpdate(createWorldsTable)
                        statement.executeUpdate(createLoreTable)
                        val names = statement.executeQuery("PRAGMA table_info(lores)").use { rows ->
                            buildSet { while (rows.next()) add(rows.getString("name")) }
                        }
                        if ("world_id" !in names) statement.executeUpdate(addLoreWorldColumn)
                        if ("source_file" !in names) statement.executeUpdate("ALTER TABLE lores ADD COLUMN source_file TEXT")
                        if ("partner_id" !in names) statement.executeUpdate(addLorePartnerColumn)
                        val worldColumns = statement.executeQuery("PRAGMA table_info(worlds)").use { rows ->
                            buildSet { while (rows.next()) add(rows.getString("name")) }
                        }
                        if ("avatar" !in worldColumns) statement.executeUpdate("ALTER TABLE worlds ADD COLUMN avatar BLOB")
                        if ("background" !in worldColumns) statement.executeUpdate("ALTER TABLE worlds ADD COLUMN background BLOB")
                        statement.executeUpdate(createWorldLinksTable)
                    }
                    database.commit()
                    database.autoCommit = true
                    libraryReady = true
                }
            }
            JdbcImportDatabase(database)
        } catch (error: Exception) {
            database.close()
            throw error
        }
    }
    val alarms = AlarmStore(openLibrary)
    val chats = ChatStore(openLibrary, DesktopChatSecrets(path.resolveSibling("chat-credentials")))
    val galleries = GalleryStore(openLibrary)
    val lore = SqlLoreStore(openLibrary)
    val worlds = SqlWorldStore(openLibrary)
    val backupImporter = DesktopBackupImporter(path)
    val initialProfile = runCatching { store.load() }
    val preferences = Preferences.userRoot().node("app/auriel/tera/appearance")
    application {
        Window(
            onCloseRequest = ::exitApplication,
            title = "Tera",
            icon = painterResource("tera-256.png"),
            state = rememberWindowState(width = 760.dp, height = 780.dp),
        ) {
            TeraApp(
                initialProfile,
                store::create,
                onUpdate = store::update,
                partners = partners,
                alarms = alarms,
                chats = chats,
                galleries = galleries,
                pickGalleryImages = { onImages -> rememberGalleryPicker(onImages) },
                decodeGalleryPhoto = ::decodeProfilePhoto,
                buildGalleryPreview = ::makeGalleryPreview,
                partnerPhotoPicker = { onResult -> rememberProfilePhotoPicker(onResult, maxEdge = 960) },
                alarmControls = { androidx.compose.material.Text("Desktop alarms ring while Tera is open.") },
                alarmTonePicker = { tone, select -> DesktopAlarmTonePicker(tone, select) },
                alarmMonitor = { DesktopAlarmMonitor(alarms, it) },
                lore = lore,
                worlds = worlds,
                pickLoreDocument = { onFile -> rememberLoreDocumentPicker(onFile) },
                extractLorePdf = ::readLorePdf,
                backupImporter = backupImporter,
                pickBackupFile = { onFile -> rememberBackupPicker(onFile) },
                decodePhoto = ::decodeProfilePhoto,
                photoPicker = { onResult -> rememberProfilePhotoPicker(onResult) },
                headingFont = FontFamily(
                    Font("font/eb_garamond.ttf"),
                    Font(
                        "font/eb_garamond.ttf", FontWeight.Medium,
                        variationSettings = FontVariation.Settings(FontVariation.weight(500)),
                    ),
                ),
                bodyFont = FontFamily(Font("font/open_sans.ttf")),
                initialMaterial = TeraMaterial.fromKey(preferences.get("material", null)),
                onMaterialChange = { preferences.put("material", it.key) },
                initialMode = ColorMode.fromKey(preferences.get("color_mode", null)),
                onModeChange = { preferences.put("color_mode", it.key) },
                initialTheme = AppTheme.entries.firstOrNull { it.name == preferences.get("palette", null) },
                onThemeChange = { preferences.put("palette", it.name) },
            )
        }
    }
}
