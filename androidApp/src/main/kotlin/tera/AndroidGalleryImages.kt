package tera.android

import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import tera.gallery.GalleryPng

@Composable
internal fun rememberGalleryPicker(onImages: (List<() -> GalleryPng>) -> Unit): () -> Unit {
    val resolver = LocalContext.current.contentResolver
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia()) { files ->
        if (files.isNotEmpty()) {
            onImages(files.map { uri ->
                {
                    val source = PngImages.read(resolver, uri)
                    val thumbnail = PngImages.convert(source, maxEdge = 192)
                    GalleryPng(PngImages.convert(source), thumbnail)
                }
            })
        }
    }
    return { picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
}

internal fun decodeGalleryPhoto(bytes: ByteArray) = BitmapFactory.Options().let { options ->
    options.inJustDecodeBounds = true
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
    options.inJustDecodeBounds = false
    options.inSampleSize = 1
    while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 1800) {
        options.inSampleSize *= 2
    }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)?.asImageBitmap()
}
