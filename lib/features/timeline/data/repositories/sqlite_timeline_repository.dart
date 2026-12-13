import '../../../../core/database/wasel_database.dart';
import '../../domain/entities/timeline_entry.dart';
import '../../domain/repositories/timeline_repository.dart';

class SqliteTimelineRepository implements TimelineRepository {
  SqliteTimelineRepository(this._database);
  final WaselDatabase _database;

  @override
  Future<void> addEntry(TimelineEntry entry) async {
    final db = await _database.database;
    await db.insert('timeline_entries', {
      'id': entry.id,
      'contact_id': entry.contactId,
      'event_type': entry.type.name,
      'title': entry.title,
      'description': entry.description,
      'occurred_at': entry.occurredAt.toUtc().toIso8601String(),
      'related_entity_id': entry.relatedEntityId,
      'metadata_json': entry.metadataJson,
    });
  }

  @override
  Future<List<TimelineEntry>> getEntriesForContact(
    String contactId, {
    TimelineEventType? type,
    DateTime? from,
    DateTime? until,
    int? limit,
    int offset = 0,
  }) async {
    if (offset < 0 || (limit != null && limit <= 0)) {
      throw ArgumentError('Pagination values must be positive.');
    }
    final clauses = <String>['contact_id = ?'];
    final args = <Object?>[contactId];
    if (type != null) {
      clauses.add('event_type = ?');
      args.add(type.name);
    }
    if (from != null) {
      clauses.add('occurred_at >= ?');
      args.add(from.toUtc().toIso8601String());
    }
    if (until != null) {
      clauses.add('occurred_at <= ?');
      args.add(until.toUtc().toIso8601String());
    }
    final db = await _database.database;
    final rows = await db.query(
      'timeline_entries',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC, rowid DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> deleteEntry(String entryId) async {
    final db = await _database.database;
    await db.delete('timeline_entries', where: 'id = ?', whereArgs: [entryId]);
  }

  @override
  Future<void> deleteEntriesForContact(String contactId) async {
    final db = await _database.database;
    await db.delete('timeline_entries', where: 'contact_id = ?', whereArgs: [contactId]);
  }

  TimelineEntry _fromRow(Map<String, Object?> row) => TimelineEntry(
        id: row['id']! as String,
        contactId: row['contact_id']! as String,
        type: TimelineEventType.values.firstWhere(
          (value) => value.name == row['event_type'],
          orElse: () => TimelineEventType.contactUpdated,
        ),
        title: row['title']! as String,
        description: row['description'] as String?,
        occurredAt: DateTime.parse(row['occurred_at']! as String).toUtc(),
        relatedEntityId: row['related_entity_id'] as String?,
        metadataJson: row['metadata_json'] as String?,
      );
}
