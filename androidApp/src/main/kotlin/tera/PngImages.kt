package tera.android

import android.content.ContentResolver
import android.net.Uri
import java.io.ByteArrayOutputStream
import java.io.IOException

/** Normalizes an Android-supported image to a static, 8-bit sRGB PNG. */
internal object PngImages {
    private const val MaxInputBytes = 32 * 1024 * 1024

    init {
        System.loadLibrary("tera_image")
    }

    /** Run on an I/O dispatcher. By default, the source dimensions are preserved. */
    fun convert(resolver: ContentResolver, uri: Uri, maxEdge: Int = 0): ByteArray =
        convert(read(resolver, uri), maxEdge)

    fun read(resolver: ContentResolver, uri: Uri): ByteArray =
        resolver.openInputStream(uri)?.use { input ->
            val buffer = ByteArray(16 * 1024)
            val bytes = ByteArrayOutputStream()
            while (true) {
                val count = input.read(buffer)
                if (count == -1) break
                if (count > MaxInputBytes - bytes.size()) throw IOException("Image exceeds 32 MiB.")
                bytes.write(buffer, 0, count)
            }
            bytes.toByteArray()
        } ?: throw IOException("Could not open the selected image.")

    fun convert(source: ByteArray, maxEdge: Int = 0): ByteArray {
        require(maxEdge >= 0)
        return encodeNative(source, maxEdge)
    }

    private external fun encodeNative(source: ByteArray, maxEdge: Int): ByteArray
}
