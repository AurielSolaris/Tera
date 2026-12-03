package tera.android

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaPlayer
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.dp
import java.io.File
import java.io.RandomAccessFile
import java.util.Locale
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.Choice
import tera.ProfileError
import tera.alarms.bundledAlarmTones

private const val CLIP_SECONDS = 10.0
private val clipId = Regex("[0-9a-f-]{36}")

private fun toneFile(context: Context, id: String) = File(File(context.filesDir, "alarm-tones"), "$id.wav")

internal fun alarmTonePlayer(context: Context, tone: String, usage: Int): MediaPlayer {
    val attributes = AudioAttributes.Builder().setUsage(usage).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
    val id = tone.removePrefix("clip:")
    val custom = tone.startsWith("clip:") && clipId.matches(id)
    return if (custom && toneFile(context, id).isFile) {
        playFile(toneFile(context, id), attributes)
    } else {
        val resource = when (tone) {
            "petals" -> R.raw.alarm_petals
            "orbit" -> R.raw.alarm_orbit
            else -> R.raw.alarm_dawn
        }
        checkNotNull(MediaPlayer.create(context, resource, attributes, 0))
    }
}

private fun playFile(file: File, attributes: AudioAttributes): MediaPlayer = MediaPlayer().apply {
    try {
        setAudioAttributes(attributes)
        setDataSource(file.absolutePath)
        prepare()
    } catch (error: Exception) {
        release()
        throw error
    }
}

private inline fun <T> withMp3(context: Context, uri: Uri, read: (MediaExtractor, MediaFormat) -> T): T {
    val extractor = MediaExtractor()
    try {
        extractor.setDataSource(context, uri, null)
        val track = (0 until extractor.trackCount).firstOrNull {
            extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME) == "audio/mpeg"
        } ?: error("Choose an MP3 audio file.")
        extractor.selectTrack(track)
        return read(extractor, extractor.getTrackFormat(track))
    } finally {
        extractor.release()
    }
}

private fun writeClip(context: Context, uri: Uri, start: Double, target: File) {
    val from = (start * 1_000_000).toLong()
    val until = from + (CLIP_SECONDS * 1_000_000).toLong()
    withMp3(context, uri) { extractor, format ->
        extractor.seekTo(from, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        format.setInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
        val codec = MediaCodec.createDecoderByType("audio/mpeg")
        try {
            codec.configure(format, null, null, 0)
            codec.start()
            RandomAccessFile(target, "rw").use { file ->
                file.setLength(44)
                file.seek(44)
                val info = MediaCodec.BufferInfo()
                var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                var submittedEnd = false
                var finished = false
                var bytesWritten = 0
                val deadline = System.nanoTime() + 8_000_000_000L
                while (!finished && System.nanoTime() < deadline) {
                    if (!submittedEnd) {
                        val input = codec.dequeueInputBuffer(5_000)
                        if (input >= 0) {
                            val sampleTime = extractor.sampleTime
                            val buffer = checkNotNull(codec.getInputBuffer(input))
                            val size = if (sampleTime in 0 until until) extractor.readSampleData(buffer, 0) else -1
                            if (size < 0) {
                                codec.queueInputBuffer(input, 0, 0, until, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                submittedEnd = true
                            } else {
                                codec.queueInputBuffer(input, 0, size, sampleTime, 0)
                                extractor.advance()
                            }
                        }
                    }
                    when (val output = codec.dequeueOutputBuffer(info, 5_000)) {
                        MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            val decoded = codec.outputFormat
                            check(!decoded.containsKey(MediaFormat.KEY_PCM_ENCODING) ||
                                decoded.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_16BIT)
                            rate = decoded.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            channels = decoded.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            check(rate in 8_000..48_000 && channels in 1..2)
                        }
                        else -> if (output >= 0) {
                            val frameSize = channels * 2
                            val frames = info.size / frameSize
                            val first = ((from - info.presentationTimeUs) * rate + 999_999)
                                .div(1_000_000).coerceIn(0, frames.toLong()).toInt()
                            val end = ((until - info.presentationTimeUs) * rate + 999_999)
                                .div(1_000_000).coerceIn(0, frames.toLong()).toInt()
                            val count = minOf((end - first) * frameSize, (rate * CLIP_SECONDS).toInt() * frameSize - bytesWritten)
                            if (count > 0) {
                                val decoded = checkNotNull(codec.getOutputBuffer(output))
                                decoded.position(info.offset + first * frameSize)
                                val pcm = ByteArray(count)
                                decoded.get(pcm)
                                file.write(pcm)
                                bytesWritten += count
                            }
                            finished = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                            codec.releaseOutputBuffer(output, false)
                        }
                    }
                }
                check(finished && bytesWritten > 0) { "Could not decode this MP3 clip." }
                file.seek(0)
                file.writeBytes("RIFF")
                file.writeInt(Integer.reverseBytes(36 + bytesWritten))
                file.writeBytes("WAVEfmt ")
                file.writeInt(Integer.reverseBytes(16))
                file.writeShort(java.lang.Short.reverseBytes(1).toInt())
                file.writeShort(java.lang.Short.reverseBytes(channels.toShort()).toInt())
                file.writeInt(Integer.reverseBytes(rate))
                file.writeInt(Integer.reverseBytes(rate * channels * 2))
                file.writeShort(java.lang.Short.reverseBytes((channels * 2).toShort()).toInt())
                file.writeShort(java.lang.Short.reverseBytes(16).toInt())
                file.writeBytes("data")
                file.writeInt(Integer.reverseBytes(bytesWritten))
            }
        } finally {
            codec.release()
        }
    }
}

private data class Mp3Source(val uri: Uri, val seconds: Double)

@Composable
internal fun AndroidAlarmTonePicker(context: Context, tone: String, select: (String) -> Unit) {
    var source by remember { mutableStateOf<Mp3Source?>(null) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf(false) }
    var player by remember { mutableStateOf<MediaPlayer?>(null) }
    val scope = rememberCoroutineScope()
    val previewAttributes = remember {
        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
    }
    fun preview(create: () -> MediaPlayer) {
        player?.release()
        player = null
        runCatching { create().apply { start() } }
            .onSuccess { player = it }
            .onFailure { error = true }
    }
    DisposableEffect(Unit) { onDispose { player?.release() } }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            busy = true
            error = false
            scope.launch {
                val opened = withContext(Dispatchers.IO) {
                    runCatching {
                        val duration = withMp3(context, uri) { _, format -> format.getLong(MediaFormat.KEY_DURATION) }
                        check(duration > 0)
                        Mp3Source(uri, duration / 1_000_000.0)
                    }
                }
                source = opened.getOrNull()
                error = opened.isFailure
                busy = false
            }
        }
    }
    val choices = if (tone.startsWith("clip:")) bundledAlarmTones.keys.toList() + tone else bundledAlarmTones.keys.toList()
    Choice("Tone", tone, choices, { bundledAlarmTones[it] ?: "Custom MP3 clip" }, { select(it) })
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        TextButton(onClick = { error = false; preview { alarmTonePlayer(context, tone, AudioAttributes.USAGE_MEDIA) } },
            enabled = !busy) { Text("Preview") }
        TextButton(onClick = { pick.launch(arrayOf("audio/mpeg", "audio/mp3")) }, enabled = !busy) { Text("Choose MP3") }
    }
    if (error && source == null) ProfileError("Could not open or play that MP3.")
    source?.let { mp3 ->
        Mp3Timeline(mp3.seconds, busy, error, dismiss = {
            player?.release()
            player = null
            source = null
            error = false
        }) { start, save ->
            busy = true
            error = false
            scope.launch {
                val result = withContext(Dispatchers.IO) {
                    runCatching {
                        val id = UUID.randomUUID().toString()
                        val target = if (save) toneFile(context, id) else File.createTempFile("alarm-preview", ".wav", context.cacheDir)
                        try {
                            target.parentFile?.mkdirs()
                            writeClip(context, mp3.uri, start, target)
                            if (save) id to null else id to target
                        } catch (failure: Exception) {
                            target.delete()
                            throw failure
                        }
                    }
                }
                busy = false
                error = result.isFailure
                result.onSuccess { (id, file) ->
                    if (file == null) {
                        player?.release()
                        player = null
                        select("clip:$id")
                        source = null
                    } else {
                        try { preview { playFile(file, previewAttributes) } } finally { file.delete() }
                    }
                }
            }
        }
    }
}

