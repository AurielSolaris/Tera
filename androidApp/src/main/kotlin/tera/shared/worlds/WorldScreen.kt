package tera.worlds

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.BackIcon
import tera.DeleteIcon
import tera.EditIcon
import tera.PartnerAction
import tera.ProfileError
import tera.ProfileField
import tera.lore.LoreEntry
import tera.lore.LoreStore
import tera.partners.PartnerStore
import tera.partners.PartnerSummary

private data class WorldContent(val world: World, val partners: List<PartnerSummary>, val linked: Set<String>, val lore: List<LoreEntry>)

@Composable
internal fun WorldScreen(
    worldId: String?,
    owner: String,
    worlds: WorldStore,
    partners: PartnerStore,
    lore: LoreStore,
    handleBack: @Composable (Boolean, () -> Unit) -> Unit,
    close: () -> Unit,
    changed: (String?) -> Unit,
    writeLore: () -> Unit,
    openLore: (String) -> Unit,
    importLore: () -> Unit,
    openPartner: (String) -> Unit,
    modifier: Modifier,
) {
    var editing by rememberSaveable(worldId) { mutableStateOf(worldId == null) }
    var choosingLinks by rememberSaveable { mutableStateOf(false) }
    var confirmingDelete by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var revision by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()
    val result by produceState<Result<WorldContent?>?>(null, worldId, revision) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                worldId?.let { id ->
                    worlds.load(owner, id)?.let { world ->
                        WorldContent(world, partners.list(owner), worlds.linkedPartners(owner, id), lore.list(owner, id))
                    }
                }
            }
        }
    }
    val loaded = result
    val data = loaded?.getOrNull()
    val back = {
        if (!busy) {
            error = null
            when {
                choosingLinks -> choosingLinks = false
                editing && worldId != null -> editing = false
                else -> close()
            }
        }
    }
    handleBack(true, back)

    fun update(message: String, action: () -> Unit, done: () -> Unit = { revision++ }) {
        if (!busy) {
            busy = true
            error = null
            scope.launch {
                val saved = withContext(Dispatchers.IO) { runCatching(action) }
                busy = false
                if (saved.isSuccess) done() else error = message
            }
        }
    }

    Column(
        modifier.verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            PartnerAction(BackIcon, "Back", onClick = back)
            Spacer(Modifier.weight(1f))
            if (data != null && !editing && !choosingLinks) {
                PartnerAction(EditIcon, "Edit world", onClick = { editing = true })
                PartnerAction(DeleteIcon, "Delete world", MaterialTheme.colors.error, onClick = { confirmingDelete = true })
            }
        }
        error?.let { ProfileError(it) }
        when {
            worldId != null && loaded == null -> Text("Loading world…")
            loaded?.isFailure == true -> {
                ProfileError("Could not load this world.")
                TextButton(onClick = { revision++ }) { Text("Retry") }
            }
            worldId != null && data == null -> Text("This world could not be found.")
            editing -> WorldEditor(data?.world, busy) { world ->
                update("Could not save this world.", { worlds.save(owner, world) }) {
                    editing = false
                    changed(world.id)
                    revision++
                }
            }
            data != null && choosingLinks -> {
                Text("Link characters", style = MaterialTheme.typography.h5)
                if (data.partners.isEmpty()) Text("Add a partner to start linking characters.")
                data.partners.forEach { partner ->
                    val linked = partner.id in data.linked
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(
                            checked = linked,
                            enabled = !busy,
                            onCheckedChange = { next ->
                                update("Could not update this link.", {
                                    worlds.linkPartner(owner, data.world.id, partner.id, next)
                                })
                            },
                        )
                        Text(partner.title)
                    }
                }
                OutlinedButton(onClick = back, enabled = !busy) { Text("Done") }
            }
            data != null -> {
                Text(data.world.name, style = MaterialTheme.typography.h4)
                data.world.subtitle?.let { Text(it, style = MaterialTheme.typography.subtitle1) }
                if (data.world.description.isNotBlank()) Text(data.world.description)
                if (data.world.notes.isNotBlank()) {
                    Text("Notes", style = MaterialTheme.typography.h6)
                    Text(data.world.notes)
                }
                Text("Characters", style = MaterialTheme.typography.h5)
                OutlinedButton(onClick = { choosingLinks = true }) { Text("Link characters") }
                val linkedPartners = data.partners.filter { it.id in data.linked }
                if (linkedPartners.isEmpty()) Text("No characters are linked to this world yet.")
                linkedPartners.forEach {
                    OutlinedButton(onClick = { openPartner(it.id) }, modifier = Modifier.fillMaxWidth()) {
                        Text(it.title)
                    }
                }
                Text("Lore", style = MaterialTheme.typography.h5)
                Button(onClick = writeLore) { Text("Write lore") }
                OutlinedButton(onClick = importLore) { Text("Import document") }
                if (data.lore.isEmpty()) Text("No lore is linked to this world yet.")
                data.lore.forEach {
                    OutlinedButton(onClick = { openLore(it.id) }, modifier = Modifier.fillMaxWidth()) { Text(it.title) }
                }
            }
        }
    }
    if (confirmingDelete && data != null) {
        AlertDialog(
            onDismissRequest = { if (!busy) confirmingDelete = false },
            title = { Text("Delete world?") },
            text = { Text("Delete “${data.world.name}”? Its characters and lore entries will stay in your library.") },
            confirmButton = {
                TextButton(
                    enabled = !busy,
                    colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colors.error),
                    onClick = {
                        update("Could not delete this world.", { worlds.delete(owner, data.world.id) }) {
                            confirmingDelete = false
                            changed(null)
                            close()
                        }
                        confirmingDelete = false
                    },
                ) { Text("Delete") }
            },
            dismissButton = { TextButton(onClick = { confirmingDelete = false }, enabled = !busy) { Text("Cancel") } },
        )
    }
}

