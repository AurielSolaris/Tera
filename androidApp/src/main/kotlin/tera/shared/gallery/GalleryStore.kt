package tera.gallery

import java.util.UUID
import tera.backup.ImportDatabase

internal const val DefaultGalleryName = "{{partnername}}-{{int_index}}"
internal enum class ImageNameMode { Default, Manual, Template }

internal data class GalleryImage(
    val id: String,
    val index: Long,
    val mode: ImageNameMode,
    val name: String,
) {
    fun displayName(partnerName: String, defaultTemplate: String): String = when (mode) {
        ImageNameMode.Manual -> name
        ImageNameMode.Default -> galleryName(defaultTemplate, partnerName, index)
        ImageNameMode.Template -> galleryName(name, partnerName, index)
    }
}

data class GalleryPng(val image: ByteArray, val thumbnail: ByteArray)

private val placeholder = Regex("\\{\\{([a-zA-Z_]+)\\}\\}")

internal fun galleryName(template: String, partnerName: String, index: Long): String =
    placeholder.replace(template) {
        when (it.groupValues[1]) {
            "partnername" -> partnerName
            "int_index" -> index.toString()
            "alpha_index" -> alphabeticalIndex(index)
            else -> it.value
        }
    }

internal fun validGalleryTemplate(template: String): Boolean =
    template.isNotBlank() && !placeholder.replace(template, "").let { "{{" in it || "}}" in it } &&
        placeholder.findAll(template).all { it.groupValues[1] in setOf("partnername", "int_index", "alpha_index") }

private fun alphabeticalIndex(index: Long): String {
    require(index > 0)
    var remaining = index
    return buildString {
        while (remaining > 0) {
            remaining--
            append('A' + (remaining % 26).toInt())
            remaining /= 26
        }
    }.reversed()
}

class GalleryStore(private val open: () -> ImportDatabase) {
    private var ready = false

    @Synchronized
    private fun database(): ImportDatabase {
        val db = open()
        if (!ready) {
            try {
                db.transaction {
                    for (schema in schemas) db.insert(schema, emptyList())
                }
                ready = true
            } catch (failure: Exception) {
                db.close()
                throw failure
            }
        }
        return db
    }

    internal fun list(owner: String, partner: String): List<GalleryImage> = database().use { db ->
        buildList {
            db.query("""
                SELECT i.id, i.number, i.name_mode, i.name FROM gallery_images i JOIN partners p ON p.id = i.partner_id
                WHERE p.user_uuid = ? AND i.partner_id = ? ORDER BY i.number
            """.trimIndent(), listOf(owner, partner)) {
                add(GalleryImage(checkNotNull(it.text("id")), checkNotNull(it.number("number")),
                    ImageNameMode.valueOf(checkNotNull(it.text("name_mode"))), it.text("name").orEmpty()))
            }
        }
    }

    internal fun nameTemplate(owner: String, partner: String): String = database().use { db ->
        var template = DefaultGalleryName
        db.query("""
            SELECT g.name_template FROM partner_galleries g JOIN partners p ON p.id = g.partner_id
            WHERE p.user_uuid = ? AND p.id = ?
        """.trimIndent(), listOf(owner, partner)) { template = it.text("name_template") ?: DefaultGalleryName }
        template
    }

    internal fun setTemplate(owner: String, partner: String, template: String) {
        require(validGalleryTemplate(template))
        database().use { db ->
            db.insert("""
                INSERT INTO partner_galleries (partner_id, name_template) SELECT id, ? FROM partners
                WHERE user_uuid = ? AND id = ?
                ON CONFLICT(partner_id) DO UPDATE SET name_template = excluded.name_template
            """.trimIndent(), listOf(template.trim(), owner, partner))
        }
    }

    internal fun add(owner: String, partner: String, png: GalleryPng) {
        require(png.image.isNotEmpty() && png.thumbnail.isNotEmpty() && png.thumbnail.size <= ChunkBytes)
        val id = UUID.randomUUID().toString()
        database().use { db ->
            db.transaction {
                db.insert("""
                    INSERT INTO partner_galleries (partner_id, name_template) SELECT id, ? FROM partners
                    WHERE user_uuid = ? AND id = ? ON CONFLICT(partner_id) DO NOTHING
                """.trimIndent(), listOf(DefaultGalleryName, owner, partner))
                check(db.insert("""
                    UPDATE partner_galleries SET last_number = last_number + 1
                    WHERE partner_id IN (SELECT id FROM partners WHERE user_uuid = ? AND id = ?)
                """.trimIndent(), listOf(owner, partner))) { "The partner is no longer available." }
                check(db.insert("""
                    INSERT INTO gallery_images (id, partner_id, number, name_mode, name, thumbnail, png_size)
                    SELECT ?, partner_id, last_number, ?, '', ?, ? FROM partner_galleries WHERE partner_id = ?
                """.trimIndent(), listOf(id, ImageNameMode.Default.name, png.thumbnail, png.image.size, partner)))
                var offset = 0
                while (offset < png.image.size) {
                    val end = minOf(offset + ChunkBytes, png.image.size)
                    check(db.insert("INSERT INTO gallery_image_chunks (image_id, position, png) VALUES (?, ?, ?)",
                        listOf(id, offset / ChunkBytes, png.image.copyOfRange(offset, end))))
                    offset = end
                }
            }
        }
    }

