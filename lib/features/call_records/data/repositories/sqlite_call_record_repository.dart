import '../../../../core/database/wasel_database.dart';
import '../../../timeline/domain/entities/timeline_entry.dart';
import '../../domain/entities/call_record.dart';
import '../../domain/repositories/call_record_repository.dart';

/// SQLite call history with a matching timeline event for each stored call.
class SqliteCallRecordRepository implements CallRecordRepository {
  SqliteCallRecordRepository(this._database);

  final WaselDatabase _database;

  @override
  Future<void> addCallRecord(CallRecord record) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert('call_records', _toRow(record));
      await txn.insert('timeline_entries', {
        'id': 'call-event-${record.id}',
        'contact_id': record.contactId,
        'event_type': TimelineEventType.call.name,
        'title': _title(record.direction),
        'description': record.note,
        'occurred_at': record.startedAt.toUtc().toIso8601String(),
        'related_entity_id': record.id,
        'metadata_json': null,
      });
    });
  }

  @override
  Future<CallRecord?> getCallRecordById(String recordId) async {
    final db = await _database.database;
    final rows = await db.query(
      'call_records',
      where: 'id = ?',
      whereArgs: [recordId],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<List<CallRecord>> getCallRecordsForContact(
    String contactId, {
    CallDirection? direction,
    DateTime? from,
    DateTime? to,
    int limit = 50,
    int offset = 0,
  }) async {
    if (limit <= 0 || offset < 0) {
      throw ArgumentError('Limit must be positive and offset cannot be negative.');
    }
    if (from != null && to != null && from.isAfter(to)) {
      throw ArgumentError('The from date must not be after the to date.');
    }
    final clauses = <String>['contact_id = ?'];
    final args = <Object?>[contactId];
    if (direction != null) {
      clauses.add('direction = ?');
      args.add(direction.name);
    }
    if (from != null) {
      clauses.add('started_at >= ?');
      args.add(from.toUtc().toIso8601String());
    }
    if (to != null) {
      clauses.add('started_at <= ?');
      args.add(to.toUtc().toIso8601String());
    }
    final db = await _database.database;
    final rows = await db.query(
      'call_records',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'started_at DESC, rowid DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> updateCallRecordNote(String recordId, String? note) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final changed = await txn.update(
        'call_records',
        {'note': note},
        where: 'id = ?',
        whereArgs: [recordId],
      );
      if (changed == 0) {
        throw StateError('Call record $recordId does not exist.');
      }
      await txn.update(
        'timeline_entries',
        {'description': note},
        where: 'related_entity_id = ? AND event_type = ?',
        whereArgs: [recordId, TimelineEventType.call.name],
      );
    });
  }

  @override
  Future<void> deleteCallRecord(String recordId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('call_records', where: 'id = ?', whereArgs: [recordId]);
      await txn.delete(
        'timeline_entries',
        where: 'related_entity_id = ? AND event_type = ?',
        whereArgs: [recordId, TimelineEventType.call.name],
      );
    });
  }

  String _title(CallDirection direction) => switch (direction) {
        CallDirection.incoming => 'Incoming call',
        CallDirection.outgoing => 'Outgoing call',
        CallDirection.missed => 'Missed call',
        CallDirection.unknown => 'Call',
      };

  Map<String, Object?> _toRow(CallRecord record) => {
        'id': record.id,
        'contact_id': record.contactId,
        'started_at': record.startedAt.toUtc().toIso8601String(),
        'direction': record.direction.name,
        'duration_seconds': record.durationSeconds,
        'phone_number': record.phoneNumber,
        'note': record.note,
      };

  CallRecord _fromRow(Map<String, Object?> row) => CallRecord(
        id: row['id']! as String,
        contactId: row['contact_id']! as String,
        startedAt: DateTime.parse(row['started_at']! as String).toUtc(),
        direction: CallDirection.values.firstWhere(
          (value) => value.name == row['direction'],
          orElse: () => CallDirection.unknown,
        ),
        durationSeconds: row['duration_seconds']! as int,
        phoneNumber: row['phone_number'] as String?,
        note: row['note'] as String?,
      );
}
