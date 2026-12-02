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
import tera.lore.SqlLoreStore
import tera.lore.createLoreTable
import java.util.prefs.Preferences
import tera.materials.TeraMaterial

fun main() {
    val path = Path.of(System.getProperty("user.home"), ".tera-compose", "tera.sqlite")
    val store = ProfileStore(path)
    val partners = DesktopPartnerStore(path)
    val lore = SqlLoreStore {
        val database = DriverManager.getConnection("jdbc:sqlite:$path")
        try {
            database.createStatement().use { statement ->
                statement.execute("PRAGMA foreign_keys = ON")
                statement.executeUpdate(createLoreTable)
            }
            JdbcImportDatabase(database)
        } catch (error: Exception) {
            database.close()
            throw error
        }
    }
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
                lore = lore,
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
