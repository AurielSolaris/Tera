package tera.alarms

import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId
import java.util.UUID
import tera.backup.ImportDatabase

internal const val createAlarmsTable = """
    CREATE TABLE IF NOT EXISTS alarms (
        id TEXT PRIMARY KEY NOT NULL,
        user_uuid TEXT NOT NULL REFERENCES user_profiles(uuid),
        title TEXT NOT NULL,
        time TEXT NOT NULL,
        repeat_days INTEGER NOT NULL,
        message TEXT NOT NULL,
        tone TEXT NOT NULL,
        armed_at INTEGER NOT NULL,
        enabled INTEGER NOT NULL
    )
"""

internal const val createAlarmPartnersTable = """
    CREATE TABLE IF NOT EXISTS alarm_partners (
        alarm_id TEXT NOT NULL REFERENCES alarms(id) ON DELETE CASCADE,
        partner_id TEXT NOT NULL REFERENCES partners(id) ON DELETE CASCADE,
        PRIMARY KEY (alarm_id, partner_id)
    )
"""

data class TeraAlarm(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val time: LocalTime,
    val days: Int = 0,
    val message: String = "",
    val tone: String = "dawn",
    val armedAt: Long = System.currentTimeMillis(),
    val enabled: Boolean = true,
    val partners: Set<String> = emptySet(),
) {
    fun next(after: Instant, zone: ZoneId = ZoneId.systemDefault()): Instant? {
        if (!enabled) return null
        val armed = Instant.ofEpochMilli(armedAt)
        val earliest = maxOf(after, armed)
        val start = (if (days == 0) armed else earliest).atZone(zone).toLocalDate()
        for (offset in 0L..7L) {
            val date = start.plusDays(offset)
            if (days != 0 && days and (1 shl (date.dayOfWeek.value - 1)) == 0) continue
            val occurrence = date.atTime(time).atZone(zone).toInstant()
            if (days == 0 && occurrence > armed) return occurrence.takeIf { it > after }
            if (days != 0 && occurrence > earliest) return occurrence
        }
        return null
    }
}

class AlarmStore(private val open: () -> ImportDatabase) {
    fun list(owner: String): List<TeraAlarm> = open().use { db ->
        val links = mutableMapOf<String, MutableSet<String>>()
        db.query(
            "SELECT alarm_id, partner_id FROM alarm_partners JOIN alarms ON alarms.id = alarm_id WHERE user_uuid = ?",
            listOf(owner),
        ) {
            links.getOrPut(checkNotNull(it.text("alarm_id"))) { mutableSetOf() }.add(checkNotNull(it.text("partner_id")))
        }
        buildList {
            db.query("SELECT * FROM alarms WHERE user_uuid = ? ORDER BY time, title, id", listOf(owner)) {
                val id = checkNotNull(it.text("id"))
                add(TeraAlarm(
                    id = id,
                    title = checkNotNull(it.text("title")),
                    time = LocalTime.parse(it.text("time")),
                    days = checkNotNull(it.number("repeat_days")).toInt(),
                    message = checkNotNull(it.text("message")),
                    tone = checkNotNull(it.text("tone")),
                    armedAt = checkNotNull(it.number("armed_at")),
                    enabled = it.number("enabled") == 1L,
                    partners = links[id].orEmpty(),
                ))
            }
        }
    }

    fun save(owner: String, alarm: TeraAlarm) = open().use { db ->
        db.transaction {
            check(db.insert(
                """
                INSERT INTO alarms (id, user_uuid, title, time, repeat_days, message, tone, armed_at, enabled)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET title = excluded.title, time = excluded.time,
                    repeat_days = excluded.repeat_days, message = excluded.message, tone = excluded.tone,
                    armed_at = excluded.armed_at, enabled = excluded.enabled
                WHERE alarms.user_uuid = excluded.user_uuid
                """.trimIndent(), listOf(alarm.id, owner, alarm.title, alarm.time.toString(),
                    alarm.days, alarm.message, alarm.tone, alarm.armedAt, if (alarm.enabled) 1 else 0),
            ))
            db.insert("DELETE FROM alarm_partners WHERE alarm_id = ?", listOf(alarm.id))
            alarm.partners.forEach { partner ->
                db.insert(
                    "INSERT INTO alarm_partners SELECT ?, id FROM partners WHERE id = ? AND user_uuid = ?",
                    listOf(alarm.id, partner, owner),
                )
            }
        }
    }

    fun delete(owner: String, id: String) {
        open().use { it.insert("DELETE FROM alarms WHERE user_uuid = ? AND id = ?", listOf(owner, id)) }
    }

    private fun disableOnce(owner: String, alarm: TeraAlarm): Boolean = open().use {
        it.insert(
            "UPDATE alarms SET enabled = 0 WHERE user_uuid = ? AND id = ? AND armed_at = ? AND repeat_days = 0 AND enabled = 1",
            listOf(owner, alarm.id, alarm.armedAt),
        )
    }

    internal fun due(owner: String, scheduled: Instant, now: Instant): List<TeraAlarm> =
        list(owner).filter { alarm ->
            val occurrence = alarm.next(scheduled.minusMillis(1))
            occurrence != null && occurrence <= now && (alarm.days != 0 || disableOnce(owner, alarm))
        }
}

internal val bundledAlarmTones = mapOf("dawn" to "Dawn", "petals" to "Petals", "orbit" to "Orbit")
