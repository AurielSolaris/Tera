package tera.backup

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material.AlertDialog
import androidx.compose.material.Text
import androidx.compose.material.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.unit.dp
import java.io.InputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.ProfileError

@Composable
internal fun ImportBackupDialog(
    importer: BackupImporter,
    pickBackupFile: @Composable ((() -> InputStream) -> Unit) -> () -> Unit,
    externalBackup: (() -> InputStream)?,
    dismiss: () -> Unit,
    imported: (ImportResult) -> Unit,
) {
    val scope = rememberCoroutineScope()
    var backup by remember { mutableStateOf<PreparedBackup?>(null) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var result by remember { mutableStateOf<ImportResult?>(null) }
    fun stage(open: () -> InputStream) {
        if (!busy) {
            busy = true
            error = null
            result = null
            backup = null
            scope.launch {
                var staged: PreparedBackup? = null
                try {
                    withContext(Dispatchers.IO) {
                        staged = importer.prepare(open)
                    }
                    backup = staged
                    staged = null
                } catch (cancelled: kotlinx.coroutines.CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    error = "Could not read a valid Tera backup. Choose a .trbz archive or a standalone SQLite snapshot."
                } finally {
                    staged?.close()
                    busy = false
                }
            }
        }
    }
    val choose = pickBackupFile(::stage)
    var handledExternalBackup by remember { mutableStateOf<(() -> InputStream)?>(null) }
    LaunchedEffect(externalBackup, busy) {
        if (externalBackup != null && externalBackup !== handledExternalBackup && !busy) {
            handledExternalBackup = externalBackup
            stage(externalBackup)
        }
    }
    val candidate = backup
    DisposableEffect(candidate) {
        onDispose { candidate?.close() }
    }
    AlertDialog(
        onDismissRequest = { if (!busy) dismiss() },
        title = { Text("Import Tera backup") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                val completed = result
                when {
                    completed != null -> {
                        Text("Partners imported: ${completed.addedPartners}")
                        if (completed.skippedPartners > 0) Text("Already imported: ${completed.skippedPartners}")
                        if (completed.importedProfile != null) Text("Your profile was imported.")
                    }
                    busy -> Text(if (candidate == null) "Checking backup…" else "Importing backup…")
                    candidate == null -> Text("Choose a Tera .trbz backup or a standalone SQLite database file.")
                    else -> {
                        Text("Profile: ${candidate.username}")
                        Text("Partners in backup: ${candidate.partnerCount}")
                        Text(
                            "Partners will be added to your library. Your existing profile and partners are kept. " +
                                "Worlds, lore, alarms, messages, and gallery images stay in the original backup."
                        )
                    }
                }
                error?.let { ProfileError(it) }
            }
        },
        confirmButton = {
            when {
                result != null -> TextButton(onClick = dismiss) { Text("Done") }
                candidate == null -> TextButton(onClick = choose, enabled = !busy) { Text("Choose file") }
                else -> TextButton(
                    onClick = {
                        busy = true
                        error = null
                        scope.launch {
                            try {
                                val completed = withContext(Dispatchers.IO) { importer.apply(candidate) }
                                result = completed
                                backup = null
                                imported(completed)
                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                error = "Could not import the backup. Your existing records are still in place."
                            } finally {
                                busy = false
                            }
                        }
                    },
                    enabled = !busy,
                ) { Text("Import") }
            }
        },
        dismissButton = {
            if (result == null) TextButton(onClick = dismiss, enabled = !busy) { Text("Cancel") }
        },
    )
}
