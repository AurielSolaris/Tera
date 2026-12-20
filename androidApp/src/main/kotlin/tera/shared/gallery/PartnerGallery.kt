package tera.gallery

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.BackIcon
import tera.PartnerAction
import tera.partners.PartnerStore

@OptIn(ExperimentalMaterialApi::class)
@Composable
internal fun PartnerGallery(
    owner: String,
    partner: String,
    partners: PartnerStore,
    store: GalleryStore,
    pick: @Composable ((List<() -> GalleryPng>) -> Unit) -> () -> Unit,
    decode: (ByteArray) -> ImageBitmap?,
    buildPreview: (ByteArray) -> ByteArray,
    handleBack: @Composable (Boolean, () -> Unit) -> Unit,
    modifier: Modifier = Modifier,
) {
    var revision by remember { mutableIntStateOf(0) }
    var selected by rememberSaveable { mutableStateOf<String?>(null) }
    var editDefault by rememberSaveable { mutableStateOf(false) }
    var editName by rememberSaveable { mutableStateOf(false) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val result by produceState<Result<GalleryContents>?>(null, owner, partner, revision) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                val title = checkNotNull(partners.load(owner, partner)) { "Partner unavailable." }.title
                GalleryContents(title, store.nameTemplate(owner, partner), store.list(owner, partner))
            }
        }
    }

    val addImages = pick { sources ->
        if (!busy && sources.isNotEmpty()) {
            busy = true
            error = null
            scope.launch {
                try {
                    var failed = 0
                    for (source in sources) {
                        try {
                            withContext(Dispatchers.IO) { store.add(owner, partner, source()) }
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (_: Exception) {
                            failed++
                        }
                        revision++
                    }
                    if (failed > 0) error = "Could not import $failed of ${sources.size} images."
                } finally {
                    busy = false
                }
            }
        }
    }

    fun change(action: () -> Unit, after: () -> Unit) {
        if (busy) return
        busy = true
        error = null
        scope.launch {
            try {
                withContext(Dispatchers.IO) { action() }
                revision++
                after()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                error = "Could not update the gallery."
            } finally {
                busy = false
            }
        }
    }

    handleBack(selected != null) { selected = null }
    val loaded = result?.getOrNull()
    if (loaded == null) {
        Column(modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(if (result == null) "Loading gallery…" else "Could not open the gallery.")
            if (result?.isFailure == true) TextButton(onClick = { revision++ }) { Text("Retry") }
        }
        return
    }

    val image = loaded.images.firstOrNull { it.id == selected }
    val closeImage = {
        error = null
        selected = null
    }
    Column(modifier.padding(horizontal = 16.dp)) {
        if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
        error?.let { Text(it, Modifier.padding(vertical = 8.dp), color = MaterialTheme.colors.error) }
        if (image == null) {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(136.dp),
                contentPadding = PaddingValues(vertical = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(loaded.partnerName, style = MaterialTheme.typography.h5)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(onClick = addImages, enabled = !busy, shape = CircleShape,
                                modifier = Modifier.heightIn(min = 48.dp)) { Text("Add images") }
                            OutlinedButton(onClick = { editDefault = true }, enabled = !busy, shape = CircleShape,
                                modifier = Modifier.heightIn(min = 48.dp)) { Text("Naming") }
                        }
                        if (loaded.images.isEmpty()) Text("This gallery is empty.")
                    }
                }
                items(loaded.images, key = { it.id }) { item ->
                    val name = item.displayName(loaded.partnerName, loaded.template)
                    Card(onClick = { selected = item.id }, shape = RoundedCornerShape(14.dp)) {
                        Column {
                            GalleryPicture(owner, partner, item.id, store, decode, buildPreview, thumbnail = true,
                                modifier = Modifier.fillMaxWidth().aspectRatio(1f), scale = ContentScale.Crop)
                            Text(name, Modifier.padding(10.dp), maxLines = 2, overflow = TextOverflow.Ellipsis,
                                style = MaterialTheme.typography.body2)
                        }
                    }
                }
            }
        } else {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PartnerAction(BackIcon, "Back to gallery", onClick = closeImage)
                    Text(image.displayName(loaded.partnerName, loaded.template), style = MaterialTheme.typography.h6)
                }
                GalleryPicture(owner, partner, image.id, store, decode, buildPreview, thumbnail = false,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 160.dp, max = 540.dp), scale = ContentScale.Fit)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(onClick = { editName = true }, enabled = !busy) { Text("Rename") }
                    TextButton(onClick = { confirmDelete = true }, enabled = !busy) {
                        Text("Delete", color = MaterialTheme.colors.error)
                    }
                }
            }
        }
    }

    if (editDefault) {
        NamingDialog(loaded, null, busy, dismiss = { editDefault = false }) { _, name ->
            change({ store.setTemplate(owner, partner, name) }) { editDefault = false }
        }
    }
    if (editName && image != null) {
        NamingDialog(loaded, image, busy, dismiss = { editName = false }) { mode, name ->
            change({ store.rename(owner, partner, image.id, mode, name) }) { editName = false }
        }
    }
    if (confirmDelete && image != null) {
        AlertDialog(
            onDismissRequest = { if (!busy) confirmDelete = false },
            title = { Text("Delete image?") },
            text = { Text(image.displayName(loaded.partnerName, loaded.template)) },
            confirmButton = {
                TextButton(enabled = !busy, onClick = {
                    change({ store.delete(owner, partner, image.id) }) {
                        confirmDelete = false
                        closeImage()
                    }
                }) { Text("Delete") }
            },
            dismissButton = { TextButton(enabled = !busy, onClick = { confirmDelete = false }) { Text("Cancel") } },
        )
    }
}