@Composable
private fun WorldEditor(initial: World?, busy: Boolean, save: (World) -> Unit) {
    var name by rememberSaveable { mutableStateOf(initial?.name.orEmpty()) }
    var subtitle by rememberSaveable { mutableStateOf(initial?.subtitle.orEmpty()) }
    var description by rememberSaveable { mutableStateOf(initial?.description.orEmpty()) }
    var notes by rememberSaveable { mutableStateOf(initial?.notes.orEmpty()) }
    var attempted by rememberSaveable { mutableStateOf(false) }
    val shape = RoundedCornerShape(12.dp)
    val validName = name.trim().length in 1..100
    val validDescription = remember(description) { worldWords.findAll(description).take(1001).count() <= 1000 }
    val validNotes = remember(notes) { worldWords.findAll(notes).take(5001).count() <= 5000 }

    Text(if (initial == null) "Create world" else "Edit world", style = MaterialTheme.typography.h5)
    ProfileField("Name *", name, { name = it }, shape,
        "Enter a name with 1–100 characters.".takeIf { attempted && !validName })
    ProfileField("Subtitle (optional)", subtitle, { subtitle = it }, shape)
    ProfileField("Description", description, { description = it }, shape,
        "Keep the description within 1,000 words.".takeIf { attempted && !validDescription }, singleLine = false)
    ProfileField("Notes", notes, { notes = it }, shape,
        "Keep notes within 5,000 words.".takeIf { attempted && !validNotes }, singleLine = false)
    Button(enabled = !busy, onClick = {
        attempted = true
        if (validName && validDescription && validNotes) {
            val entry = initial ?: World(name = name.trim())
            save(entry.copy(name = name.trim(), subtitle = subtitle.trim().ifEmpty { null },
                description = description.trim(), notes = notes.trim()))
        }
    }) { Text(if (busy) "Saving…" else "Save world") }
}
private val worldWords = Regex("\\S+")