@Composable
private fun Mp3Timeline(
    duration: Double,
    busy: Boolean,
    error: Boolean,
    dismiss: () -> Unit,
    submit: (Double, Boolean) -> Unit,
) {
    val maxStart = (duration - CLIP_SECONDS).coerceAtLeast(0.0)
    var startText by remember { mutableStateOf("0") }
    val parsed = startText.replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() && it >= 0 && it <= maxStart }
    val start = parsed ?: 0.0
    val end = (start + CLIP_SECONDS).coerceAtMost(duration)
    val selected = MaterialTheme.colors.primary
    val track = MaterialTheme.colors.onSurface.copy(alpha = 0.18f)
    AlertDialog(
        onDismissRequest = { if (!busy) dismiss() },
        title = { Text("Trim alarm tone") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Move the selection to choose up to 10 seconds.")
                Canvas(Modifier.fillMaxWidth().height(24.dp)) {
                    drawRect(track)
                    val left = (start / duration).toFloat() * size.width
                    val right = (end / duration).toFloat() * size.width
                    drawRect(selected, topLeft = Offset(left, 0f), size = Size(right - left, size.height))
                }
                Slider(
                    value = start.toFloat(),
                    onValueChange = {
                        val numeric = it.toDouble().coerceAtMost(maxStart)
                        startText = numeric.toString()
                    },
                    valueRange = 0f..maxStart.toFloat().coerceAtLeast(0.01f),
                    enabled = !busy && maxStart > 0,
                )
                Text(String.format(Locale.getDefault(), "%.1f–%.1f s of %.1f s", start, end, duration))
                OutlinedTextField(startText, { if (it.length <= 24) startText = it },
                    label = { Text("Start in seconds") }, isError = parsed == null, singleLine = true, enabled = !busy)
                TextButton(onClick = { submit(start, false) }, enabled = !busy && parsed != null) { Text("Preview clip") }
                if (error) ProfileError("Could not create this clip.")
            }
        },
        confirmButton = {
            TextButton(onClick = { submit(start, true) }, enabled = !busy && parsed != null) { Text("Use clip") }
        },
        dismissButton = { TextButton(onClick = dismiss, enabled = !busy) { Text("Cancel") } },
    )
}
