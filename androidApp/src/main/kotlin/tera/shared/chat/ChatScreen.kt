package tera.chat

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import tera.lore.MarkdownLore
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.BackIcon
import tera.PartnerAction
import tera.SettingsIcon
import tera.partners.Partner
import tera.partners.PartnerStore

internal class ChatSession(private val scope: CoroutineScope) {
    var revision by mutableIntStateOf(0)
    class Generation {
        val stream = ChatStream()
        val text = MutableStateFlow("")
        var job: Job? = null
    }

    val pending = mutableStateMapOf<String, Generation>()
    val errors = mutableStateMapOf<String, String>()

    fun refresh() { revision++ }

    fun stop(store: ChatStore, owner: String, thread: ChatThread) {
        val generation = pending.remove(thread.id) ?: return
        val connection = generation.stream.stop()
        generation.job?.cancel()
        if (connection != null) scope.launch(Dispatchers.IO) { connection.disconnect() }
        val partial = generation.text.value.trim()
        if (partial.isNotEmpty()) store.append(owner, thread.id, Speaker.Partner, partial)
        refresh()
    }

    fun generate(store: ChatStore, owner: String, username: String, thread: ChatThread, partner: Partner) {
        if (thread.id in pending) return
        val generation = Generation()
        pending[thread.id] = generation
        errors.remove(thread.id)
        generation.job = scope.launch {
            try {
                val reply = withContext(Dispatchers.IO) {
                    val provider = store.providers(owner).firstOrNull { it.id == thread.providerId }
                        ?: error("Select an AI provider in conversation settings.")
                    val key = store.key(owner, provider).orEmpty()
                    check(key.isNotEmpty() || defaultProviders.none { it.id == provider.id }) {
                        "Add an API key for ${provider.name} in AI providers."
                    }
                    val prompt = thread.prompt.ifBlank { store.personality(owner, partner.id) }.ifBlank {
                        buildString {
                            append("Roleplay as ${partner.title}. Your relationship is ${partner.relationshipTitle}.")
                            partner.pronouns?.let { append(" Your pronouns are $it.") }
                            partner.anniversary?.let { append(" Your anniversary is $it.") }
                            if (partner.description.isNotBlank()) append("\nCharacter profile: ${partner.description.take(4000)}")
                        }
                    }
                    val turns = buildList<ChatTurn> {
                        for (message in store.messages(owner, thread.id)) {
                            val turn = when (message.speaker) {
                                Speaker.You -> ChatTurn("user", message.body)
                                Speaker.Partner -> ChatTurn("assistant", message.body)
                                Speaker.Scene -> ChatTurn("user", "[Scene note: ${message.body}]")
                            }
                            if (lastOrNull()?.role == turn.role) {
                                val previous = removeAt(lastIndex)
                                add(previous.copy(content = previous.content + "\n\n" + turn.content))
                            } else add(turn)
                        }
                        if (firstOrNull()?.role == "assistant") add(0, ChatTurn("user", "(Begin the scene.)"))
                        if (lastOrNull()?.role != "user") add(ChatTurn("user", "(Continue.)"))
                    }
                    val text = StringBuilder()
                    val model = store.modelPreferences(owner).modelFor(thread)
                    check(model.isNotBlank()) { "Choose a model in conversation settings or set a provider default." }
                    ChatApi.reply(provider, key, model, renderChatPrompt(prompt, username, partner.title),
                        turns, thread.maxTokens, thread.temperature.takeIf { it >= 0 }?.div(100.0),
                        stream = generation.stream) { chunk ->
                        generation.stream.checkRunning()
                        text.append(chunk)
                        generation.text.value = text.toString()
                    }
                }
                store.append(owner, thread.id, Speaker.Partner, reply.text, reply.tokens)
                refresh()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                if (pending[thread.id] === generation) {
                    val partial = generation.text.value.trim()
                    if (partial.isNotEmpty()) {
                        store.append(owner, thread.id, Speaker.Partner, partial)
                        refresh()
                    }
                    errors[thread.id] = chatError(failure)
                }
            } finally {
                if (pending[thread.id] === generation) pending.remove(thread.id)
            }
        }
    }
}

