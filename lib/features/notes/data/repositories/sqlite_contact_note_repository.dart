import '../../../../core/database/wasel_database.dart';
import '../../domain/entities/contact_note.dart';
import '../../domain/repositories/contact_note_repository.dart';

/// SQLite implementation of notes associated with contact profiles.
class SqliteContactNoteRepository implements ContactNoteRepository {
  SqliteContactNoteRepository(this._database);

  final WaselDatabase _database;

  @override
  Future<void> addNote(ContactNote note) async {
    final db = await _database.database;
    await db.insert('contact_notes', _toRow(note));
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
          : [contactId, '%$query%'],
      orderBy: 'updated_at DESC, created_at DESC, rowid DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> updateNote(ContactNote note) async {
    final db = await _database.database;
    final changed = await db.update(
      'contact_notes',
      _toRow(note)..remove('id'),
      where: 'id = ?',
      whereArgs: [note.id],
    );
    if (changed == 0) {
      throw StateError('Note ${note.id} does not exist.');
    }
  }

  @override
  Future<void> deleteNote(String noteId) async {
    final db = await _database.database;
    await db.delete('contact_notes', where: 'id = ?', whereArgs: [noteId]);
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