private data class GalleryContents(val partnerName: String, val template: String, val images: List<GalleryImage>)

private val previewDispatcher = Dispatchers.IO.limitedParallelism(1)

@Composable
private fun GalleryPicture(
    owner: String, partner: String, id: String, store: GalleryStore, decode: (ByteArray) -> ImageBitmap?,
    buildPreview: (ByteArray) -> ByteArray, thumbnail: Boolean, modifier: Modifier, scale: ContentScale,
) {
    val result by produceState<Result<ImageBitmap?>?>(null, owner, partner, id, thumbnail) {
        if (!thumbnail) {
            value = withContext(Dispatchers.IO) { runCatching { store.load(owner, partner, id, false)?.let(decode) } }
            return@produceState
        }
        val cached = withContext(Dispatchers.IO) { runCatching { store.preview(owner, partner, id)?.let(decode) } }.getOrNull()
        if (cached != null) {
            value = Result.success(cached)
            return@produceState
        }
        value = withContext(Dispatchers.IO) { runCatching { store.load(owner, partner, id, true)?.let(decode) } }
        val detailed = withContext(previewDispatcher) {
            runCatching {
                val original = store.load(owner, partner, id, false) ?: return@runCatching null
                val png = buildPreview(original)
                val bitmap = decode(png)
                if (bitmap != null) store.storePreview(owner, partner, id, png)
                bitmap
            }
        }.getOrNull()
        if (detailed != null) value = Result.success(detailed)
    }
    val image = result?.getOrNull()
    if (image != null) {
        val painter = remember(image) { BitmapPainter(image, filterQuality = FilterQuality.High) }
        Image(painter, null, modifier, contentScale = scale)
    } else {
        Box(modifier.background(MaterialTheme.colors.surface), contentAlignment = Alignment.Center) {
            if (result == null) CircularProgressIndicator(Modifier.size(24.dp))
            else Text("Image unavailable", style = MaterialTheme.typography.caption)
        }
    }
}

@Composable
private fun NamingDialog(
    contents: GalleryContents,
    item: GalleryImage?,
    busy: Boolean,
    dismiss: () -> Unit,
    save: (ImageNameMode, String) -> Unit,
) {
    var mode by rememberSaveable(item?.id) { mutableStateOf(item?.mode ?: ImageNameMode.Template) }
    var manual by rememberSaveable(item?.id) { mutableStateOf(item?.displayName(contents.partnerName, contents.template).orEmpty()) }
    var template by rememberSaveable(item?.id) { mutableStateOf(item?.takeIf { it.mode == ImageNameMode.Template }?.name ?: contents.template) }
    val effectiveTemplate = if (mode == ImageNameMode.Default) contents.template else template
    val valid = when (mode) {
        ImageNameMode.Default -> true
        ImageNameMode.Manual -> manual.isNotBlank()
        ImageNameMode.Template -> validGalleryTemplate(template)
    }
    AlertDialog(
        onDismissRequest = { if (!busy) dismiss() },
        title = { Text(if (item == null) "Gallery naming" else "Rename image") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (item != null) {
                    for ((value, label) in listOf(ImageNameMode.Default to "Gallery default",
                        ImageNameMode.Manual to "Custom name", ImageNameMode.Template to "Custom template")) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            RadioButton(mode == value, onClick = { mode = value }, enabled = !busy)
                            Text(label)
                        }
                    }
                } else {
                    Text("Applies to images that use the gallery default.", style = MaterialTheme.typography.body2)
                }
                if (mode == ImageNameMode.Manual) {
                    OutlinedTextField(manual, { if (it.length <= 120) manual = it }, label = { Text("Image name") },
                        singleLine = true, isError = !valid)
                } else {
                    if (mode == ImageNameMode.Template) {
                        OutlinedTextField(template, { if (it.length <= 120) template = it }, label = { Text("Name template") },
                            singleLine = true, isError = !valid)
                        Text("{{partnername}} · Partner name\n{{int_index}} · 1, 2, 3…\n{{alpha_index}} · A, B, … Z, AA…",
                            style = MaterialTheme.typography.caption)
                        if (item == null) TextButton(onClick = { template = DefaultGalleryName }) { Text("Reset template") }
                    }
                    if (valid) Text(galleryName(effectiveTemplate, contents.partnerName, item?.index ?: 1),
                        style = MaterialTheme.typography.subtitle1)
                }
            }
        },
        confirmButton = {
            TextButton(enabled = valid && !busy, onClick = {
                save(mode, if (mode == ImageNameMode.Manual) manual else template)
            }) { Text("Save") }
        },
        dismissButton = { TextButton(enabled = !busy, onClick = dismiss) { Text("Cancel") } },
    )
}
