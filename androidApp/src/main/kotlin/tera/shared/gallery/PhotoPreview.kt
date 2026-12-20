package tera.gallery

internal const val MaxPreviewBytes = 900 * 1024

/** Keep a preview small enough for a single Android SQLite row. */
internal fun boundedPreview(maxEdge: Int, encode: (Int) -> ByteArray): ByteArray {
    for (edge in listOf(maxEdge, 640, 448).distinct().filter { it <= maxEdge }) {
        val png = encode(edge)
        if (png.size <= MaxPreviewBytes) return png
    }
    error("Could not fit the preview within its storage limit.")
}
