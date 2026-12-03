package tera

import androidx.compose.material.AlertDialog
import androidx.compose.material.Text
import androidx.compose.material.TextButton
import androidx.compose.runtime.*
import java.time.Instant
import javax.sound.sampled.AudioSystem
import javax.sound.sampled.Clip
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import tera.alarms.AlarmStore
import tera.alarms.TeraAlarm
import tera.alarms.bundledAlarmTones

private fun desktopAlarmClip(tone: String): Clip {
    val name = tone.takeIf { it in bundledAlarmTones } ?: "dawn"
    return AudioSystem.getClip().apply {
        try {
            val source = checkNotNull(AlarmStore::class.java.getResource("/alarm-tones/alarm_$name.wav"))
            AudioSystem.getAudioInputStream(source).use { open(it) }
        } catch (error: Exception) {
            close()
            throw error
        }
    }
}

@Composable
internal fun DesktopAlarmTonePicker(tone: String, select: (String) -> Unit) {
    var preview by remember { mutableStateOf<Clip?>(null) }
    DisposableEffect(Unit) { onDispose { preview?.close() } }
    Choice("Tone", tone, bundledAlarmTones.keys.toList(), { bundledAlarmTones[it] ?: "Dawn" }, select)
    TextButton(onClick = {
        preview?.close()
        preview = runCatching { desktopAlarmClip(tone).apply { start() } }.getOrNull()
    }) { Text("Preview") }
}

@Composable
internal fun DesktopAlarmMonitor(store: AlarmStore, owner: String) {
    var ringing by remember(owner) { mutableStateOf(emptyList<TeraAlarm>()) }
    var triggered by remember(owner) { mutableStateOf(emptyList<TeraAlarm>()) }
    LaunchedEffect(store, owner) {
        var previous = Instant.now()
        while (true) {
            delay(1000)
            val now = Instant.now()
            val since = maxOf(previous, now.minusSeconds(5))
            val due = withContext(Dispatchers.IO) {
                runCatching { store.due(owner, since.plusMillis(1), now) }.getOrDefault(emptyList())
            }
            if (due.isNotEmpty()) {
                triggered = due
                ringing = ringing + due
            }
            previous = now
        }
    }
    LaunchedEffect(triggered) {
        if (triggered.isNotEmpty()) {
            val clip = runCatching { desktopAlarmClip(triggered.first().tone) }.getOrNull()
            try {
                clip?.loop(Clip.LOOP_CONTINUOUSLY)
                delay(10_000)
            } finally {
                clip?.close()
            }
        }
    }
    if (ringing.isNotEmpty()) {
        val dismiss = { ringing = emptyList(); triggered = emptyList() }
        AlertDialog(
            onDismissRequest = dismiss,
            title = { Text(ringing.singleOrNull()?.title ?: "${ringing.size} Tera alarms") },
            text = { Text(ringing.joinToString("\n") { it.message.ifBlank { it.title } }) },
            confirmButton = { TextButton(onClick = dismiss) { Text("Dismiss") } },
        )
    }
}
