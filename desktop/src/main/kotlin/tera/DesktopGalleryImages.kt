package tera

import androidx.compose.runtime.Composable
import java.awt.EventQueue
import java.awt.RenderingHints
import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import javax.imageio.ImageIO
import javax.swing.JFileChooser
import javax.swing.filechooser.FileNameExtensionFilter
import tera.gallery.GalleryPng
import tera.gallery.boundedPreview

@Composable
internal fun rememberGalleryPicker(onImages: (List<() -> GalleryPng>) -> Unit): () -> Unit = {
    EventQueue.invokeLater {
        val picker = JFileChooser().apply {
            isMultiSelectionEnabled = true
            fileFilter = FileNameExtensionFilter("Images", "jpg", "jpeg", "png", "gif", "bmp", "wbmp", "tif", "tiff")
        }
        if (picker.showOpenDialog(null) == JFileChooser.APPROVE_OPTION) {
            onImages(picker.selectedFiles.map { file ->
                {
                    check(file.length() in 1..(32L * 1024 * 1024)) { "Select an image between 1 byte and 32 MiB." }
                    val image = ImageIO.createImageInputStream(file).use { stream ->
                        val readers = ImageIO.getImageReaders(stream)
                        check(readers.hasNext()) { "Unsupported image." }
                        val reader = readers.next()
                        try {
                            reader.input = stream
                            check(reader.getWidth(0).toLong() * reader.getHeight(0) <= 24_000_000) {
                                "Image exceeds the 24-megapixel PNG limit."
                            }
                            reader.read(0)
                        } finally {
                            reader.dispose()
                        }
                    }
                    GalleryPng(png(image), png(scalePreview(image, 192)))
                }
            })
        }
    }
}

internal fun makeGalleryPreview(bytes: ByteArray): ByteArray =
    ImageIO.createImageInputStream(bytes.inputStream()).use { stream ->
        val reader = ImageIO.getImageReaders(stream).next()
        val image = try {
            reader.input = stream
            val options = reader.defaultReadParam
            val largest = maxOf(reader.getWidth(0), reader.getHeight(0))
            val sample = (largest / 1680).coerceAtLeast(1)
            options.setSourceSubsampling(sample, sample, 0, 0)
            reader.read(0, options)
        } finally {
            reader.dispose()
        }
        boundedPreview(840) { png(scalePreview(image, it)) }
    }

internal fun scalePreview(image: BufferedImage, edge: Int): BufferedImage {
    val largest = maxOf(image.width, image.height)
    if (largest <= edge) return image
    return BufferedImage(
        (image.width * edge / largest).coerceAtLeast(1),
        (image.height * edge / largest).coerceAtLeast(1),
        BufferedImage.TYPE_INT_ARGB,
    ).also {
        val graphics = it.createGraphics()
        try {
            graphics.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BICUBIC)
            graphics.drawImage(image, 0, 0, it.width, it.height, null)
        } finally {
            graphics.dispose()
        }
    }
}

private fun png(image: BufferedImage): ByteArray = ByteArrayOutputStream().use {
    check(ImageIO.write(image, "png", it)) { "Could not encode PNG." }
    it.toByteArray()
}
