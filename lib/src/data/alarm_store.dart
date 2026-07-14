import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../models/partner_alarm.dart';
import 'tera_database.dart';

/// Persistence boundary for [PartnerAlarm] records. Same pattern as
/// PartnerStore: SQLite-backed in the app, in-memory in widget tests.
abstract class AlarmStore {
  List<PartnerAlarm> loadAll();
  int save(PartnerAlarm alarm);
  void delete(int id);
}

/// Persistence boundary for [AlarmLog] records.
abstract class AlarmLogStore {
  List<AlarmLog> loadAll();
  int save(AlarmLog log);
  void delete(int id);
}

class SqliteAlarmStore implements AlarmStore {
  SqliteAlarmStore(this._db);

  final TeraDatabase _db;

  @override
  List<PartnerAlarm> loadAll() {
    final rows = _db.db.select('SELECT * FROM partner_alarms');
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  int save(PartnerAlarm a) {
    final values = [
      a.userUuid,
      a.partnerId,
      a.hour,
      a.minute,
      jsonEncode(a.repeatDays),
      jsonEncode(a.messages),
      a.isEnabled ? 1 : 0,
      a.useDefaultFallback ? 1 : 0,
      a.label,
      a.createdAt.millisecondsSinceEpoch,
      a.updatedAt.millisecondsSinceEpoch,
    ];
    if (a.id == 0) {
      _db.db.execute('''
        INSERT INTO partner_alarms
          (user_uuid, partner_id, hour, minute, repeat_days, messages,
           is_enabled, use_default_fallback, label, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''', values);
      a.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE partner_alarms SET
          user_uuid = ?, partner_id = ?, hour = ?, minute = ?,
          repeat_days = ?, messages = ?, is_enabled = ?,
          use_default_fallback = ?, label = ?, created_at = ?, updated_at = ?
        WHERE id = ?
        ''',
        [...values, a.id],
      );
    }
    return a.id;
  }

  @override
  void delete(int id) {
    _db.db.execute('DELETE FROM partner_alarms WHERE id = ?', [id]);
  }

  PartnerAlarm _fromRow(Row row) {
    return PartnerAlarm()
      ..id = row['id'] as int
      ..userUuid = row['user_uuid'] as String
      ..partnerId = row['partner_id'] as int
      ..hour = row['hour'] as int
      ..minute = row['minute'] as int
      ..repeatDays = (jsonDecode(row['repeat_days'] as String) as List)
          .cast<bool>()
      ..messages = (jsonDecode(row['messages'] as String) as List)
          .cast<String>()
      ..isEnabled = (row['is_enabled'] as int) != 0
      ..useDefaultFallback = (row['use_default_fallback'] as int) != 0
      ..label = row['label'] as String?
      ..createdAt = DateTime.fromMillisecondsSinceEpoch(
        row['created_at'] as int,
      )
      ..updatedAt = DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int,
      );
  }
}

class SqliteAlarmLogStore implements AlarmLogStore {
  SqliteAlarmLogStore(this._db);

  final TeraDatabase _db;

  @override
  List<AlarmLog> loadAll() {
    final rows = _db.db.select('SELECT * FROM alarm_logs');
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  int save(AlarmLog l) {
    final values = [
      l.alarmId,
      l.partnerId,
      l.messageSent,
      l.firedAt.millisecondsSinceEpoch,
      l.dismissed ? 1 : 0,
      l.snoozed ? 1 : 0,
      l.snoozedUntil?.millisecondsSinceEpoch,
    ];
    if (l.id == 0) {
      _db.db.execute('''
        INSERT INTO alarm_logs
          (alarm_id, partner_id, message_sent, fired_at, dismissed,
           snoozed, snoozed_until)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''', values);
      l.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE alarm_logs SET
          alarm_id = ?, partner_id = ?, message_sent = ?, fired_at = ?,
          dismissed = ?, snoozed = ?, snoozed_until = ?
        WHERE id = ?
        ''',
        [...values, l.id],
      );
    }
    return l.id;
  }

  @override
  void delete(int id) {
    _db.db.execute('DELETE FROM alarm_logs WHERE id = ?', [id]);
  }

  AlarmLog _fromRow(Row row) {
    final snoozedUntil = row['snoozed_until'] as int?;
    return AlarmLog()
      ..id = row['id'] as int
      ..alarmId = row['alarm_id'] as int
      ..partnerId = row['partner_id'] as int
      ..messageSent = row['message_sent'] as String
      ..firedAt = DateTime.fromMillisecondsSinceEpoch(row['fired_at'] as int)
      ..dismissed = (row['dismissed'] as int) != 0
      ..snoozed = (row['snoozed'] as int) != 0
      ..snoozedUntil = snoozedUntil == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(snoozedUntil);
  }
}

class InMemoryAlarmStore implements AlarmStore {
  final Map<int, PartnerAlarm> _alarms = {};
  int _nextId = 1;

  @override
  List<PartnerAlarm> loadAll() => _alarms.values.toList();

  @override
  int save(PartnerAlarm alarm) {
    if (alarm.id == 0) {
      alarm.id = _nextId++;
    }
    _alarms[alarm.id] = alarm;
    return alarm.id;
  }

  @override
  void delete(int id) => _alarms.remove(id);
}

class InMemoryAlarmLogStore implements AlarmLogStore {
  final Map<int, AlarmLog> _logs = {};
  int _nextId = 1;

  @override
  List<AlarmLog> loadAll() => _logs.values.toList();

  @override
  int save(AlarmLog log) {
    if (log.id == 0) {
      log.id = _nextId++;
    }
    _logs[log.id] = log;
    return log.id;
  }

  @override
  void delete(int id) => _logs.remove(id);
}
