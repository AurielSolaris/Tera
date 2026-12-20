package tera.lore

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.util.zip.ZipInputStream
import javax.xml.parsers.SAXParserFactory
import org.commonmark.node.Heading
import org.commonmark.node.Node
import org.commonmark.parser.IncludeSourceSpans
import org.commonmark.parser.Parser
import org.commonmark.renderer.text.TextContentRenderer
import org.xml.sax.Attributes
import org.xml.sax.InputSource
import org.xml.sax.SAXException
import org.xml.sax.helpers.DefaultHandler

internal const val maxLoreDocumentBytes = 20 * 1024 * 1024
private const val maxImportedCharacters = 200_000

data class LoreDocumentSource(val name: String, val open: () -> InputStream)

data class LorePdfPage(val number: Int, val text: String)

internal enum class DocumentSplit(val label: String) {
    Single("One entry"),
    Heading1("Split at level 1 headings"),
    Heading2("Split at levels 1 and 2"),
    Page("One entry per PDF page"),
}

internal data class LoreDocument(
    val name: String,
    val title: String,
    val subtitle: String?,
    val timeline: String?,
    val worldName: String?,
    val content: String,
    val format: LoreFormat,
    val headings: List<DocumentHeading> = emptyList(),
    val pages: List<LorePdfPage> = emptyList(),
) {
    val splitOptions: List<DocumentSplit>
        get() = buildList {
            add(DocumentSplit.Single)
            if (headings.count { it.level == 1 } > 1) add(DocumentSplit.Heading1)
            if (headings.count { it.level <= 2 } > 1) add(DocumentSplit.Heading2)
            if (pages.size > 1) add(DocumentSplit.Page)
        }

    fun drafts(split: DocumentSplit, worldId: String?, titleOverride: String): List<LoreEntry> {
        val sections = when (split) {
            DocumentSplit.Single -> listOf(titleOverride to content)
            DocumentSplit.Page -> pages.map { "$titleOverride · page ${it.number}" to it.text }
            DocumentSplit.Heading1 -> headingSections(1, titleOverride)
            DocumentSplit.Heading2 -> headingSections(2, titleOverride)
        }
        return sections.map { (entryTitle, body) ->
            LoreEntry(
                title = entryTitle.take(120).ifBlank { title.take(120) },
                subtitle = subtitle,
                content = body,
                format = format,
                timeline = timeline,
                worldId = worldId,
                sourceFile = name,
            )
        }
    }

    private fun headingSections(level: Int, defaultTitle: String): List<Pair<String, String>> {
        val boundaries = headings.filter { it.level <= level }
        if (boundaries.isEmpty()) return listOf(defaultTitle to content)
        return buildList {
            val intro = content.substring(0, boundaries.first().start).trim()
            if (intro.isNotEmpty()) add(defaultTitle to intro)
            boundaries.forEachIndexed { index, heading ->
                val end = boundaries.getOrNull(index + 1)?.start ?: content.length
                val body = content.substring(heading.end.coerceAtMost(end), end).trim()
                add(heading.title.ifBlank { defaultTitle } to body)
            }
        }
    }
}

internal data class DocumentHeading(val level: Int, val title: String, val start: Int, val end: Int)

private val markdownParser = Parser.builder().includeSourceSpans(IncludeSourceSpans.BLOCKS).build()
private val markdownText = TextContentRenderer.builder().build()
internal fun parseLoreMarkdown(content: String): Node = markdownParser.parse(content)
internal fun plainLoreMarkdown(content: String): String = markdownText.render(parseLoreMarkdown(content)).trim()

internal fun readLoreDocument(source: LoreDocumentSource, pdf: (ByteArray) -> List<LorePdfPage>): LoreDocument {
    val extension = source.name.substringAfterLast('.', "").lowercase()
    require(extension in listOf("md", "markdown", "mdown", "txt", "text", "pdf", "docx")) {
        "Choose a Markdown, text, PDF, or DOCX file."
    }
    val bytes = source.open().use { it.readLimited(maxLoreDocumentBytes, "Choose a file up to 20 MB.") }
    val name = source.name.take(240)
    val defaultTitle = name.substringBeforeLast('.').take(120).ifBlank { "Imported lore" }
    val document = when (extension) {
        "md", "markdown", "mdown" -> readMarkdown(name, defaultTitle, decodeText(bytes))
        "pdf" -> {
            val pages = pdf(bytes).map { it.copy(text = reflowPdf(it.text)) }.filter { it.text.isNotBlank() }
            require(pages.isNotEmpty()) { "This PDF has no selectable text. Import a text version of the scan." }
            LoreDocument(name, defaultTitle, null, null, null, pages.joinToString("\n\n") { it.text },
                LoreFormat.Paragraph, pages = pages)
        }
        "docx" -> LoreDocument(name, defaultTitle, null, null, null, readDocx(bytes), LoreFormat.Paragraph)
        else -> LoreDocument(name, defaultTitle, null, null, null, decodeText(bytes).trim(), LoreFormat.Paragraph)
    }
    require(document.content.isNotBlank()) { "This document contains no readable lore." }
    require(document.content.length <= maxImportedCharacters) {
        "This document has too much text for one import. Split it into smaller files."
    }
    return document
}