    internal fun load(owner: String, partner: String, id: String, thumbnail: Boolean): ByteArray? =
        database().use { db ->
            val params = listOf(owner, partner, id)
            if (thumbnail) {
                var result: ByteArray? = null
                db.query("""
                    SELECT i.thumbnail FROM gallery_images i JOIN partners p ON p.id = i.partner_id
                    WHERE p.user_uuid = ? AND i.partner_id = ? AND i.id = ?
                """.trimIndent(), params) { result = it.blob("thumbnail") }
                result
            } else {
                var output: ByteArray? = null
                var offset = 0
                db.query("""
                    SELECT c.png, i.png_size FROM gallery_image_chunks c JOIN gallery_images i ON i.id = c.image_id
                    JOIN partners p ON p.id = i.partner_id
                    WHERE p.user_uuid = ? AND i.partner_id = ? AND i.id = ? ORDER BY c.position
                """.trimIndent(), params) {
                    val bytes = output ?: ByteArray(checkNotNull(it.number("png_size")).toInt()).also { output = it }
                    val chunk = checkNotNull(it.blob("png"))
                    check(chunk.size <= bytes.size - offset) { "Image data is inconsistent." }
                    chunk.copyInto(bytes, offset)
                    offset += chunk.size
                }
                output?.also { check(offset == it.size) { "Image data is incomplete." } }
            }
        }

    internal fun preview(owner: String, partner: String, id: String): ByteArray? = database().use { db ->
        var preview: ByteArray? = null
        db.query("""
            SELECT v.png FROM gallery_previews v JOIN gallery_images i ON i.id = v.image_id
            JOIN partners p ON p.id = i.partner_id
            WHERE p.user_uuid = ? AND i.partner_id = ? AND i.id = ?
        """.trimIndent(), listOf(owner, partner, id)) { preview = it.blob("png") }
        preview
    }

    internal fun storePreview(owner: String, partner: String, id: String, png: ByteArray) {
        require(png.size in 1..MaxPreviewBytes)
        database().use {
            it.insert("""
                INSERT INTO gallery_previews (image_id, png)
                SELECT i.id, ? FROM gallery_images i JOIN partners p ON p.id = i.partner_id
                WHERE p.user_uuid = ? AND i.partner_id = ? AND i.id = ?
                ON CONFLICT(image_id) DO NOTHING
            """.trimIndent(), listOf(png, owner, partner, id))
        }
    }

    internal fun rename(owner: String, partner: String, id: String, mode: ImageNameMode, name: String) {
        require(mode == ImageNameMode.Default || name.isNotBlank())
        require(mode != ImageNameMode.Template || validGalleryTemplate(name))
        database().use {
            check(it.insert("""
                UPDATE gallery_images SET name_mode = ?, name = ?
                WHERE id = ? AND partner_id IN (SELECT id FROM partners WHERE user_uuid = ? AND id = ?)
            """.trimIndent(), listOf(mode.name, if (mode == ImageNameMode.Default) "" else name.trim(), id, owner, partner)))
        }
    }

    internal fun delete(owner: String, partner: String, id: String) {
        database().use {
            it.insert("""
                DELETE FROM gallery_images
                WHERE id = ? AND partner_id IN (SELECT id FROM partners WHERE user_uuid = ? AND id = ?)
            """.trimIndent(), listOf(id, owner, partner))
        }
    }

    private companion object {
        // Keep rows small enough for Android's CursorWindow even with large full-resolution PNGs.
        const val ChunkBytes = 256 * 1024
        val schemas = listOf(
            """
            CREATE TABLE IF NOT EXISTS partner_galleries (
                partner_id TEXT PRIMARY KEY REFERENCES partners(id) ON DELETE CASCADE,
                last_number INTEGER NOT NULL DEFAULT 0, name_template TEXT NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS gallery_images (
                id TEXT PRIMARY KEY, partner_id TEXT NOT NULL REFERENCES partner_galleries(partner_id) ON DELETE CASCADE,
                number INTEGER NOT NULL, name_mode TEXT NOT NULL, name TEXT NOT NULL, thumbnail BLOB NOT NULL,
                png_size INTEGER NOT NULL,
                UNIQUE(partner_id, number)
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS gallery_previews (
                image_id TEXT PRIMARY KEY REFERENCES gallery_images(id) ON DELETE CASCADE, png BLOB NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS gallery_image_chunks (
                image_id TEXT NOT NULL REFERENCES gallery_images(id) ON DELETE CASCADE,
                position INTEGER NOT NULL, png BLOB NOT NULL, PRIMARY KEY(image_id, position)
            )
            """,
        )
    }
}
