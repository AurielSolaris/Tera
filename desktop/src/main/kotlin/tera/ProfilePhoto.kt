package tera

import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.graphics.toComposeImageBitmap
import java.awt.EventQueue
import java.io.ByteArrayOutputStream
import javax.imageio.ImageIO
import javax.swing.JFileChooser
import javax.swing.filechooser.FileNameExtensionFilter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.jetbrains.skia.Image
import tera.gallery.boundedPreview

fun decodeProfilePhoto(bytes: ByteArray) = Image.makeFromEncoded(bytes).use { it.toComposeImageBitmap() }

@Composable
fun rememberProfilePhotoPicker(onResult: (Result<ByteArray>) -> Unit, maxEdge: Int = 384): () -> Unit {
    val scope = rememberCoroutineScope()
    return {
        EventQueue.invokeLater {
            val chooser = JFileChooser().apply {
                fileFilter = FileNameExtensionFilter("Images", "jpg", "jpeg", "png", "gif", "bmp")
            }
            if (chooser.showOpenDialog(null) == JFileChooser.APPROVE_OPTION) {
                scope.launch {
                    val result = withContext(Dispatchers.IO) {
                        runCatching {
                            val file = chooser.selectedFile
                            val source = ImageIO.createImageInputStream(file).use { stream ->
                                requireNotNull(stream)
                                val readers = ImageIO.getImageReaders(stream)
                                check(readers.hasNext()) { "Could not read image." }
                                val reader = readers.next()
                                try {
                                    reader.input = stream
                                    val sample = (maxOf(reader.getWidth(0), reader.getHeight(0)) / (maxEdge * 2))
                                        .coerceAtLeast(1)
                                    val options = reader.defaultReadParam
                                    options.setSourceSubsampling(sample, sample, 0, 0)
                                    reader.read(0, options)
                                } finally {
                                    reader.dispose()
                                }
                            }
                            boundedPreview(maxEdge) { edge ->
                                ByteArrayOutputStream().use { buffer ->
                                    check(ImageIO.write(scalePreview(source, edge), "png", buffer))
                                    buffer.toByteArray()
                                }
                            }
                        }
                    }
                    onResult(result)
                }
            }
        }
    }
}