private fun readMarkdown(name: String, defaultTitle: String, text: String): LoreDocument {
    require(text.length <= maxImportedCharacters) { "This Markdown file has too much text. Split it into smaller files." }
    val normalized = text.replace("\r\n", "\n").replace('\r', '\n')
    val metadata = mutableMapOf<String, String>()
    val lines = normalized.lines()
    val closing = if (lines.firstOrNull() == "---") (1 until minOf(lines.size, 100)).firstOrNull { lines[it] == "---" } else null
    val body = if (closing != null && lines.subList(1, closing).any { ':' in it }) {
        lines.subList(1, closing).forEach { line ->
            val key = line.substringBefore(':', "").trim().lowercase()
            val value = line.substringAfter(':', "").trim().trim('"', '\'')
            if (key.isNotEmpty() && value.isNotEmpty()) metadata[key] = value
        }
        lines.drop(closing + 1).joinToString("\n").trim()
    } else {
        normalized.trim()
    }
    val headings = buildList {
        var node = parseLoreMarkdown(body).firstChild
        while (node != null) {
            if (node is Heading) {
                val spans = node.sourceSpans
                val start = spans.firstOrNull()?.inputIndex
                val last = spans.lastOrNull()
                if (start != null && last != null) {
                    add(DocumentHeading(node.level, markdownText.render(node).trim(), start, last.inputIndex + last.length))
                }
            }
            node = node.next
        }
    }
    return LoreDocument(
        name, metadata["title"] ?: headings.firstOrNull { it.level == 1 }?.title ?: defaultTitle,
        metadata["subtitle"] ?: metadata["description"], metadata["date"] ?: metadata["timeline"] ?: metadata["when"],
        metadata["world"], body, LoreFormat.Markdown, headings,
    )
}

private fun readDocx(bytes: ByteArray): String {
    val xml = ZipInputStream(ByteArrayInputStream(bytes)).use { zip ->
        var entry = zip.nextEntry
        val buffer = ByteArray(8192)
        var skipped = 0
        var entries = 0
        while (entry != null && entry.name != "word/document.xml") {
            require(++entries <= 2_000) { "This DOCX contains too many archive entries." }
            while (true) {
                val count = zip.read(buffer)
                if (count < 0) break
                skipped += count
                require(skipped <= 32 * 1024 * 1024) { "This DOCX is too large to unpack." }
            }
            entry = zip.nextEntry
        }
        require(entry != null && !entry.isDirectory) { "The DOCX is missing its document text." }
        zip.readLimited(8 * 1024 * 1024, "This DOCX contains too much document text.")
    }
    require(!xml.decodeToString().replace("\u0000", "").contains("<!DOCTYPE", ignoreCase = true)) {
        "This DOCX contains an unsupported XML declaration."
    }
    val text = StringBuilder()
    val parser = SAXParserFactory.newInstance().apply { isNamespaceAware = true }.newSAXParser()
    val wordNamespace = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
    val strictNamespace = "http://purl.oclc.org/ooxml/wordprocessingml/main"
    var inText = false
    val handler = object : DefaultHandler() {
        override fun resolveEntity(publicId: String?, systemId: String?): InputSource {
            throw SAXException("External XML entities are unsupported.")
        }

        override fun startElement(uri: String, localName: String, qName: String, attributes: Attributes) {
            if (uri == wordNamespace || uri == strictNamespace) {
                when (localName) {
                    "t" -> inText = true
                    "tab" -> text.append('\t')
                    "br", "cr" -> text.append('\n')
                }
            }
        }

        override fun characters(ch: CharArray, start: Int, length: Int) {
            if (inText) {
                if (text.length + length > maxImportedCharacters) throw SAXException("This DOCX contains too much text.")
                text.append(ch, start, length)
            }
        }

        override fun endElement(uri: String, localName: String, qName: String) {
            if (uri == wordNamespace || uri == strictNamespace) {
                when (localName) {
                    "t" -> inText = false
                    "p" -> text.append("\n\n")
                }
            }
        }
    }
    parser.parse(ByteArrayInputStream(xml), handler)
    return text.toString().trim()
}

private fun decodeText(bytes: ByteArray): String =
    runCatching {
        Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes)).toString()
    }.getOrElse { bytes.toString(Charsets.ISO_8859_1) }.removePrefix("\uFEFF")

private fun reflowPdf(text: String): String = text.trim().split(Regex("\\r?\\n\\s*\\r?\\n")).joinToString("\n\n") { paragraph ->
    paragraph.replace(Regex("(?<=\\p{L})-\\r?\\n(?=\\p{L})"), "")
        .replace(Regex("\\s*\\r?\\n\\s*"), " ").trim()
}

private fun InputStream.readLimited(limit: Int, message: String): ByteArray {
    val output = ByteArrayOutputStream()
    val buffer = ByteArray(8192)
    var total = 0
    while (true) {
        val count = read(buffer)
        if (count < 0) break
        total += count
        require(total <= limit) { message }
        output.write(buffer, 0, count)
    }
    return output.toByteArray()
}
