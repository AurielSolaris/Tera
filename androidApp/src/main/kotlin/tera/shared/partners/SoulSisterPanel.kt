package tera.partners

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.AlertDialog
import androidx.compose.material.MaterialTheme
import androidx.compose.material.OutlinedButton
import androidx.compose.material.OutlinedTextField
import androidx.compose.material.Text
import androidx.compose.material.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.ProfileError
import tera.lore.LoreStore
import tera.worlds.WorldStore

private enum class SoulPanel { Browse, Link, Label, Unlink }

private data class SoulSisterList(val linked: Set<String>, val partners: List<PartnerSummary>)

private fun defaultSoulLabel(gender: String?): String = when (gender?.trim()?.lowercase()) {
    "female", "woman", "girl", "trans woman", "transgender woman", "feminine" -> "Soul Sisters"
    "male", "man", "boy", "trans man", "transgender man", "masculine" -> "Soul Brothers"
    else -> "Soul Siblings"
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SoulSisterPanel(
    store: PartnerStore,
    userUuid: String,
    partner: Partner,
    worlds: WorldStore,
    lore: LoreStore,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    openPartner: (String) -> Unit,
    openGallery: () -> Unit,
) {
    val defaultLabel = defaultSoulLabel(partner.gender)
    var customLabel by remember(partner.id) { mutableStateOf<String?>(null) }
    LaunchedEffect(userUuid, partner.id) {
        customLabel = withContext(Dispatchers.IO) {
            runCatching { store.soulSisterLabel(userUuid, partner.id) }.getOrNull()
        }
    }
    val label = customLabel ?: defaultLabel
    var panel by rememberSaveable(partner.id) { mutableStateOf<SoulPanel?>(null) }
    var browseQuery by rememberSaveable(partner.id) { mutableStateOf("") }
    var linkQuery by rememberSaveable(partner.id) { mutableStateOf("") }
    var draft by rememberSaveable(partner.id) { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    val scope = rememberCoroutineScope()

    fun mutate(action: () -> Unit, afterSave: () -> Unit = {}) {
        busy = true
        error = false
        scope.launch {
            val saved = withContext(Dispatchers.IO) { runCatching(action).isSuccess }
            busy = false
            error = !saved
            if (saved) {
                afterSave()
                revision++
                panel = SoulPanel.Browse
            }
        }
    }

    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        OutlinedButton(
            onClick = { error = false; panel = SoulPanel.Browse },
            modifier = Modifier.heightIn(min = 48.dp),
            shape = CircleShape,
        ) { Text("See $label") }
        OutlinedButton(onClick = openGallery, modifier = Modifier.heightIn(min = 48.dp), shape = CircleShape) {
            Text("Gallery")
        }
    }

    val current = panel ?: return
    val result by produceState<Result<SoulSisterList>?>(null, userUuid, partner.id, revision) {
        value = withContext(Dispatchers.IO) {
            runCatching { SoulSisterList(store.soulSisters(userUuid, partner.id), store.list(userUuid)) }
        }
    }
    val rows = result?.getOrNull()
    val showingLinks = current == SoulPanel.Browse
    val query = if (showingLinks) browseQuery else linkQuery
    val eligible = remember(rows, partner.id, showingLinks) {
        rows?.partners.orEmpty().filter { it.id != partner.id && (it.id in rows?.linked.orEmpty()) == showingLinks }
    }
    val matches by key(eligible, query, current) {
        produceState<PartnerSearchResults?>(null) {
            if (current == SoulPanel.Browse || current == SoulPanel.Link) {
                value = withContext(Dispatchers.Default) { searchPartners(eligible, query, regex = false) }
            }
        }
    }
    AlertDialog(
        onDismissRequest = { if (!busy) panel = null },
        title = {
            Text(when (current) {
                SoulPanel.Browse -> label
                SoulPanel.Link -> "Link an alternate self"
                SoulPanel.Label -> "Customize label"
                SoulPanel.Unlink -> "Unlink this profile?"
            })
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (error) ProfileError("Could not save the change. Try again.")
                when (current) {
                    SoulPanel.Label -> OutlinedTextField(
                        value = draft,
                        onValueChange = { if (it.length <= 40) draft = it },
                        label = { Text("Custom label") },
                        placeholder = { Text(defaultLabel) },
                        singleLine = true,
                        enabled = !busy,
                    )
                    SoulPanel.Unlink -> Text("The other alternate selves will stay linked to each other.")
                    SoulPanel.Browse, SoulPanel.Link -> when {
                        result == null -> Text("Loading partners…")
                        rows == null -> ProfileError("Could not load partners.")
                        else -> {
                            if (eligible.isNotEmpty()) {
                                OutlinedTextField(
                                    value = query,
                                    onValueChange = {
                                        if (it.length <= 160) {
                                            if (showingLinks) browseQuery = it else linkQuery = it
                                        }
                                    },
                                    label = { Text(if (showingLinks) "Find an alternate" else "Find a partner") },
                                    singleLine = true,
                                    isError = matches?.error != null,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                            val search = matches
                            when {
                                eligible.isEmpty() -> Text(if (showingLinks) {
                                    "Link another profile for this character in a different world or story."
                                } else "Add another partner profile first.")
                                search?.error != null -> ProfileError(search.error)
                                search?.partners?.isEmpty() == true -> Text("No matching partners.")
                            }
                            LazyColumn(Modifier.heightIn(max = 200.dp)) {
                                items(search?.partners.orEmpty(), key = { it.id }) { alternate ->
                                    AlternateProfileButton(alternate, userUuid, worlds, lore, store, decodePhoto, enabled = !busy) {
                                        if (showingLinks) {
                                            panel = null
                                            openPartner(alternate.id)
                                        } else {
                                            mutate({ store.linkSoulSister(userUuid, partner.id, alternate.id) })
                                        }
                                    }
                                }
                            }
                            if (showingLinks) {
                                TextButton(onClick = {
                                    draft = customLabel.orEmpty()
                                    panel = SoulPanel.Label
                                }) { Text("Customize label") }
                                if (rows.linked.isNotEmpty()) {
                                    TextButton(onClick = { panel = SoulPanel.Unlink }) { Text("Unlink this profile") }
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            when (current) {
                SoulPanel.Browse -> TextButton(onClick = {
                    linkQuery = ""
                    panel = SoulPanel.Link
                }, enabled = rows != null) { Text("Link alternate") }
                SoulPanel.Label -> TextButton(onClick = {
                    val newLabel = draft.trim().ifEmpty { null }
                    mutate({ store.setSoulSisterLabel(userUuid, partner.id, newLabel) }) { customLabel = newLabel }
                }, enabled = !busy) { Text("Save") }
                SoulPanel.Unlink -> TextButton(onClick = {
                    mutate({ store.unlinkSoulSister(userUuid, partner.id) })
                }, enabled = !busy) { Text("Unlink") }
                SoulPanel.Link -> Unit
            }
        },
        dismissButton = {
            TextButton(onClick = {
                error = false
                panel = if (showingLinks) null else SoulPanel.Browse
            }, enabled = !busy) { Text(if (showingLinks) "Close" else "Back") }
        },
    )
}

@Composable
private fun AlternateProfileButton(
    partner: PartnerSummary,
    userUuid: String,
    worlds: WorldStore,
    lore: LoreStore,
    store: PartnerStore,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    val context by produceState("", userUuid, partner.id) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                val worldNames = worlds.forPartner(userUuid, partner.id).map { it.name }
                val loreTitles = lore.listForPartner(userUuid, partner.id).map { it.title }
                (worldNames + loreTitles).distinct().joinToString(" · ")
            }.getOrDefault("")
        }
    }
    val portrait by produceState<ImageBitmap?>(null, userUuid, partner.id) {
        value = withContext(Dispatchers.IO) {
            runCatching { store.load(userUuid, partner.id)?.avatar?.let(decodePhoto) }.getOrNull()
        }
    }
    OutlinedButton(onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp)) {
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Column(Modifier.weight(1f)) {
                Text(partner.title, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(context.ifBlank { partner.relationshipTitle }, style = MaterialTheme.typography.caption,
                    maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            Box(
                Modifier.size(36.dp).clip(CircleShape).background(MaterialTheme.colors.primary),
                contentAlignment = Alignment.Center,
            ) {
                val image = portrait
                if (image == null) {
                    Text(partner.title.take(1).uppercase(), color = MaterialTheme.colors.onPrimary)
                } else {
                    Image(image, null, Modifier.size(36.dp), contentScale = ContentScale.Crop)
                }
            }
        }
    }
}
