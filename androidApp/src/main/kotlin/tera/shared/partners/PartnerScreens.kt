package tera.partners

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.shape.RoundedCornerShape
import java.time.LocalDate
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.AppTheme
import tera.Choice
import tera.ProfileAvatar
import tera.ProfileError
import tera.ProfileField
import tera.lore.LoreEntry
import tera.lore.LoreStore
import tera.worlds.World
import tera.worlds.WorldStore

@OptIn(ExperimentalMaterialApi::class)
@Composable
internal fun PartnerHub(
    store: PartnerStore,
    userUuid: String,
    add: () -> Unit,
    open: (String, List<String>) -> Unit,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    modifier: Modifier = Modifier,
) {
    var retry by remember { mutableIntStateOf(0) }
    val result by produceState<Result<List<PartnerSummary>>?>(null, userUuid, retry) {
        value = withContext(Dispatchers.IO) { runCatching { store.list(userUuid) } }
    }
    var query by rememberSaveable { mutableStateOf("") }
    var regex by rememberSaveable { mutableStateOf(false) }
    val loaded = result
    val filtered by produceState<PartnerSearchResults?>(null, loaded, query, regex) {
        value = loaded?.getOrNull()?.let { partners ->
            withContext(Dispatchers.Default) { searchPartners(partners, query, regex) }
        }
    }
    val grid = rememberLazyGridState()
    LaunchedEffect(query, regex) { grid.scrollToItem(0) }
    val colors = MaterialTheme.colors
    val fontScale = LocalDensity.current.fontScale
    BoxWithConstraints(modifier.fillMaxSize()) {
        val columns = if (maxWidth >= 320.dp && fontScale < 1.6f) 2 else 1
        Column(Modifier.fillMaxSize()) {
            OutlinedTextField(
                value = query,
                onValueChange = { if (it.length <= 160) query = it },
                label = { Text(if (regex) "Search partners with regex" else "Search partners") },
                singleLine = true,
                isError = filtered?.error != null,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                shape = RoundedCornerShape(12.dp),
                trailingIcon = {
                    Row {
                        if (query.isNotEmpty()) TextButton(onClick = { query = "" }) { Text("Clear") }
                        FilterChip(selected = regex, onClick = { regex = !regex }) { Text("Regex") }
                        Spacer(Modifier.width(8.dp))
                    }
                },
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 4.dp),
            )
            LazyVerticalGrid(
                columns = GridCells.Fixed(columns),
                state = grid,
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 92.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                when {
                    loaded == null -> item(span = { GridItemSpan(maxLineSpan) }) { Text("Loading partners…") }
                    loaded.isFailure -> item(span = { GridItemSpan(maxLineSpan) }) {
                        Column {
                            ProfileError("Could not load your partners.")
                            TextButton(onClick = { retry++ }) { Text("Retry") }
                        }
                    }
                    else -> {
                        val search = filtered
                        val partners = search?.partners.orEmpty()
                        when {
                            search?.error != null -> item(span = { GridItemSpan(maxLineSpan) }) {
                                ProfileError(search.error)
                            }
                            search != null && partners.isEmpty() -> item(span = { GridItemSpan(maxLineSpan) }) {
                                Text(if (query.isBlank()) "Your constellation is empty." else "No matching partners.")
                            }
                        }
                        items(partners, key = { it.id }) { partner ->
                            val preview by produceState<PartnerCardPreview?>(null, userUuid, partner.id) {
                                value = withContext(Dispatchers.IO) {
                                    runCatching { store.load(userUuid, partner.id) }.getOrNull()?.let { details ->
                                        PartnerCardPreview(
                                            portrait = details.avatar?.let { runCatching { decodePhoto(it) }.getOrNull() },
                                            about = partnerAboutPreview(details.description),
                                        )
                                    }
                                }
                            }
                            Card(
                                onClick = { open(partner.id, partners.map { it.id }) },
                                modifier = Modifier.fillMaxWidth(),
                                backgroundColor = lerp(colors.surface, colors.primary, 0.08f),
                                border = BorderStroke(1.dp, colors.onSurface.copy(alpha = 0.22f)),
                                elevation = 0.dp,
                                shape = RoundedCornerShape(18.dp),
                            ) {
                                Column(Modifier.fillMaxWidth()) {
                                    Box(
                                        Modifier.fillMaxWidth().aspectRatio(1.12f)
                                            .background(lerp(colors.background, colors.primary, 0.16f)),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        val portrait = preview?.portrait
                                        if (portrait == null) {
                                            Text(
                                                partner.title.take(1).uppercase(),
                                                style = MaterialTheme.typography.h4,
                                                color = colors.onBackground,
                                            )
                                        } else {
                                            Image(portrait, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                                        }
                                    }
                                    Column(
                                        Modifier.fillMaxWidth().heightIn(min = 86.dp).padding(12.dp),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.spacedBy(5.dp),
                                    ) {
                                        Text(
                                            partner.title,
                                            style = MaterialTheme.typography.h6,
                                            color = colors.onSurface,
                                            textAlign = TextAlign.Center,
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                        Text(
                                            partner.relationshipTitle,
                                            style = MaterialTheme.typography.caption,
                                            color = colors.onSurface,
                                            textAlign = TextAlign.Center,
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                        preview?.about?.let {
                                            Text(
                                                it,
                                                style = MaterialTheme.typography.body2,
                                                color = colors.onSurface,
                                                textAlign = TextAlign.Center,
                                                maxLines = 5,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        val dark = !colors.isLight
        ExtendedFloatingActionButton(
            text = { Text("Add partner") },
            onClick = add,
            modifier = Modifier.align(Alignment.BottomEnd).padding(end = 20.dp, bottom = 14.dp),
            backgroundColor = if (dark) colors.primary else colors.surface,
            contentColor = if (dark) colors.onPrimary else colors.onSurface,
        )

    }
}

private data class PartnerCardPreview(val portrait: ImageBitmap?, val about: String?)

private val previewWord = Regex("\\S+")

internal fun partnerAboutPreview(description: String): String? {
    val words = previewWord.findAll(description).take(51).map { it.value }.toList()
    if (words.isEmpty()) return null
    val preview = words.take(50).joinToString(" ")
    return if (words.size > 50) "$preview…" else preview
}

@Composable
internal fun PartnerDetail(
    store: PartnerStore,
    userUuid: String,
    id: String,
    theme: AppTheme,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    editing: Boolean,
    photoPicker: @Composable ((Result<ByteArray>) -> Unit) -> () -> Unit,
    open: (String) -> Unit,
    worlds: WorldStore,
    openWorld: (String) -> Unit,
    lore: LoreStore,
    openLore: (String) -> Unit,
    openChats: () -> Unit,
    openGallery: () -> Unit,
) {
    var retry by remember { mutableIntStateOf(0) }
    val result by produceState<Result<Partner?>?>(null, userUuid, id, retry) {
        value = withContext(Dispatchers.IO) { runCatching { store.load(userUuid, id) } }
    }
    val loaded = result
    val partner = loaded?.getOrNull()
    when {
        loaded == null -> Text("Loading profile…")
        loaded.isFailure -> {
            ProfileError("Could not open this partner.")
            TextButton(onClick = { retry++ }) { Text("Retry") }
        }
        partner == null -> Text("This partner could not be found.")
        editing -> PartnerEditor(store, userUuid, decodePhoto, photoPicker, open, initial = partner)
        else -> {
            SoulSisterPanel(store, userUuid, partner, worlds, lore, decodePhoto, open, openGallery)
            PartnerPortraitPage(partner, theme, decodePhoto)
            OutlinedButton(onClick = openChats, modifier = Modifier.heightIn(min = 48.dp), shape = CircleShape) {
                Text("Chats with ${partner.title}")
            }
            val linked by produceState<List<World>>(emptyList(), id, userUuid) {
                value = withContext(Dispatchers.IO) { runCatching { worlds.forPartner(userUuid, id) }.getOrDefault(emptyList()) }
            }
            if (linked.isNotEmpty()) {
                Text("Worlds", style = MaterialTheme.typography.h5)
                linked.forEach { world ->
                    OutlinedButton(onClick = { openWorld(world.id) }, modifier = Modifier.fillMaxWidth()) {
                        Text(world.name)
                    }
                }
            }
            val loreEntries by produceState<List<LoreEntry>>(emptyList(), id, userUuid) {
                value = withContext(Dispatchers.IO) { runCatching { lore.listForPartner(userUuid, id) }.getOrDefault(emptyList()) }
            }
            if (loreEntries.isNotEmpty()) {
                Text("Lore", style = MaterialTheme.typography.h5)
                loreEntries.forEach { entry ->
                    OutlinedButton(onClick = { openLore(entry.id) }, modifier = Modifier.fillMaxWidth()) {
                        Text(entry.title)
                    }
                }
            }
        }
    }
}

@Composable
internal fun PartnerEditor(
    store: PartnerStore,
    userUuid: String,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    photoPicker: @Composable ((Result<ByteArray>) -> Unit) -> () -> Unit,
    open: (String) -> Unit,
    initial: Partner? = null,
) {
    val id = rememberSaveable { initial?.id ?: UUID.randomUUID().toString() }
    var name by rememberSaveable { mutableStateOf(initial?.name.orEmpty()) }
    var displayName by rememberSaveable { mutableStateOf(initial?.displayName.orEmpty()) }
    var age by rememberSaveable { mutableStateOf(initial?.age.orEmpty()) }
    var race by rememberSaveable { mutableStateOf(initial?.race.orEmpty()) }
    var gender by rememberSaveable { mutableStateOf(initial?.gender.orEmpty()) }
    var pronouns by rememberSaveable { mutableStateOf(initial?.pronouns.orEmpty()) }
    var relationship by rememberSaveable { mutableStateOf(initial?.relationship ?: RelationshipType.Monogamy) }
    var relationshipLabel by rememberSaveable { mutableStateOf(initial?.relationshipLabel.orEmpty()) }
    var anniversary by rememberSaveable { mutableStateOf(initial?.anniversary?.toString().orEmpty()) }
    var description by rememberSaveable { mutableStateOf(initial?.description.orEmpty()) }
    var newAvatar by rememberSaveable { mutableStateOf<ByteArray?>(null) }
    var photoChanged by rememberSaveable { mutableStateOf(false) }
    val avatar = if (photoChanged) newAvatar else initial?.avatar
    var attempted by rememberSaveable { mutableStateOf(false) }
    var photoError by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var saveError by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val choosePhoto = photoPicker {
        photoError = it.isFailure
        it.onSuccess { photo ->
            newAvatar = photo
            photoChanged = true
        }
    }

    val validName = name == initial?.name || name.trim().length in 1..60
    val validDisplayName = displayName == initial?.displayName || displayName.trim().length <= 100
    val validLabel = relationshipLabel == initial?.relationshipLabel || relationshipLabel.trim().length <= 30
    val date = remember(anniversary) { runCatching { LocalDate.parse(anniversary.trim()) }.getOrNull() }
    val validDate = anniversary.isBlank() || date != null
    val validDescription = remember(description) { Regex("\\S+").findAll(description).take(5001).count() <= 5000 }
    val shape = RoundedCornerShape(12.dp)
    ProfileAvatar(name, avatar, decodePhoto)
    OutlinedButton(onClick = choosePhoto, enabled = !saving, modifier = Modifier.heightIn(min = 48.dp)) {
        Text(if (avatar == null) "Add photo" else "Change photo")
    }
    if (avatar != null) {
        TextButton(onClick = {
            newAvatar = null
            photoChanged = true
            photoError = false
        }, enabled = !saving) { Text("Remove photo") }
    }
    if (photoError) ProfileError("Could not open that photo. Choose another image.")
    ProfileField("Name *", name, { name = it }, shape,
        "Enter a name with 1–60 characters.".takeIf { attempted && !validName })
    ProfileField("Display name (optional)", displayName, { displayName = it }, shape,
        "Use no more than 100 characters.".takeIf { attempted && !validDisplayName })
    ProfileField("Age (optional)", age, { if (it.length <= 40) age = it }, shape)
    ProfileField("Race (optional)", race, { if (it.length <= 60) race = it }, shape)
    ProfileField("Gender (optional)", gender, { if (it.length <= 60) gender = it }, shape)
    ProfileField("Pronouns (optional)", pronouns, { if (it.length <= 60) pronouns = it }, shape)
    Choice("Relationship", relationship, RelationshipType.entries, { it.label }, { relationship = it })
    ProfileField("Relationship label (optional)", relationshipLabel, { relationshipLabel = it }, shape,
        "Use no more than 30 characters.".takeIf { attempted && !validLabel })
    ProfileField("Anniversary (YYYY-MM-DD)", anniversary, { anniversary = it }, shape,
        "Enter a valid date in YYYY-MM-DD format.".takeIf { attempted && !validDate })
    ProfileField("About (optional)", description, { description = it }, shape,
        "Use no more than 5,000 words.".takeIf { attempted && !validDescription }, singleLine = false)
    if (saveError) ProfileError("Could not save this partner. Try again.")
    Button(
        onClick = {
            attempted = true
            if (validName && validDisplayName && validLabel && validDate && validDescription) {
                val partner = Partner(
                    id = id,
                    name = name.trim(),
                    displayName = displayName.optional(),
                    age = age.optional(),
                    race = race.optional(),
                    gender = gender.optional(),
                    pronouns = pronouns.optional(),
                    relationship = relationship,
                    relationshipLabel = relationshipLabel.optional(),
                    anniversary = date,
                    description = description.trim(),
                    avatar = avatar,
                )
                saving = true
                scope.launch {
                    val result = withContext(Dispatchers.IO) {
                        runCatching {
                            if (initial == null) store.create(userUuid, partner) else store.update(userUuid, partner)
                        }
                    }
                    saving = false
                    saveError = result.isFailure
                    if (result.isSuccess) open(id)
                }
            }
        },
        enabled = !saving,
        modifier = Modifier.heightIn(min = 48.dp),
    ) {
        Text(when {
            saving -> "Saving…"
            initial != null -> "Save changes"
            else -> "Save partner"
        })
    }
}

private fun String.optional() = trim().ifEmpty { null }
