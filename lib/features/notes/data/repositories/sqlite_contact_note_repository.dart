import '../../../../core/database/wasel_database.dart';
import '../../../timeline/domain/entities/timeline_entry.dart';
import '../../domain/entities/contact_note.dart';
import '../../domain/repositories/contact_note_repository.dart';

/// SQLite implementation of notes associated with contact profiles.
class SqliteContactNoteRepository implements ContactNoteRepository {
  SqliteContactNoteRepository(this._database);

  final WaselDatabase _database;

  @override
  Future<void> addNote(ContactNote note) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert('contact_notes', _toRow(note));
      await txn.insert('timeline_entries', {
        'id': 'note-event-' + note.id,
        'contact_id': note.contactId,
        'event_type': TimelineEventType.noteAdded.name,
        'title': 'Note added',
        'description': note.body,
        'occurred_at': note.createdAt.toUtc().toIso8601String(),
        'related_entity_id': note.id,
        'metadata_json': null,
      });
    });
  }

  @override
  Future<ContactNote?> getNoteById(String noteId) async {
    final db = await _database.database;
    final rows = await db.query(
      'contact_notes',
      where: 'id = ?',
      whereArgs: [noteId],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<List<ContactNote>> getNotesForContact(
    String contactId, {
    String? searchQuery,
    int limit = 50,
    int offset = 0,
  }) async {
    if (limit <= 0 || offset < 0) {
      throw ArgumentError('Limit must be positive and offset cannot be negative.');
    }
    final query = searchQuery?.trim();
    final db = await _database.database;
    final rows = await db.query(
      'contact_notes',
      where: query == null || query.isEmpty
          ? 'contact_id = ?'
          : 'contact_id = ? AND body LIKE ?',
      whereArgs: query == null || query.isEmpty
          ? [contactId]
          : [contactId, '%${query}%'],
      orderBy: 'updated_at DESC, created_at DESC, rowid DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> updateNote(ContactNote note) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final changed = await txn.update(
        'contact_notes',
        _toRow(note)..remove('id'),
        where: 'id = ?',
        whereArgs: [note.id],
      );
      if (changed == 0) {
        throw StateError('Note ${note.id} does not exist.');
      }
      await txn.update(
        'timeline_entries',
        {'description': note.body, 'occurred_at': note.updatedAt.toUtc().toIso8601String()},
        where: 'related_entity_id = ? AND event_type = ?',
        whereArgs: [note.id, TimelineEventType.noteAdded.name],
      );
    });
  }

  @override
  Future<void> deleteNote(String noteId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('contact_notes', where: 'id = ?', whereArgs: [noteId]);
      await txn.delete(
        'timeline_entries',
        where: 'related_entity_id = ? AND event_type = ?',
        whereArgs: [noteId, TimelineEventType.noteAdded.name],
      );
    });
  }

  Map<String, Object?> _toRow(ContactNote note) => {
        'id': note.id,
        'contact_id': note.contactId,
        'body': note.body,
        'created_at': note.createdAt.toUtc().toIso8601String(),
        'updated_at': note.updatedAt.toUtc().toIso8601String(),
      };

  ContactNote _fromRow(Map<String, Object?> row) => ContactNote(
        id: row['id']! as String,
        contactId: row['contact_id']! as String,
        body: row['body']! as String,
        createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
        updatedAt: DateTime.parse(row['updated_at']! as String).toUtc(),
      );
}
