package app.auriel.tera

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hosts the Flutter engine and hands it files opened from outside the app.
 *
 * Tapping a .trbz or .dexpack in a file manager delivers an ACTION_VIEW intent
 * carrying a content:// URI. Dart cannot read one of those — it is a handle
 * into another app's content provider, not a path — so the bytes are copied
 * into this app's cache here and only the resulting path crosses the channel.
 *
 * The path is held until Dart asks for it. A cold start has no engine to
 * deliver to yet, and a warm one may be mid-frame, so pulling is the only
 * ordering that works for both.
 */
class MainActivity : FlutterActivity() {

    private var channel: MethodChannel? = null

    /** The staged file waiting to be collected, if any. */
    private var pendingPath: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL,
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeOpenedFile" -> {
                        result.success(pendingPath)
                        pendingPath = null
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // The intent that launched us, if it carried a document.
        stage(intent)?.let { pendingPath = it }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val staged = stage(intent) ?: return
        pendingPath = staged
        // Only a nudge: Dart collects through takeOpenedFile either way, so
        // there is one path in and no chance of handling a file twice.
        channel?.invokeMethod("fileOpened", null)
    }

    /**
     * Copies the document [intent] points at into cache, returning its path.
     *
     * Returns null for any intent that carries no document, and for anything
     * that cannot be read — a file we cannot open is not worth crashing a
     * launch over.
     */
    private fun stage(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.action != Intent.ACTION_VIEW &&
            intent.action != Intent.ACTION_SEND
        ) {
            return null
        }

        @Suppress("DEPRECATION")
        val uri: Uri = intent.data
            ?: intent.getParcelableExtra(Intent.EXTRA_STREAM)
            ?: return null

        return try {
            // One file at a time: the previous arrival is of no further use
            // and would otherwise sit in cache until Android felt like
            // reclaiming it.
            val inbox = File(cacheDir, INBOX_DIR)
            inbox.deleteRecursively()
            inbox.mkdirs()

            val target = File(inbox, safeName(uri))
            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use(input::copyTo)
            } ?: return null
            target.absolutePath
        } catch (e: Exception) {
            null
        }
    }

    /**
     * The document's own file name where the provider offers one, since the
     * extension is how Dart tells a backup from a character pack.
     */
    private fun safeName(uri: Uri): String {
        val raw = displayName(uri) ?: uri.lastPathSegment ?: "incoming"
        val cleaned = raw.substringAfterLast('/')
            .substringAfterLast('\\')
            .replace(Regex("""[^A-Za-z0-9._-]"""), "_")
            .trimStart('.')
        return cleaned.ifEmpty { "incoming" }
    }

    private fun displayName(uri: Uri): String? {
        if (uri.scheme != "content") return null
        return try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst() && !cursor.isNull(0)) {
                    cursor.getString(0)
                } else {
                    null
                }
            }
        } catch (e: Exception) {
            null
        }
    }

    private companion object {
        const val CHANNEL = "app.auriel.tera/incoming_file"
        const val INBOX_DIR = "opened"
    }
}
