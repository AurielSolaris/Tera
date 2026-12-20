package tera

import androidx.compose.runtime.Composable
import java.awt.EventQueue
import java.io.ByteArrayInputStream
import java.nio.file.Files
import javax.swing.JFileChooser
import javax.swing.filechooser.FileNameExtensionFilter
import org.apache.pdfbox.io.MemoryUsageSetting
import org.apache.pdfbox.pdmodel.PDDocument
import org.apache.pdfbox.pdmodel.encryption.InvalidPasswordException
import org.apache.pdfbox.text.PDFTextStripper
import tera.lore.LoreDocumentSource
import tera.lore.LorePdfPage

@Composable
fun rememberLoreDocumentPicker(onFile: (LoreDocumentSource) -> Unit): () -> Unit = {
    EventQueue.invokeLater {
        val chooser = JFileChooser().apply {
            fileFilter = FileNameExtensionFilter("Lore documents", "md", "markdown", "mdown", "txt", "text", "pdf", "docx")
        }
        if (chooser.showOpenDialog(null) == JFileChooser.APPROVE_OPTION) {
            val path = chooser.selectedFile.toPath()
            onFile(LoreDocumentSource(path.fileName.toString()) { Files.newInputStream(path) })
        }
    }
}

fun readLorePdf(bytes: ByteArray): List<LorePdfPage> {
    val document = try {
        PDDocument.load(ByteArrayInputStream(bytes), MemoryUsageSetting.setupMixed(8L * 1024 * 1024, 128L * 1024 * 1024))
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
