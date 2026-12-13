import '../../../timeline/domain/entities/timeline_entry.dart';
import 'package:sqflite/sqflite.dart';

import '../../../../core/database/wasel_database.dart';
import '../../domain/entities/contact_tag.dart';
import '../../domain/repositories/contact_tag_repository.dart';

/// SQLite implementation of reusable contact tags and their assignments.
class SqliteContactTagRepository implements ContactTagRepository {
  SqliteContactTagRepository(this._database);

  final WaselDatabase _database;

  @override
  Future<List<ContactTag>> getTags({String? searchQuery}) async {
    final db = await _database.database;
    final query = searchQuery?.trim();
    final rows = await db.query(
      'contact_tags',
      where: query == null || query.isEmpty ? null : 'name LIKE ?',
      whereArgs: query == null || query.isEmpty ? null : ['%$query%'],
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<ContactTag?> getTagById(String tagId) async {
    final db = await _database.database;
    final rows = await db.query(
      'contact_tags',
      where: 'id = ?',
      whereArgs: [tagId],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<void> createTag(ContactTag tag) async {
    final db = await _database.database;
    await db.insert('contact_tags', _toRow(tag));
  }

  @override
  Future<void> updateTag(ContactTag tag) async {
    final db = await _database.database;
    final changed = await db.update(
      'contact_tags',
      _toRow(tag)..remove('id'),
      where: 'id = ?',
      whereArgs: [tag.id],
    );
    if (changed == 0) throw StateError('Tag ${tag.id} does not exist.');
  }

  @override
  Future<void> deleteTag(String tagId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final assignments = await txn.query(
        'contact_tag_assignments',
        columns: ['contact_id'],
        where: 'tag_id = ?',
        whereArgs: [tagId],
      );
      for (final assignment in assignments) {
        final contactId = assignment['contact_id']! as String;
        await txn.delete(
          'timeline_entries',
          where: 'related_entity_id = ? AND event_type = ?',
          whereArgs: ['$contactId:$tagId', TimelineEventType.tagAssigned.name],
        );
      }
      await txn.delete('contact_tags', where: 'id = ?', whereArgs: [tagId]);
    });
  }

  @override
  Future<void> assignTag({
    required String contactId,
    required String tagId,
  }) async {
    final db = await _database.database;
    final tag = await getTagById(tagId);
    await db.transaction((txn) async {
      final existing = await txn.query(
        'contact_tag_assignments',
        columns: ['contact_id'],
        where: 'contact_id = ? AND tag_id = ?',
        whereArgs: [contactId, tagId],
        limit: 1,
      );
      if (existing.isNotEmpty) return;
      final assignedAt = DateTime.now().toUtc();
      await txn.insert(
        'contact_tag_assignments',
        {
          'contact_id': contactId,
          'tag_id': tagId,
          'assigned_at': assignedAt.toIso8601String(),
        },
      );
      await txn.insert('timeline_entries', {
        'id': 'tag-event-$contactId-$tagId',
        'contact_id': contactId,
        'event_type': TimelineEventType.tagAssigned.name,
        'title': 'Tag assigned',
        'description': tag?.name,
        'occurred_at': assignedAt.toIso8601String(),
        'related_entity_id': '$contactId:$tagId',
        'metadata_json': null,
      });
    });
  }

  @override
  Future<void> removeTag({
    required String contactId,
    required String tagId,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete(
        'contact_tag_assignments',
        where: 'contact_id = ? AND tag_id = ?',
        whereArgs: [contactId, tagId],
      );
      await txn.delete(
        'timeline_entries',
        where: 'related_entity_id = ? AND event_type = ?',
        whereArgs: ['$contactId:$tagId', TimelineEventType.tagAssigned.name],
      );
    });
  }

  @override
  Future<List<ContactTag>> getTagsForContact(String contactId) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT t.* FROM contact_tags t
      INNER JOIN contact_tag_assignments a ON a.tag_id = t.id
      WHERE a.contact_id = ?
      ORDER BY t.name COLLATE NOCASE ASC
    ''', [contactId]);
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<List<String>> getContactIdsForTag(String tagId) async {
    final db = await _database.database;
    final rows = await db.query(
      'contact_tag_assignments',
      columns: ['contact_id'],
      where: 'tag_id = ?',
      whereArgs: [tagId],
      orderBy: 'assigned_at ASC',
    );
    return rows.map((row) => row['contact_id']! as String).toList(growable: false);
  }

  ContactTag _fromRow(Map<String, Object?> row) => ContactTag(
        id: row['id']! as String,
        name: row['name']! as String,
        colorValue: row['color_value'] as int?,
        createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
      );

  Map<String, Object?> _toRow(ContactTag tag) => {
        'id': tag.id,
        'name': tag.name.trim(),
        'color_value': tag.colorValue,
        'created_at': tag.createdAt.toUtc().toIso8601String(),
      };
}
