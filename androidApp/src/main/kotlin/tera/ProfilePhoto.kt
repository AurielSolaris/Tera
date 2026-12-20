package tera.android

import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.Dispatchers
import tera.gallery.boundedPreview
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

fun decodeProfilePhoto(bytes: ByteArray) =
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()

@Composable
fun rememberProfilePhotoPicker(onResult: (Result<ByteArray>) -> Unit, maxEdge: Int = 384): () -> Unit {
    val resolver = LocalContext.current.contentResolver
    val scope = rememberCoroutineScope()
    val picker = rememberLauncherForActivityResult(PickVisualMedia()) { uri ->
        if (uri != null) {
            scope.launch {
                val result = withContext(Dispatchers.IO) {
                    runCatching {
                        val source = PngImages.read(resolver, uri)
                        boundedPreview(maxEdge) { edge -> PngImages.convert(source, maxEdge = edge) }
                    }
                }
                onResult(result)
            }
        }
    }
    return { picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly)) }
}
