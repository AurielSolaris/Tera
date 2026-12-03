package tera.android

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material.OutlinedButton
import androidx.compose.material.Text
import androidx.compose.runtime.*
import java.time.Instant
import java.util.concurrent.Executors
import tera.alarms.AlarmStore
import tera.alarms.TeraAlarm

internal fun androidAlarmStore(context: Context) =
    AlarmStore { AndroidImportDatabase(AndroidProfileStore(context).writableDatabase, true) }

private const val CHANNEL = "tera_alarms"
private const val NOTIFICATION_ID = 84
private const val ACTION_RING = "tera.alarm.RING"
private const val ACTION_DISMISS = "tera.alarm.DISMISS"
private const val TRIGGER = "trigger"
private val alarmExecutor = Executors.newSingleThreadExecutor()

private fun notificationManager(context: Context) = context.getSystemService(NotificationManager::class.java)
private fun alarmManager(context: Context) = context.getSystemService(AlarmManager::class.java)

private fun createAlarmChannel(context: Context) {
    notificationManager(context).createNotificationChannel(
        NotificationChannel(CHANNEL, "Alarms", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Tera alarm reminders"
            setSound(null, null)
        },
    )
}

private fun notificationsAllowed(context: Context): Boolean =
    notificationManager(context).areNotificationsEnabled() &&
        notificationManager(context).getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE

private fun openTera(context: Context): PendingIntent = PendingIntent.getActivity(
    context, 0,
    Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
    PendingIntent.FLAG_IMMUTABLE,
)

internal fun refreshAndroidAlarms(context: Context, reset: Boolean = false) {
    val app = context.applicationContext
    alarmExecutor.execute {
        runCatching { scheduleAndroidAlarm(app, reset) }
            .onFailure { android.util.Log.e("TeraAlarms", "Could not schedule alarms", it) }
    }
}

private fun scheduleAndroidAlarm(context: Context, reset: Boolean = false) {
    val manager = alarmManager(context)
    val preferences = context.getSharedPreferences("alarm_schedule", Context.MODE_PRIVATE)
    val previous = preferences.getLong(TRIGGER, 0)
    val broadcast = Intent(context, TeraAlarmReceiver::class.java).setAction(ACTION_RING)
    val allowed = manager.canScheduleExactAlarms() && notificationsAllowed(context)
    if (!allowed) {
        PendingIntent.getBroadcast(context, 0, broadcast, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)
            ?.let(manager::cancel)
        preferences.edit().remove(TRIGGER).apply()
        return
    }
    val now = Instant.now()
    // Keep a due broadcast intact when opening the app as the alarm goes off.
    if (!reset && previous in (now.toEpochMilli() - 60_000)..now.toEpochMilli()) return
    val owner = AndroidProfileStore(context).use { it.load()?.uuid }
    val next = owner?.let { androidAlarmStore(context).list(it).mapNotNull { alarm -> alarm.next(now) }.minOrNull() }
    if (next == null) {
        PendingIntent.getBroadcast(context, 0, broadcast, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)
            ?.let(manager::cancel)
        preferences.edit().remove(TRIGGER).apply()
    } else {
        val trigger = next.toEpochMilli()
        val pending = PendingIntent.getBroadcast(context, 0, broadcast.putExtra(TRIGGER, trigger),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        manager.setAlarmClock(AlarmManager.AlarmClockInfo(trigger, openTera(context)), pending)
        preferences.edit().putLong(TRIGGER, trigger).apply()
    }
}

class TeraAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val result = goAsync()
        alarmExecutor.execute {
            try {
                if (intent.action == ACTION_RING) deliver(context, intent.getLongExtra(TRIGGER, 0))
                else scheduleAndroidAlarm(context, reset = true)
            } catch (error: Exception) {
                android.util.Log.e("TeraAlarms", "Could not process alarm", error)
            } finally {
                result.finish()
            }
        }
    }

    private fun deliver(context: Context, trigger: Long) {
        val preferences = context.getSharedPreferences("alarm_schedule", Context.MODE_PRIVATE)
        if (trigger <= 0 || preferences.getLong(TRIGGER, 0) != trigger) return
        preferences.edit().remove(TRIGGER).apply()
        try {
            createAlarmChannel(context)
            if (!notificationsAllowed(context)) return
            val owner = AndroidProfileStore(context).use { it.load()?.uuid } ?: return
            val due = androidAlarmStore(context).due(owner, Instant.ofEpochMilli(trigger), Instant.now())
            if (due.isEmpty()) return
            val partners = AndroidPartnerStore(context).list(owner).associate { it.id to it.title }
            val text = due.joinToString("\n") { alarm -> alarm.notificationLine(partners) }
            val ring = Intent(context, TeraAlarmPlayback::class.java)
                .putExtra("title", due.singleOrNull()?.title ?: "${due.size} Tera alarms")
                .putExtra("text", text)
                .putExtra("tone", due.first().tone)
            context.startForegroundService(ring)
        } finally {
            scheduleAndroidAlarm(context, reset = true)
        }
    }
}