internal fun chatError(failure: Exception): String = when (failure) {
    is java.net.SocketTimeoutException -> "The provider took too long to respond."
    is java.io.IOException -> "Could not connect to the provider. Check the host and your connection."
    is java.net.URISyntaxException, is IllegalArgumentException -> "Check the API host and path."
    is IllegalStateException -> failure.message ?: "The chat operation failed."
    else -> "The chat operation failed."
}

@Composable
internal fun ChatScreen(
    owner: String,
    username: String,
    store: ChatStore,
    partners: PartnerStore,
    session: ChatSession,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    handleBack: @Composable (Boolean, () -> Unit) -> Unit,
    modifier: Modifier = Modifier,
    requestedPartner: String? = null,
    clearPartner: () -> Unit = {},
    showProviders: Boolean = false,
) {
    var selected by rememberSaveable(requestedPartner) { mutableStateOf<String?>(null) }
    var providersOpen by rememberSaveable(showProviders) { mutableStateOf(showProviders) }
    var pickingPartner by rememberSaveable { mutableStateOf(false) }
    var search by rememberSaveable { mutableStateOf("") }
    val modelPreferences = remember(owner, session.revision) { store.modelPreferences(owner) }
    val threads = remember(owner, session.revision, pickingPartner) { store.threads(owner) }
    val people = remember(owner, session.revision) { partners.list(owner) }
    val thread = threads.firstOrNull { it.id == selected }
    val startThread: (String) -> Unit = { partnerId ->
        val newThread = ChatThread(partnerId = partnerId)
        store.save(owner, newThread)
        pickingPartner = false
        selected = newThread.id
        session.refresh()
    }
    handleBack(providersOpen || thread != null || requestedPartner != null) {
        when {
            providersOpen -> providersOpen = false
            thread != null -> selected = null
            else -> clearPartner()
        }
    }
    Column(modifier.padding(horizontal = 20.dp)) {
        when {
            providersOpen -> ChatProviders(owner, store, session, close = { providersOpen = false })
            thread != null -> {
                val partner = remember(thread.partnerId) { partners.load(owner, thread.partnerId) }
                if (partner != null) {
                    Conversation(owner, username, thread, partner, store, session, decodePhoto, modelPreferences,
                        close = { selected = null }, openProviders = { providersOpen = true })
                }
            }
            else -> {
                Row(
                    Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 14.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (requestedPartner != null) PartnerAction(BackIcon, "All chats", onClick = clearPartner)
                    Text("Chats", style = MaterialTheme.typography.h4, modifier = Modifier.weight(1f))
                    PartnerAction(SettingsIcon, "AI providers", onClick = { providersOpen = true })
                    Button(onClick = { pickingPartner = true }, shape = CircleShape,
                        modifier = Modifier.heightIn(min = 48.dp)) { Text("New chat") }
                }
                OutlinedTextField(
                    search, { search = it }, Modifier.fillMaxWidth(), shape = CircleShape,
                    placeholder = { Text("Search chats") }, singleLine = true, label = { Text("Search") },
                )
                val query = search.trim()
                val visible = threads.filter { candidate ->
                    (requestedPartner == null || candidate.partnerId == requestedPartner) &&
                        (query.isEmpty() || listOf(candidate.title, candidate.tags, candidate.preview,
                            people.firstOrNull { it.id == candidate.partnerId }?.title.orEmpty())
                            .any { it.contains(query, ignoreCase = true) })
                }
                if (visible.isEmpty()) {
                    Text(if (query.isNotEmpty()) "No matching chats." else "Start a chat with a partner.",
                        Modifier.padding(vertical = 24.dp), color = MaterialTheme.colors.onSurface.copy(alpha = 0.82f))
                }
                LazyColumn(contentPadding = PaddingValues(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(visible, key = { it.id }) { item ->
                        val summary = people.find { it.id == item.partnerId }
                        val partner = remember(item.partnerId) { partners.load(owner, item.partnerId) }
                        val title = item.title.ifBlank { summary?.title ?: "Conversation" }
                        Surface(
                            shape = RoundedCornerShape(18.dp), color = MaterialTheme.colors.surface,
                            modifier = Modifier.fillMaxWidth().clickable { selected = item.id },
                        ) {
                            Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                ChatAvatar(summary?.title.orEmpty(), partner?.avatar, decodePhoto)
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(title, style = MaterialTheme.typography.subtitle1, maxLines = 1,
                                        overflow = TextOverflow.Ellipsis)
                                    Text(item.preview.ifBlank { "No messages yet" }, maxLines = 2,
                                        overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.body2)
                                    Text(listOfNotNull(summary?.title, if (item.providerId.isEmpty()) "Manual" else modelPreferences.modelFor(item),
                                        item.tags.takeIf { it.isNotBlank() }).joinToString(" · "), maxLines = 1,
                                        overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.caption)
                                }
                                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(5.dp)) {
                                    Text(chatTime(item.updated), style = MaterialTheme.typography.caption)
                                    if (item.pinned) Text("Pinned", style = MaterialTheme.typography.caption)
                                    if (item.unread > 0) Text("${item.unread} new", color = MaterialTheme.colors.primary,
                                        style = MaterialTheme.typography.caption)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if (pickingPartner) {
        var filter by rememberSaveable { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { pickingPartner = false },
            title = { Text("New conversation") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(filter, { filter = it }, label = { Text("Find a partner") }, singleLine = true)
                    if (people.isEmpty()) Text("Add a partner before starting a chat.")
                    LazyColumn(Modifier.heightIn(max = 300.dp)) {
                        items(people.filter {
                            it.title.contains(filter, true) && (requestedPartner == null || it.id == requestedPartner)
                        }, key = { it.id }) {
                            Text(it.title, Modifier.fillMaxWidth().clickable { startThread(it.id) }.padding(14.dp))
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { pickingPartner = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun ChatAvatar(name: String, photo: ByteArray?, decode: (ByteArray) -> ImageBitmap?) {
    val image = remember(photo) { photo?.let(decode) }
    val modifier = Modifier.size(46.dp).clip(CircleShape)
    if (image != null) {
        Image(image, null, modifier, contentScale = ContentScale.Crop)
    } else {
        Box(modifier.background(MaterialTheme.colors.primary.copy(alpha = 0.16f)), contentAlignment = Alignment.Center) {
            Text(name.firstOrNull()?.uppercase().orEmpty(), color = MaterialTheme.colors.onSurface)
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ColumnScope.Conversation(
    owner: String,
    username: String,
    thread: ChatThread,
    partner: Partner,
    store: ChatStore,
    session: ChatSession,
    decode: (ByteArray) -> ImageBitmap?,
    modelPreferences: ChatModelPreferences,
    close: () -> Unit,
    openProviders: () -> Unit,
) {
    val messages = remember(thread.id, session.revision) { store.messages(owner, thread.id) }
    val list = rememberLazyListState()
    val generation = session.pending[thread.id]
    val busy = generation != null
    val streamedText = generation?.text?.collectAsState()?.value.orEmpty()
    val ai = thread.providerId.isNotEmpty()
    val clipboard = LocalClipboardManager.current
    var draft by rememberSaveable(thread.id) { mutableStateOf("") }
    var speaker by rememberSaveable(thread.id) { mutableStateOf(Speaker.You) }
    var settings by rememberSaveable { mutableStateOf(false) }
    var repliesOpen by rememberSaveable { mutableStateOf(false) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }
    var actionMessage by remember { mutableStateOf<ChatMessage?>(null) }
    val replies = remember(thread.id, session.revision) { store.replies(owner, partner.id) }
    val send: () -> Unit = {
        val body = draft.trim()
        if (body.isNotEmpty() && !busy) {
            val from = if (ai && speaker == Speaker.Partner) Speaker.You else speaker
            val automaticReply = if (!ai && from == Speaker.You) {
                replies.filter { it.enabled && it.trigger.isNotBlank() && body.contains(it.trigger, true) }
                    .maxByOrNull { it.trigger.length }?.body
            } else null
            store.append(owner, thread.id, from, body, automaticReply = automaticReply)
            draft = ""
            session.errors.remove(thread.id)
            if (ai && from == Speaker.You) session.generate(store, owner, username, thread, partner)
            session.refresh()
        }
    }
    LaunchedEffect(thread.id, messages.lastOrNull()?.id) {
        if (thread.unread > 0) {
            store.markRead(owner, thread.id)
            session.refresh()
        }
        if (messages.isNotEmpty()) list.scrollToItem(0)
    }
    val streamVisible = busy && streamedText.isNotEmpty()
    LaunchedEffect(streamVisible) {
        if (streamVisible && list.firstVisibleItemIndex == 0) list.scrollToItem(0)
    }
    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically) {
        PartnerAction(BackIcon, "Back to chats", onClick = close)
        ChatAvatar(partner.title, partner.avatar, decode)
        Column(Modifier.weight(1f)) {
            Text(thread.title.ifBlank { partner.title }, style = MaterialTheme.typography.h6,
                overflow = TextOverflow.Ellipsis, maxLines = 1)
            Text(if (ai) "${modelPreferences.modelFor(thread).ifBlank { "Choose a model" }} · ${thread.tokens} tokens" else "${partner.title} · Manual",
                maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.caption)
        }
        PartnerAction(SettingsIcon, "Conversation settings", enabled = !busy, onClick = { settings = true })
    }
    Divider()
    LazyColumn(
        Modifier.weight(1f).fillMaxWidth(), state = list, reverseLayout = true,
        contentPadding = PaddingValues(vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (streamVisible) item(key = "streaming") {
            Surface(Modifier.fillMaxWidth(0.84f).widthIn(max = 560.dp), shape = RoundedCornerShape(18.dp)) {
                Box(Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) {
                    MarkdownLore(streamedText, compact = true)
                }
            }
        }
        items(messages.asReversed(), key = { it.id }) { message ->
            val alignment = when (message.speaker) {
                Speaker.You -> Alignment.CenterEnd
                Speaker.Partner -> Alignment.CenterStart
                Speaker.Scene -> Alignment.Center
            }
            Box(Modifier.fillMaxWidth(), contentAlignment = alignment) {
                if (message.speaker == Speaker.Scene) {
                    Text(message.body, Modifier.combinedClickable(onClick = {}, onLongClick = { actionMessage = message })
                        .padding(8.dp), fontStyle = FontStyle.Italic, style = MaterialTheme.typography.body2)
                } else {
                    val mine = message.speaker == Speaker.You
                    Surface(
                        Modifier.fillMaxWidth(0.84f).widthIn(max = 560.dp)
                            .combinedClickable(onClick = {}, onLongClick = { actionMessage = message }),
                        color = if (mine) MaterialTheme.colors.primary else MaterialTheme.colors.surface,
                        contentColor = if (mine) MaterialTheme.colors.onPrimary else MaterialTheme.colors.onSurface,
                        shape = RoundedCornerShape(topStart = 18.dp, topEnd = 18.dp,
                            bottomStart = if (mine) 18.dp else 5.dp, bottomEnd = if (mine) 5.dp else 18.dp),
                    ) {
                        Column(Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) {
                            MarkdownLore(message.body, compact = true)
                            Text(chatTime(message.timestamp), style = MaterialTheme.typography.caption,
                                modifier = Modifier.align(Alignment.End).padding(top = 4.dp))
                        }
                    }
                }
            }
        }

    }
    if (busy) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            LinearProgressIndicator(Modifier.weight(1f))
            TextButton(onClick = { session.stop(store, owner, thread) }) { Text("Stop") }
        }
    }
    session.errors[thread.id]?.let { error ->
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(error, Modifier.weight(1f), color = MaterialTheme.colors.error, style = MaterialTheme.typography.body2)
            TextButton(onClick = { session.generate(store, owner, username, thread, partner) }) { Text("Retry") }
        }
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically) {
        ChatMenu("From", (if (ai) listOf(Speaker.You, Speaker.Scene) else Speaker.entries),
            { if (it == Speaker.Partner) partner.title else it.name },
            current = if (ai && speaker == Speaker.Partner) Speaker.You else speaker, select = { speaker = it })
        if (!ai) TextButton(onClick = { repliesOpen = true }) { Text("Saved replies") }
        if (ai && !busy) TextButton(onClick = { session.generate(store, owner, username, thread, partner) }) { Text("AI reply") }
    }
    Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically) {
        OutlinedTextField(draft, { draft = it }, Modifier.weight(1f), shape = RoundedCornerShape(20.dp),
            maxLines = 4, label = { Text(if (speaker == Speaker.Scene) "Scene note" else "Message") })
        Button(onClick = send, enabled = draft.isNotBlank() && !busy, shape = CircleShape,
            modifier = Modifier.heightIn(min = 48.dp)) { Text("Send") }
    }
    if (settings) {
        ThreadSettings(owner, thread, store, modelPreferences, dismiss = { settings = false }, openProviders = {
            settings = false
            openProviders()
        }, delete = {
            settings = false
            confirmDelete = true
        }, saved = {
            store.save(owner, it)
            session.errors.remove(thread.id)
            session.refresh()
            settings = false
        })
    }
    if (repliesOpen) {
        SavedReplies(owner, partner.id, replies, store, session, close = { repliesOpen = false }, insert = {
            store.append(owner, thread.id, Speaker.Partner, it.body)
            session.refresh()
            repliesOpen = false
        })
    }
    actionMessage?.let { message ->
        AlertDialog(
            onDismissRequest = { actionMessage = null }, title = { Text("Message") },
            text = { Text(message.body, maxLines = 5, overflow = TextOverflow.Ellipsis) },
            confirmButton = {
                TextButton(onClick = {
                    clipboard.setText(AnnotatedString(message.body))
                    actionMessage = null
                }) { Text("Copy") }
            },
            dismissButton = {
                TextButton(enabled = !busy, onClick = {
                    store.deleteMessage(owner, thread.id, message.id)
                    session.refresh()
                    actionMessage = null
                }) { Text("Delete") }
            },
        )
    }
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false }, title = { Text("Delete conversation?") },
            text = { Text("All messages in this conversation will be deleted.") },
            confirmButton = {
                TextButton(onClick = {
                    store.delete(owner, thread.id)
                    session.refresh()
                    close()
                }) { Text("Delete") }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Cancel") } },
        )
    }
}

@Composable
internal fun <T> ChatMenu(label: String, options: List<T>, name: (T) -> String, current: T, select: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        OutlinedButton(onClick = { open = true }, shape = CircleShape,
            modifier = Modifier.heightIn(min = 48.dp)) {
            Text("$label · ${name(current)} ▾", maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        DropdownMenu(open, { open = false }, modifier = Modifier.heightIn(max = 340.dp)) {
            options.forEach { item ->
                DropdownMenuItem(onClick = { select(item); open = false }) { Text(name(item)) }
            }
        }
    }
}

private fun chatTime(timestamp: Long): String {
    val zone = ZoneId.systemDefault()
    val date = Instant.ofEpochMilli(timestamp).atZone(zone)
    val today = java.time.LocalDate.now(zone)
    val formatter = if (date.toLocalDate() == today) DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)
        else DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT)
    return formatter.format(date)
}
