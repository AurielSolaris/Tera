package tera.alarms

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.BackIcon
import tera.Choice
import tera.PartnerAction
import tera.ProfileError
import tera.partners.PartnerStore
import tera.partners.PartnerSummary

private val clockFormat = DateTimeFormatter.ofPattern("HH:mm")

@Composable
internal fun UpcomingHomeAlarms(store: AlarmStore, owner: String) {
    val upcoming by produceState<List<Pair<TeraAlarm, Instant>>>(emptyList(), store, owner) {
        while (true) {
            value = withContext(Dispatchers.IO) {
                runCatching {
                    val now = Instant.now()
                    store.list(owner).mapNotNull { alarm ->
                        alarm.next(now)?.takeIf { it < now.plusSeconds(30 * 60) }?.let { alarm to it }
                    }.sortedBy { it.second }
                }.getOrDefault(emptyList())
            }
            delay(5_000)
        }
    }
    if (upcoming.isNotEmpty()) {
        Text("Upcoming alarms", style = MaterialTheme.typography.subtitle1)
        upcoming.forEach { (alarm, occurrence) ->
            val time = occurrence.atZone(java.time.ZoneId.systemDefault()).toLocalTime()
            Text("${time.format(clockFormat)} · ${alarm.title}", style = MaterialTheme.typography.body2)
        }
    }
}

@Composable
internal fun AlarmTimeFields(time: LocalTime, select: (LocalTime) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Choice("Hour", time.hour, (0..23).toList(), { it.toString().padStart(2, '0') }, { select(time.withHour(it)) })
        Choice("Minute", time.minute, (0..59).toList(), { it.toString().padStart(2, '0') }, { select(time.withMinute(it)) })
    }
}

@Composable
internal fun AlarmScreen(
    owner: String,
    store: AlarmStore,
    partners: PartnerStore,
    changed: () -> Unit,
    controls: @Composable () -> Unit,
    tonePicker: @Composable (String, (String) -> Unit) -> Unit,
    timePicker: @Composable (LocalTime, (LocalTime) -> Unit) -> Unit,
    handleBack: @Composable (Boolean, () -> Unit) -> Unit,
    close: () -> Unit,
) {
    var revision by remember { mutableIntStateOf(0) }
    var adding by rememberSaveable { mutableStateOf(false) }
    var editing by rememberSaveable { mutableStateOf<String?>(null) }
    var deleting by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf(false) }
    var now by remember { mutableStateOf(Instant.now()) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        while (true) {
            now = Instant.now()
            delay(1000)
        }
    }
    val data by produceState<Result<Pair<List<TeraAlarm>, List<PartnerSummary>>>?>(null, owner, revision) {
        value = withContext(Dispatchers.IO) { runCatching { store.list(owner) to partners.list(owner) } }
    }
    val loaded = data?.getOrNull()
    val alarms = loaded?.first.orEmpty()
    val characters = loaded?.second.orEmpty()
    val existing = alarms.firstOrNull { it.id == editing }

    fun update(action: () -> Unit) {
        busy = true
        error = false
        scope.launch {
            val saved = withContext(Dispatchers.IO) { runCatching(action).isSuccess }
            busy = false
            error = !saved
            if (saved) {
                adding = false
                editing = null
                deleting = false
                revision++
                changed()
            }
        }
    }
    fun back() {
        error = false
        when {
            deleting -> deleting = false
            editing != null || adding -> {
                editing = null
                adding = false
            }
            else -> close()
        }
    }
    handleBack(true) { if (!busy) back() }

    if (adding || existing != null) {
        key(existing?.id) {
            AlarmEditor(existing, characters, tonePicker, timePicker, busy, error, ::back,
                onDelete = if (existing != null) ({ deleting = true }) else null,
                onSave = { alarm -> update { store.save(owner, alarm) } },
            )
        }
    } else {
        AlarmPage("Alarms", "Back to Home", ::back) {
            controls()
            Button(onClick = { adding = true }, enabled = loaded != null, modifier = Modifier.heightIn(min = 48.dp)) {
                Text("Add alarm")
            }
            when {
                data == null -> Text("Loading alarms…")
                loaded == null -> {
                    ProfileError("Could not load alarms.")
                    TextButton(onClick = { revision++ }) { Text("Retry") }
                }
                alarms.isEmpty() -> Text("No alarms yet.")
                else -> alarms.forEach { alarm ->
                    val next = alarm.next(now)
                    val assigned = characters.filter { it.id in alarm.partners }.joinToString { it.title }
                    OutlinedButton(
                        onClick = { editing = alarm.id },
                        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                    ) {
                        Column(Modifier.fillMaxWidth()) {
                            Text("${alarm.time.format(clockFormat)} · ${alarm.title}")
                            Text(
                                (if (next == null) "Off" else alarm.repeatLabel()) +
                                    if (assigned.isBlank()) "" else " · $assigned",
                                style = MaterialTheme.typography.caption,
                            )
                        }
                    }
                }
            }
        }
    }

    if (deleting && existing != null) {
        AlertDialog(
            onDismissRequest = { if (!busy) back() },
            title = { Text("Delete alarm?") },
            text = {
                Column {
                    Text(existing.title)
                    if (error) ProfileError("Could not delete this alarm. Try again.")
                }
            },
            confirmButton = {
                TextButton(onClick = { update { store.delete(owner, existing.id) } }, enabled = !busy) { Text("Delete") }
            },
            dismissButton = { TextButton(onClick = ::back, enabled = !busy) { Text("Cancel") } },
        )
    }
}

