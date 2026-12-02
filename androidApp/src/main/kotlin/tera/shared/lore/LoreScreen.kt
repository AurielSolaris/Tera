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

@Composable
internal fun LoreScreen(
    store: LoreStore,
    userUuid: String,
    handleBack: @Composable (Boolean, () -> Unit) -> Unit,
    modifier: Modifier = Modifier,
) {
    var selected by rememberSaveable { mutableStateOf<String?>(null) }
    var editing by rememberSaveable { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    var confirmingDelete by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val closePage = {
        if (!busy) {
            if (editing) editing = false else selected = null
            error = null
        }
    }
    handleBack(selected != null || editing, closePage)

    val id = selected
    if (id == null && !editing) {
        LoreLibrary(store, userUuid, revision, { editing = true }, { selected = it }, modifier)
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
                    editing -> LoreEditor(entry, busy) { draft ->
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
}

@OptIn(ExperimentalMaterialApi::class)
@Composable
private fun LoreLibrary(
    store: LoreStore,
    userUuid: String,
    revision: Int,
    add: () -> Unit,
    open: (String) -> Unit,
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
            Button(add, Modifier.heightIn(min = 48.dp)) { Text("Add lore") }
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
                        if (entry.content.isNotBlank()) {
                            val preview = if (entry.format == LoreFormat.Bullets) {
                                entry.content.lineSequence().filter { it.isNotBlank() }.take(2).joinToString("\n") { "• $it" }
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
private fun LoreEditor(initial: LoreEntry?, busy: Boolean, save: (LoreEntry) -> Unit) {
    var title by rememberSaveable { mutableStateOf(initial?.title.orEmpty()) }
    var subtitle by rememberSaveable { mutableStateOf(initial?.subtitle.orEmpty()) }
    var timeline by rememberSaveable { mutableStateOf(initial?.timeline.orEmpty()) }
    var format by rememberSaveable { mutableStateOf(initial?.format ?: LoreFormat.Paragraph) }
    var content by rememberSaveable { mutableStateOf(initial?.content.orEmpty()) }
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
    Choice("Format", format, LoreFormat.entries, { it.label }, { next ->
        if (next != format) {
            content = if (next == LoreFormat.Bullets) bullets.joinToString("\n") else bullets.joinToString("\n\n")
            format = next
        }
    })
    if (format == LoreFormat.Bullets) Text("Write one bullet per line, up to 100 words each.")
    ProfileField(
        if (format == LoreFormat.Bullets) "Bullets" else "Body",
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
                    content = if (format == LoreFormat.Bullets) bullets.joinToString("\n") else paragraphs,
                ))
            }
        },
    ) { Text(if (busy) "Saving…" else "Save lore") }
}

private val loreWords = Regex("\\S+")
