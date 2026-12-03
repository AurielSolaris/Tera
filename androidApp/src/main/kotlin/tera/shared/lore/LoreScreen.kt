package tera.lore

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.BackIcon
import tera.Choice
import tera.DeleteIcon
import tera.EditIcon
import tera.PartnerAction
import tera.ProfileError
import tera.ProfileField
import tera.partners.PartnerStore
import tera.partners.PartnerSummary
import tera.worlds.World
import tera.worlds.WorldScreen
import tera.worlds.WorldStore

@Composable
internal fun LoreScreen(
    store: LoreStore,
    worlds: WorldStore,
    partners: PartnerStore,
    userUuid: String,
    initialWorldId: String?,
    initialLoreId: String?,
    openPartner: (String, String) -> Unit,
    pickDocument: @Composable ((LoreDocumentSource) -> Unit) -> () -> Unit,
    extractPdf: (ByteArray) -> List<LorePdfPage>,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    photoPicker: @Composable ((Result<ByteArray>) -> Unit) -> () -> Unit,
    handleBack: @Composable (Boolean, () -> Unit) -> Unit,
    modifier: Modifier = Modifier,
) {
    var selected by rememberSaveable { mutableStateOf(initialLoreId) }
    var editing by rememberSaveable { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    var confirmingDelete by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var worldOpen by rememberSaveable { mutableStateOf(initialWorldId != null) }
    var worldId by rememberSaveable { mutableStateOf(initialWorldId) }
    var importOpen by rememberSaveable { mutableStateOf(false) }
    var worldRevision by remember { mutableIntStateOf(0) }
    val worldList by produceState<List<World>>(emptyList(), userUuid, worldRevision) {
        value = withContext(Dispatchers.IO) { runCatching { worlds.list(userUuid) }.getOrDefault(emptyList()) }
    }
    val partnerList by produceState<List<PartnerSummary>>(emptyList(), userUuid) {
        value = withContext(Dispatchers.IO) { runCatching { partners.list(userUuid) }.getOrDefault(emptyList()) }
    }
    val openWorld: (String?) -> Unit = {
        selected = null
        editing = false
        worldId = it
        worldOpen = true
    }
    val scope = rememberCoroutineScope()
    val closePage = {
        if (!busy) {
            if (editing) editing = false else selected = null
            error = null
        }
    }
    handleBack(selected != null || editing, closePage)

    val id = selected
    if (id == null && !editing && worldOpen) {
        WorldScreen(
            worldId, userUuid, worlds, partners, store, handleBack,
            close = { worldOpen = false; worldId = null },
            changed = { worldId = it; worldRevision++ },
            writeLore = { editing = true },
            openLore = { selected = it },
            importLore = { importOpen = true },
            openPartner = { partnerId -> worldId?.let { openPartner(partnerId, it) } },
            decodePhoto = decodePhoto,
            photoPicker = photoPicker,
            modifier = modifier,
        )
    } else if (id == null && !editing) {
        LoreLibrary(
            store, userUuid, revision, worldList,
            add = { editing = true }, open = { selected = it },
            openWorld = openWorld, importLore = { importOpen = true }, modifier = modifier,
        )
    } else {
        val result by produceState<Result<LoreEntry?>?>(null, id, revision) {
            value = withContext(Dispatchers.IO) { runCatching { id?.let { store.load(userUuid, it) } } }
        }
        val loaded = result
        val entry = loaded?.getOrNull()
        key(id, editing) {
            Column(
                modifier.verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    PartnerAction(BackIcon, if (editing && id != null) "Back to lore entry" else "Back to lore", onClick = closePage)
                    Spacer(Modifier.weight(1f))
                    if (!editing && entry != null) {
                        PartnerAction(EditIcon, "Edit lore", onClick = { error = null; editing = true })
                        PartnerAction(
                            DeleteIcon, "Delete lore", tint = MaterialTheme.colors.error,
                            onClick = { if (!busy) confirmingDelete = true },
                        )
                    }
                }
                error?.let { ProfileError(it) }
                when {
                    id != null && loaded == null -> Text("Loading entry…")
                    loaded?.isFailure == true -> {
                        ProfileError("Could not load this lore entry.")
                        TextButton(onClick = { revision++ }) { Text("Retry") }
                    }
                    id != null && entry == null -> Text("This lore entry could not be found.")
                    editing -> LoreEditor(entry, busy, worldList, partnerList, worldId) { draft ->
                        busy = true
                        error = null
                        scope.launch {
                            val saved = withContext(Dispatchers.IO) { runCatching { store.save(userUuid, draft) } }
                            busy = false
                            if (saved.isSuccess) {
                                editing = false
                                selected = draft.id
                                revision++
                            } else {
                                error = "Could not save this lore entry. Try again."
                            }
                        }
                    }
                    entry != null -> {
                        Text(entry.title, style = MaterialTheme.typography.h4)
                        entry.subtitle?.let { Text(it, style = MaterialTheme.typography.subtitle1) }
                        entry.timeline?.let { Text(it, style = MaterialTheme.typography.body2) }
                        entry.sourceFile?.let { Text("Imported from $it", style = MaterialTheme.typography.caption) }
                        entry.partnerName?.let { Text("Character · $it", style = MaterialTheme.typography.body2) }
                        if (entry.worldId != null && entry.worldName != null) {
                            TextButton(onClick = { openWorld(entry.worldId) }) { Text("World · ${entry.worldName}") }
                        }
                        TextButton(
                            enabled = !busy,
                            onClick = {
                                busy = true
                                error = null
                                scope.launch {
                                    val result = withContext(Dispatchers.IO) {
                                        runCatching { store.setPinned(userUuid, entry.id, !entry.pinned) }
                                    }
                                    busy = false
                                    if (result.isSuccess) revision++ else error = "Could not change this entry’s pin."
                                }
                            },
                        ) { Text(if (entry.pinned) "Unpin" else "Pin") }
                        if (entry.format == LoreFormat.Bullets) {
                            entry.content.lineSequence().filter { it.isNotBlank() }.forEach { bullet ->
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Text("•")
                                    Text(bullet, modifier = Modifier.weight(1f))
                                }
                            }
                        } else if (entry.format == LoreFormat.Markdown) {
                            MarkdownLore(entry.content)
                        } else if (entry.content.isNotBlank()) {
                            Text(entry.content, style = MaterialTheme.typography.body1)
                        }
                    }
                }
            }
        }
        if (confirmingDelete && entry != null) {
            AlertDialog(
                onDismissRequest = { if (!busy) confirmingDelete = false },
                title = { Text("Delete lore entry?") },
                text = { Text("This permanently removes “${entry.title}” from your library.") },
                confirmButton = {
                    TextButton(
                        enabled = !busy,
                        colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colors.error),
                        onClick = {
                            busy = true
                            error = null
                            scope.launch {
                                val deleted = withContext(Dispatchers.IO) { runCatching { store.delete(userUuid, entry.id) } }
                                busy = false
                                confirmingDelete = false
                                if (deleted.isSuccess) {
                                    selected = null
                                    revision++
                                } else {
                                    error = "Could not delete this lore entry. Try again."
                                }
                            }
                        },
                    ) { Text(if (busy) "Deleting…" else "Delete") }
                },
                dismissButton = { TextButton(onClick = { confirmingDelete = false }, enabled = !busy) { Text("Cancel") } },
            )
        }
    }
    if (importOpen) {
        LoreDocumentDialog(userUuid, store, worldList, partnerList, worldId, pickDocument, extractPdf, close = { importOpen = false }) {
            importOpen = false
            revision++
            if (it.size == 1) selected = it.single().id
        }
    }

}