@Composable
private fun AlarmPage(
    title: String,
    backLabel: String,
    back: () -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    Scaffold(
        topBar = {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                PartnerAction(BackIcon, backLabel, onClick = back)
                Text(title, style = MaterialTheme.typography.h4)
            }
        },
    ) { padding ->
        Column(
            Modifier.padding(padding).fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            content = content,
        )
    }
}

private fun TeraAlarm.repeatLabel(): String = when (days) {
    0 -> "Once"
    127 -> "Every day"
    else -> DayOfWeek.entries.filter { days and (1 shl (it.value - 1)) != 0 }
        .joinToString { it.getDisplayName(TextStyle.SHORT, Locale.getDefault()) }
}

@Composable
private fun AlarmEditor(
    existing: TeraAlarm?,
    characters: List<PartnerSummary>,
    tonePicker: @Composable (String, (String) -> Unit) -> Unit,
    timePicker: @Composable (LocalTime, (LocalTime) -> Unit) -> Unit,
    busy: Boolean,
    error: Boolean,
    back: () -> Unit,
    onDelete: (() -> Unit)?,
    onSave: (TeraAlarm) -> Unit,
) {
    var title by rememberSaveable { mutableStateOf(existing?.title.orEmpty()) }
    var minuteOfDay by rememberSaveable { mutableIntStateOf(existing?.time?.toSecondOfDay()?.div(60) ?: 420) }
    val time = LocalTime.ofSecondOfDay(minuteOfDay.toLong() * 60)
    var message by rememberSaveable { mutableStateOf(existing?.message.orEmpty()) }
    var days by rememberSaveable { mutableIntStateOf(existing?.days ?: 0) }
    var enabled by rememberSaveable { mutableStateOf(existing == null || existing.next(Instant.now()) != null) }
    var tone by rememberSaveable { mutableStateOf(existing?.tone ?: "dawn") }
    var selectedPartners by rememberSaveable { mutableStateOf(ArrayList(existing?.partners.orEmpty())) }
    AlarmPage(if (existing == null) "Add alarm" else "Edit alarm", "Back to alarms", { if (!busy) back() }) {
        if (error) ProfileError("Could not save this alarm. Try again.")
        OutlinedTextField(title, { if (it.length <= 80) title = it }, label = { Text("Name") }, singleLine = true, modifier = Modifier.fillMaxWidth())
        timePicker(time) { minuteOfDay = it.toSecondOfDay() / 60 }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Switch(enabled, { enabled = it })
            Spacer(Modifier.width(8.dp))
            Text(if (enabled) "Enabled" else "Disabled")
        }
        Text("Repeat days", style = MaterialTheme.typography.subtitle2)
        DayOfWeek.entries.chunked(4).forEach { week ->
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                week.forEach { day ->
                    val bit = 1 shl (day.value - 1)
                    val checked = days and bit != 0
                    OutlinedButton(
                        onClick = { days = days xor bit },
                        modifier = Modifier.weight(1f).heightIn(min = 48.dp).semantics {
                            selected = checked
                            contentDescription = day.getDisplayName(TextStyle.FULL, Locale.getDefault())
                        },
                        contentPadding = PaddingValues(2.dp),
                        colors = ButtonDefaults.outlinedButtonColors(
                            backgroundColor = if (checked) MaterialTheme.colors.primary else MaterialTheme.colors.surface,
                            contentColor = if (checked) MaterialTheme.colors.onPrimary else MaterialTheme.colors.onSurface,
                        ),
                    ) { Text(day.getDisplayName(TextStyle.SHORT, Locale.getDefault())) }
                }
                repeat(4 - week.size) { Spacer(Modifier.weight(1f)) }
            }
        }
        if (days == 0) Text("Rings once", style = MaterialTheme.typography.caption)
        OutlinedTextField(message, { if (it.length <= 500) message = it },
            label = { Text("Message (optional)") }, maxLines = 4, modifier = Modifier.fillMaxWidth())
        tonePicker(tone) { tone = it }
        Text("Assign characters (optional)", style = MaterialTheme.typography.subtitle2)
        if (characters.isEmpty()) Text("No characters available.")
        characters.forEach { partner ->
            val checked = partner.id in selectedPartners
            Row(
                Modifier.fillMaxWidth().heightIn(min = 48.dp).toggleable(checked, role = Role.Checkbox) {
                    selectedPartners = ArrayList(if (it) selectedPartners + partner.id else selectedPartners - partner.id)
                },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Checkbox(checked, onCheckedChange = null)
                Spacer(Modifier.width(8.dp))
                Text(partner.title)
            }
        }
        Button(modifier = Modifier.heightIn(min = 48.dp), enabled = !busy && title.isNotBlank(), onClick = {
            val alarm = existing ?: TeraAlarm(title = title.trim(), time = time)
            val rearmed = existing == null || alarm.next(Instant.now()) == null || alarm.time != time || alarm.days != days
            onSave(alarm.copy(
                title = title.trim(), time = time, days = days, message = message.trim(),
                tone = tone, enabled = enabled, partners = selectedPartners.toSet(),
                armedAt = if (rearmed) System.currentTimeMillis() else alarm.armedAt,
            ))
        }) { Text("Save alarm") }
        if (onDelete != null) TextButton(onClick = onDelete, enabled = !busy) { Text("Delete alarm") }
    }
}
