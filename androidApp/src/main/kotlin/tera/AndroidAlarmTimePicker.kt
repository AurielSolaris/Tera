package tera.android

import android.app.TimePickerDialog
import android.content.Context
import android.text.format.DateFormat
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material.OutlinedButton
import androidx.compose.material.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import java.time.LocalTime
import java.time.format.DateTimeFormatter

@Composable
internal fun AndroidAlarmTimePicker(context: Context, time: LocalTime, select: (LocalTime) -> Unit) {
    var picking by rememberSaveable { mutableStateOf(false) }
    val onSelect by rememberUpdatedState(select)
    val is24Hour = DateFormat.is24HourFormat(context)
    val formatter = remember(is24Hour) {
        DateTimeFormatter.ofPattern(if (is24Hour) "HH:mm" else "h:mm a")
    }
    OutlinedButton(onClick = { picking = true }, modifier = Modifier.heightIn(min = 48.dp)) {
        Text("Set time · ${time.format(formatter)}")
    }
    if (picking) {
        DisposableEffect(context) {
            val dialog = TimePickerDialog(context, { _, hour, minute ->
                onSelect(LocalTime.of(hour, minute))
            }, time.hour, time.minute, is24Hour)
            dialog.setOnDismissListener { picking = false }
            dialog.show()
            onDispose {
                dialog.setOnDismissListener(null)
                dialog.dismiss()
            }
        }
    }
}