private fun TeraAlarm.notificationLine(names: Map<String, String>): String {
    val characters = partners.mapNotNull(names::get).joinToString()
    return listOf(title, message, characters).filter(String::isNotBlank).joinToString(" · ")
}

class TeraAlarmPlayback : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private val finish = Runnable {
        player?.release()
        player = null
        stopForeground(STOP_FOREGROUND_DETACH)
        stopSelf()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_DISMISS) {
            handler.removeCallbacks(finish)
            stopForeground(STOP_FOREGROUND_REMOVE)
            notificationManager(this).cancel(NOTIFICATION_ID)
            stopSelf()
            return START_NOT_STICKY
        }
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        createAlarmChannel(this)
        val dismiss = PendingIntent.getService(this, 0, Intent(this, TeraAlarmPlayback::class.java)
            .setAction(ACTION_DISMISS), PendingIntent.FLAG_IMMUTABLE)
        val text = intent.getStringExtra("text").orEmpty()
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(intent.getStringExtra("title"))
            .setContentText(text.substringBefore('\n'))
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setCategory(Notification.CATEGORY_ALARM)
            .setContentIntent(openTera(this))
            .setAutoCancel(true)
            .addAction(Notification.Action.Builder(null, "Dismiss", dismiss).build())
            .build()
        startForeground(NOTIFICATION_ID, notification)
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        handler.removeCallbacks(finish)
        player?.release()
        player = runCatching {
            alarmTonePlayer(this, intent.getStringExtra("tone") ?: "dawn", AudioAttributes.USAGE_ALARM)
        }.getOrNull()
        runCatching {
            player?.apply {
                setWakeMode(this@TeraAlarmPlayback, android.os.PowerManager.PARTIAL_WAKE_LOCK)
                isLooping = true
                start()
            }
        }.onFailure { android.util.Log.e("TeraAlarms", "Could not play alarm tone", it) }
        handler.postDelayed(finish, 10_000)
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(finish)
        player?.release()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}

@Composable
internal fun AndroidAlarmControls(context: Context) {
    var checked by remember { mutableIntStateOf(0) }
    val requestNotifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        checked++
        refreshAndroidAlarms(context)
    }
    LaunchedEffect(Unit) { createAlarmChannel(context) }
    val notifications = remember(checked, context) { notificationsAllowed(context) }
    if (!notifications) {
        Text("Allow notifications to receive alarms.")
        OutlinedButton(onClick = {
            if (Build.VERSION.SDK_INT >= 33 &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) requestNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
            else context.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName))
        }) { Text("Allow notifications") }
    }
    if (!alarmManager(context).canScheduleExactAlarms()) {
        Text("Allow Alarms & reminders to ring on time with Tera closed.")
        OutlinedButton(onClick = {
            context.startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${context.packageName}")))
        }) { Text("Allow exact alarms") }
    }
}
