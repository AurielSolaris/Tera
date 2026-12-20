package tera.android

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.core.content.IntentCompat
import java.io.File
import java.io.InputStream
import tera.AppTheme
import tera.ColorMode
import tera.TeraApp
import tera.chat.ChatStore
import tera.gallery.GalleryStore
import tera.lore.SqlLoreStore
import tera.worlds.SqlWorldStore
import tera.materials.TeraMaterial

class MainActivity : ComponentActivity() {
    private class IncomingBackup(val uri: Uri, val open: () -> InputStream)
    private var alarmPermissionRevision by mutableStateOf(0)
    private var incomingBackup by mutableStateOf<IncomingBackup?>(null)

    @OptIn(ExperimentalTextApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = if (savedInstanceState == null) {
            backupUri(intent)
        } else {
            savedInstanceState.getString("incoming_backup")?.let(Uri::parse)
        }
        receiveBackup(uri)
        val preferences = getSharedPreferences("appearance", MODE_PRIVATE)
        val mode = ColorMode.fromKey(preferences.getString("color_mode", null))
        applySystemBars(mode)
        val initialProfile = runCatching {
            AndroidProfileStore(applicationContext).use { it.load() }
        }
        val partners = AndroidPartnerStore(applicationContext)
        val openLibrary = { AndroidImportDatabase(AndroidProfileStore(applicationContext).writableDatabase, true) }
        val alarms = androidAlarmStore(applicationContext)
        val chats = ChatStore(openLibrary, AndroidChatSecrets(applicationContext))
        val galleries = GalleryStore(openLibrary)
        val lore = SqlLoreStore(openLibrary)
        val worlds = SqlWorldStore(openLibrary)
        val backupImporter = AndroidBackupImporter(applicationContext)
        setContent {
            TeraApp(
                initialProfile,
                onSave = { profile -> AndroidProfileStore(applicationContext).use { it.create(profile) } },
                onUpdate = { profile -> AndroidProfileStore(applicationContext).use { it.update(profile) } },
                partners = partners,
                alarms = alarms,
                chats = chats,
                galleries = galleries,
                pickGalleryImages = { onImages -> rememberGalleryPicker(onImages) },
                decodeGalleryPhoto = ::decodeGalleryPhoto,
                buildGalleryPreview = ::makeGalleryPreview,
                partnerPhotoPicker = { onResult -> rememberProfilePhotoPicker(onResult, maxEdge = 960) },
                alarmsChanged = { refreshAndroidAlarms(applicationContext, reset = true) },
                alarmControls = {
                    androidx.compose.runtime.key(alarmPermissionRevision) { AndroidAlarmControls(this) }
                },
                alarmTonePicker = { tone, select -> AndroidAlarmTonePicker(this, tone, select) },
                alarmTimePicker = { time, select -> AndroidAlarmTimePicker(this, time, select) },
                lore = lore,
                worlds = worlds,
                pickLoreDocument = { onFile -> rememberLoreDocumentPicker(onFile) },
                extractLorePdf = { readLorePdf(applicationContext, it) },
                backupImporter = backupImporter,
                pickBackupFile = { onFile -> rememberBackupPicker(onFile) },
                externalBackup = incomingBackup?.open,
                onExternalBackupClosed = { incomingBackup = null },
                decodePhoto = ::decodeProfilePhoto,
                photoPicker = { onResult -> rememberProfilePhotoPicker(onResult) },
                headingFont = FontFamily(
                    Font(R.font.eb_garamond),
                    Font(
                        R.font.eb_garamond, FontWeight.Medium,
                        variationSettings = FontVariation.Settings(FontVariation.weight(500)),
                    ),
                ),
                bodyFont = FontFamily(Font(R.font.open_sans)),
                modifier = Modifier.safeDrawingPadding(),
                initialMaterial = TeraMaterial.fromKey(preferences.getString("material", null)),
                onMaterialChange = { preferences.edit().putString("material", it.key).apply() },
                initialMode = mode,
                onModeChange = {
                    preferences.edit().putString("color_mode", it.key).apply()
                    applySystemBars(it)
                },
                initialTheme = AppTheme.entries.firstOrNull { it.name == preferences.getString("palette", null) },
                onThemeChange = { preferences.edit().putString("palette", it.name).apply() },
                handleBack = { enabled, onBack -> BackHandler(enabled, onBack) },
            )
        }
    }

    override fun onResume() {
        super.onResume()
        alarmPermissionRevision++
        refreshAndroidAlarms(applicationContext)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        backupUri(intent)?.let(::receiveBackup)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString("incoming_backup", incomingBackup?.uri?.toString())
    }

    private fun backupUri(intent: Intent): Uri? = when (intent.action) {
        Intent.ACTION_VIEW -> intent.data
        Intent.ACTION_SEND -> IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)
            ?: intent.clipData?.takeIf { it.itemCount == 1 }?.getItemAt(0)?.uri
        else -> null
    }

    private fun receiveBackup(uri: Uri?) {
        if (uri == null || uri.scheme !in listOf("content", "file")) return
        incomingBackup = IncomingBackup(uri) {
            if (uri.scheme == "file") {
                val file = File(requireNotNull(uri.path)).canonicalFile
                val sharedStorage = Environment.getExternalStorageDirectory().canonicalFile.toPath()
                require(file.toPath().startsWith(sharedStorage)) { "File is outside shared storage." }
                file.inputStream()
            } else {
                requireNotNull(contentResolver.openInputStream(uri))
            }
        }
    }

    private fun applySystemBars(mode: ColorMode) {
        val transparent = android.graphics.Color.TRANSPARENT
        val style = when (mode) {
            ColorMode.Light -> SystemBarStyle.light(transparent, transparent)
            ColorMode.Dark -> SystemBarStyle.dark(transparent)
        }
        enableEdgeToEdge(statusBarStyle = style, navigationBarStyle = style)
    }
}
