package tera.android

import android.content.Context
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts.OpenDocument
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.io.MemoryUsageSetting
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.text.PDFTextStripper
import java.io.ByteArrayInputStream
import tera.lore.LoreDocumentSource
import tera.lore.LorePdfPage

@Composable
fun rememberLoreDocumentPicker(onFile: (LoreDocumentSource) -> Unit): () -> Unit {
    val resolver = LocalContext.current.contentResolver
    val picker = rememberLauncherForActivityResult(OpenDocument()) { uri ->
        if (uri != null) {
            val name = runCatching {
                resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                }
            }.getOrNull() ?: uri.lastPathSegment.orEmpty().substringAfterLast('/')
            onFile(LoreDocumentSource(name) { requireNotNull(resolver.openInputStream(uri)) })
        }
    }
    return { picker.launch(arrayOf("*/*")) }
}

fun readLorePdf(context: Context, bytes: ByteArray): List<LorePdfPage> {
    PDFBoxResourceLoader.init(context.applicationContext)
    val document = try {
        PDDocument.load(
            ByteArrayInputStream(bytes),
            MemoryUsageSetting.setupMixed(8L * 1024 * 1024, 128L * 1024 * 1024).setTempDir(context.cacheDir),
        )
    } catch (_: InvalidPasswordException) {
        throw IllegalArgumentException("Remove the PDF password and try again.")
    }
    return document.use {
        require(!it.isEncrypted) { "Remove the PDF password and try again." }
        require(it.numberOfPages <= 200) { "Choose a PDF with at most 200 pages." }
        val stripper = PDFTextStripper().apply { sortByPosition = true }
        var characters = 0
        (1..it.numberOfPages).map { page ->
            stripper.startPage = page
            stripper.endPage = page
            val text = stripper.getText(it)
            characters += text.length
            require(characters <= 200_000) { "This PDF has too much text. Split it into smaller files." }
            LorePdfPage(page, text)
        }
    }
}