@OptIn(ExperimentalMaterialApi::class)
@Composable
private fun LoreLibrary(
    store: LoreStore,
    userUuid: String,
    revision: Int,
    worlds: List<World>,
    add: () -> Unit,
    open: (String) -> Unit,
    openWorld: (String?) -> Unit,
    importLore: () -> Unit,
    modifier: Modifier,
) {
    var search by rememberSaveable { mutableStateOf("") }
    var retry by remember { mutableIntStateOf(0) }
    val result by produceState<Result<List<LoreEntry>>?>(null, userUuid, revision, retry) {
        value = withContext(Dispatchers.IO) { runCatching { store.list(userUuid) } }
    }
    val loaded = result
    val entries = loaded?.getOrNull().orEmpty()
    val needle = search.trim()
    val visible = entries.filter { it.title.contains(needle, ignoreCase = true) || it.subtitle.orEmpty().contains(needle, ignoreCase = true) }
    val colors = MaterialTheme.colors

    LazyColumn(
        modifier,
        contentPadding = PaddingValues(horizontal = 24.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                if (maxWidth >= 600.dp && LocalDensity.current.fontScale < 1.3f) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        LoreLibraryActions(add, importLore, { openWorld(null) }, Modifier.weight(1f))
                    }
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        LoreLibraryActions(add, importLore, { openWorld(null) }, Modifier.fillMaxWidth())
                    }
                }
            }
        }
        if (worlds.isNotEmpty()) {
            item { Text("Worlds", style = MaterialTheme.typography.h5) }
            items(worlds, key = { "world-${it.id}" }) { world ->
                Card(
                    onClick = { openWorld(world.id) },
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(18.dp),
                    border = BorderStroke(1.dp, colors.onSurface.copy(alpha = 0.45f)),
                    elevation = 0.dp,
                ) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(world.name, style = MaterialTheme.typography.h6)
                        world.subtitle?.let { Text(it, style = MaterialTheme.typography.body2) }
                    }
                }
            }
            item { Text("Lore entries", style = MaterialTheme.typography.h5) }
        }
        if (entries.isNotEmpty()) {
            item { ProfileField("Search lore by title", search, { search = it }, RoundedCornerShape(12.dp)) }
        }
        when {
            loaded == null -> item { Text("Loading lore…") }
            loaded.isFailure -> item {
                ProfileError("Could not load your lore.")
                TextButton(onClick = { retry++ }) { Text("Retry") }
            }
            entries.isEmpty() -> item { Text("Your lore library is empty.") }
            visible.isEmpty() -> item { Text("No lore matches this search.") }
            else -> items(visible, key = { it.id }) { entry ->
                Card(
                    onClick = { open(entry.id) },
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(18.dp),
                    border = BorderStroke(1.dp, colors.onSurface.copy(alpha = 0.45f)),
                    elevation = 0.dp,
                ) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        if (entry.pinned) Text("Pinned", style = MaterialTheme.typography.caption)
                        Text(entry.title, style = MaterialTheme.typography.h6)
                        entry.subtitle?.let { Text(it, style = MaterialTheme.typography.subtitle2) }
                        entry.worldName?.let { Text(it, style = MaterialTheme.typography.caption) }
                        entry.partnerName?.let { Text(it, style = MaterialTheme.typography.caption) }
                        if (entry.content.isNotBlank()) {
                            val preview = if (entry.format == LoreFormat.Bullets) {
                                entry.content.lineSequence().filter { it.isNotBlank() }.take(2).joinToString("\n") { "• $it" }
                            } else if (entry.format == LoreFormat.Markdown) {
                                remember(entry.content) { plainLoreMarkdown(entry.content) }
                            } else {
                                entry.content
                            }
                            Text(preview, maxLines = 3, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LoreLibraryActions(add: () -> Unit, importDocument: () -> Unit, createWorld: () -> Unit, modifier: Modifier) {
    val action = modifier.heightIn(min = 48.dp)
    Button(add, action) { Text("Add lore") }
    OutlinedButton(importDocument, action) { Text("Import document") }
    OutlinedButton(createWorld, action) { Text("Create world") }
}

@Composable
private fun LoreEditor(
    initial: LoreEntry?,
    busy: Boolean,
    worlds: List<World>,
    partners: List<PartnerSummary>,
    initialWorldId: String?,
    save: (LoreEntry) -> Unit,
) {
    var title by rememberSaveable { mutableStateOf(initial?.title.orEmpty()) }
    var subtitle by rememberSaveable { mutableStateOf(initial?.subtitle.orEmpty()) }
    var timeline by rememberSaveable { mutableStateOf(initial?.timeline.orEmpty()) }
    var format by rememberSaveable { mutableStateOf(initial?.format ?: LoreFormat.Paragraph) }
    var content by rememberSaveable { mutableStateOf(initial?.content.orEmpty()) }
    var selectedWorld by rememberSaveable { mutableStateOf(if (initial == null) initialWorldId else initial.worldId) }
    var selectedPartner by rememberSaveable { mutableStateOf(initial?.partnerId) }
    var attempted by rememberSaveable { mutableStateOf(false) }
    val shape = RoundedCornerShape(12.dp)
    val validTitle = title.trim().length in 1..120
    val paragraphs = content.trim()
    val bullets = remember(content) { content.lineSequence().map(String::trim).filter(String::isNotEmpty).toList() }
    val longBullet = format == LoreFormat.Bullets && bullets.any { loreWords.findAll(it).take(101).count() > 100 }

    Text(if (initial == null) "Add lore" else "Edit lore", style = MaterialTheme.typography.h5)
    ProfileField("Title *", title, { title = it }, shape,
        "Enter a title with 1–120 characters.".takeIf { attempted && !validTitle })
    ProfileField("Subtitle (optional)", subtitle, { subtitle = it }, shape)
    ProfileField("Timeline date (optional)", timeline, { timeline = it }, shape)
    LoreAssignments(worlds, partners, selectedWorld, selectedPartner, { selectedWorld = it }, { selectedPartner = it })
    Choice("Format", format, LoreFormat.entries, { it.label }, { next ->
        if (next != format) {
            val plain = if (format == LoreFormat.Markdown) plainLoreMarkdown(content) else content
            content = when {
                next == LoreFormat.Bullets -> plain.lineSequence().filter { it.isNotBlank() }.joinToString("\n") { it.trim() }
                next == LoreFormat.Markdown && format == LoreFormat.Bullets -> bullets.joinToString("\n") { "- $it" }
                next == LoreFormat.Paragraph && format == LoreFormat.Bullets -> bullets.joinToString("\n\n")
                else -> plain
            }
            format = next
        }
    })
    if (format == LoreFormat.Bullets) Text("Write one bullet per line, up to 100 words each.")
    ProfileField(
        when (format) {
            LoreFormat.Bullets -> "Bullets"
            LoreFormat.Markdown -> "Markdown"
            LoreFormat.Paragraph -> "Body"
        },
        content,
        { content = it },
        shape,
        error = "Shorten each bullet to 100 words or fewer.".takeIf { attempted && longBullet },
        singleLine = false,
    )
    Button(
        enabled = !busy,
        modifier = Modifier.heightIn(min = 48.dp),
        onClick = {
            attempted = true
            if (validTitle && !longBullet) {
                val entry = initial ?: LoreEntry(title = title.trim())
                save(entry.copy(
                    title = title.trim(),
                    subtitle = subtitle.trim().ifEmpty { null },
                    timeline = timeline.trim().ifEmpty { null },
                    format = format,
                    worldId = selectedWorld,
                    partnerId = selectedPartner,
                    content = if (format == LoreFormat.Bullets) bullets.joinToString("\n") else paragraphs,
                ))
            }
        },
    ) { Text(if (busy) "Saving…" else "Save lore") }
}

@Composable
internal fun LoreAssignments(
    worlds: List<World>,
    partners: List<PartnerSummary>,
    worldId: String?,
    partnerId: String?,
    selectWorld: (String?) -> Unit,
    selectPartner: (String?) -> Unit,
) {
    Choice("World", worlds.firstOrNull { it.id == worldId }, listOf(null) + worlds,
        { it?.name ?: "None" }, { selectWorld(it?.id) })
    Choice("Character", partners.firstOrNull { it.id == partnerId }, listOf(null) + partners,
        { it?.title ?: "None" }, { selectPartner(it?.id) })
}

private val loreWords = Regex("\\S+")
