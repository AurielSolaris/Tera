package tera

import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.graphics.toComposeImageBitmap
import java.awt.EventQueue
import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import javax.imageio.ImageIO
import javax.swing.JFileChooser
import javax.swing.filechooser.FileNameExtensionFilter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.jetbrains.skia.Image
import kotlin.math.roundToInt

fun decodeProfilePhoto(bytes: ByteArray) = Image.makeFromEncoded(bytes).use { it.toComposeImageBitmap() }

@Composable
fun rememberProfilePhotoPicker(onResult: (Result<ByteArray>) -> Unit): () -> Unit {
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
                                    val sample = (maxOf(reader.getWidth(0), reader.getHeight(0)) / 384)
                                        .coerceAtLeast(1)
                                    val options = reader.defaultReadParam
                                    options.setSourceSubsampling(sample, sample, 0, 0)
                                    reader.read(0, options)
                                } finally {
                                    reader.dispose()
                                }
                            }
                            val scale = minOf(1.0, 384.0 / maxOf(source.width, source.height))
                            val target = BufferedImage(
                                (source.width * scale).roundToInt().coerceAtLeast(1),
                                (source.height * scale).roundToInt().coerceAtLeast(1),
                                BufferedImage.TYPE_INT_ARGB,
                            )
                            val draw = target.createGraphics()
                            try {
                                draw.drawImage(source, 0, 0, target.width, target.height, null)
                            } finally {
                                draw.dispose()
                            }
                            ByteArrayOutputStream().use { buffer ->
                                check(ImageIO.write(target, "png", buffer))
                                buffer.toByteArray()
                            }
                        }
                    }
                    onResult(result)
                }
            }
        }
    }
}
