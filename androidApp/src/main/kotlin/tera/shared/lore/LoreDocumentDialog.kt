package tera.lore

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.AlertDialog
import androidx.compose.material.Text
import androidx.compose.material.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.Choice
import tera.ProfileError
import tera.ProfileField
import tera.partners.PartnerSummary
import tera.worlds.World

@Composable
internal fun LoreDocumentDialog(
    owner: String,
    store: LoreStore,
    worlds: List<World>,
    partners: List<PartnerSummary>,
    initialWorldId: String?,
    pick: @Composable ((LoreDocumentSource) -> Unit) -> () -> Unit,
    pdf: (ByteArray) -> List<LorePdfPage>,
    close: () -> Unit,
    saved: (List<LoreEntry>) -> Unit,
) {
    var document by remember { mutableStateOf<LoreDocument?>(null) }
    var selectedWorld by remember { mutableStateOf(initialWorldId) }
    var selectedPartner by remember { mutableStateOf<String?>(null) }
    var title by remember { mutableStateOf("") }
    var split by remember { mutableStateOf(DocumentSplit.Single) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val choose = pick { source ->
        if (!busy) {
            busy = true
            error = null
            scope.launch {
                val result = withContext(Dispatchers.IO) { runCatching { readLoreDocument(source, pdf) } }
                busy = false
                result.onSuccess { parsed ->
                    document = parsed
                    title = parsed.title
                    split = DocumentSplit.Single
                    selectedWorld = initialWorldId ?: worlds.firstOrNull { it.name.equals(parsed.worldName, ignoreCase = true) }?.id
                }.onFailure {
                    error = (it as? IllegalArgumentException)?.message
                        ?: "Could not read this document. Check its format and try again."
                }
            }
        }
    }
    val parsed = document
    val drafts = remember(parsed, split, selectedWorld, selectedPartner, title) {
        parsed?.drafts(split, selectedWorld, title.trim()).orEmpty().map { it.copy(partnerId = selectedPartner) }
    }
    AlertDialog(
        onDismissRequest = { if (!busy) close() },
        title = { Text("Import lore document") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (parsed == null) {
                    Text(if (busy) "Reading document…" else "Choose a Markdown, text, PDF, or DOCX document up to 20 MB.")
                } else {
                    Text(parsed.name)
                    ProfileField("Title", title, { title = it }, RoundedCornerShape(12.dp))
                    if (parsed.splitOptions.size > 1) {
                        Choice("Import as", split, parsed.splitOptions, { it.label }, { split = it })
                    }
                    LoreAssignments(
                        worlds, partners, selectedWorld, selectedPartner,
                        { selectedWorld = it }, { selectedPartner = it },
                    )
                    Text(if (drafts.size == 1) "1 entry" else "${drafts.size} entries")
                    drafts.take(5).forEach { Text(it.title) }
                }
                error?.let { ProfileError(it) }
            }
        },
        confirmButton = {
            if (parsed == null) {
                TextButton(onClick = choose, enabled = !busy) { Text("Choose file") }
            } else {
                TextButton(
                    enabled = !busy && title.isNotBlank() && drafts.isNotEmpty(),
                    onClick = {
                        busy = true
                        error = null
                        scope.launch {
                            val result = withContext(Dispatchers.IO) { runCatching { store.saveAll(owner, drafts) } }
                            busy = false
                            if (result.isSuccess) saved(drafts) else error = "Could not save these entries."
                        }
                    },
                ) { Text(if (busy) "Importing…" else "Import") }
            }
        },
        dismissButton = { TextButton(onClick = close, enabled = !busy) { Text("Cancel") } },
    )
}
