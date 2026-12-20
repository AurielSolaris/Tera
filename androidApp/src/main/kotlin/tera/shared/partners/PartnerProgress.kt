package tera.partners

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import tera.alarms.AlarmStore
import tera.chat.ChatStore
import tera.lore.LoreStore
import tera.worlds.WorldStore

private data class PartnerActivity(
    val partner: Partner,
    val chats: Int,
    val lore: Int,
    val worlds: Int,
    val alarms: Int,
)

@Composable
internal fun PartnerProgress(
    owner: String,
    id: String,
    partners: PartnerStore,
    chats: ChatStore,
    lore: LoreStore,
    worlds: WorldStore,
    alarms: AlarmStore,
    editAnniversary: () -> Unit,
    openChats: () -> Unit,
) {
    var retry by remember { mutableIntStateOf(0) }
    val data by produceState<Result<PartnerActivity?>?>(null, owner, id, retry) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                partners.load(owner, id)?.let { partner ->
                    PartnerActivity(
                        partner, chats.countForPartner(owner, id), lore.listForPartner(owner, id).size,
                        worlds.forPartner(owner, id).size, alarms.list(owner).count { id in it.partners },
                    )
                }
            }
        }
    }
    val result = data
    val activity = result?.getOrNull()
    if (activity == null) {
        Text(when {
            result == null -> "Loading progress…"
            result.isFailure -> "Could not load partner progress."
            else -> "This partner could not be found."
        })
        if (result?.isFailure == true) TextButton(onClick = { retry++ }) { Text("Retry") }
        return
    }
    val today by produceState(LocalDate.now()) {
        while (true) {
            delay(30_000)
            value = LocalDate.now()
        }
    }
    val anniversary = activity.partner.anniversary
    val timeline = anniversary?.let { partnerTimeline(it, today) }
    val dateFormat = remember { DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM) }
    Text(activity.partner.title, style = MaterialTheme.typography.h4)
    Surface(Modifier.fillMaxWidth(), shape = RoundedCornerShape(20.dp)) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Time together", style = MaterialTheme.typography.h6)
            when {
                anniversary == null -> {
                    Text("Add an anniversary to start tracking time together.")
                    OutlinedButton(onClick = editAnniversary) { Text("Set anniversary") }
                }
                timeline == null -> {
                    Text("Starts ${anniversary.format(dateFormat)}")
                    OutlinedButton(onClick = editAnniversary) { Text("Edit anniversary") }
                }
                else -> {
                    Text("${quantity(timeline.years, "year")} · ${quantity(timeline.months, "month")}",
                        style = MaterialTheme.typography.h5)
                    Text("Together since ${anniversary.format(dateFormat)}", style = MaterialTheme.typography.body2)
                    Divider()
                    Text("Relationship year ${timeline.years + 1}", style = MaterialTheme.typography.subtitle1)
                    YearProgress(timeline)
                    Text("${quantity(timeline.months, "month")} and ${quantity(timeline.days, "day")} completed",
                        style = MaterialTheme.typography.body2)
                    Text("${timeline.currentYearStart.format(dateFormat)} → ${timeline.nextAnniversary.format(dateFormat)}",
                        style = MaterialTheme.typography.caption)
                }
            }
        }
    }
    Text("Linked activity", style = MaterialTheme.typography.h5)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        ProgressMetric("Chats", activity.chats, Modifier.weight(1f))
        ProgressMetric("Lore entries", activity.lore, Modifier.weight(1f))
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        ProgressMetric("Worlds", activity.worlds, Modifier.weight(1f))
        ProgressMetric("Alarms", activity.alarms, Modifier.weight(1f))
    }
    OutlinedButton(onClick = openChats) { Text("Open partner chats") }
}

private fun quantity(value: Int, unit: String) = "$value $unit${if (value == 1) "" else "s"}"

@Composable
private fun ProgressMetric(label: String, count: Int, modifier: Modifier) {
    Surface(modifier, shape = RoundedCornerShape(16.dp)) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(count.toString(), style = MaterialTheme.typography.h5)
            Text(label, style = MaterialTheme.typography.body2)
        }
    }
}

@Composable
private fun YearProgress(timeline: PartnerTimeline) {
    val colors = MaterialTheme.colors
    val track = lerp(colors.surface, colors.onSurface, 0.18f)
    val completed = timeline.months + timeline.monthFraction
    Canvas(Modifier.fillMaxWidth().height(20.dp).semantics {
        progressBarRangeInfo = ProgressBarRangeInfo(completed, 0f..12f)
    }) {
        val spacing = 4.dp.toPx().coerceAtMost(size.width / 24f)
        val segment = (size.width - 11 * spacing) / 12
        val radius = CornerRadius(4.dp.toPx().coerceAtMost(segment / 2))
        for (month in 0 until 12) {
            val left = month * (segment + spacing)
            val fill = (completed - month).coerceIn(0f, 1f) * segment
            drawRoundRect(track, Offset(left, 0f), Size(segment, size.height), radius)
            if (fill > 0f) {
                drawRoundRect(colors.primary, Offset(left, 0f), Size(fill, size.height),
                    CornerRadius(radius.x.coerceAtMost(fill / 2)))
            }
        }
    }
}
