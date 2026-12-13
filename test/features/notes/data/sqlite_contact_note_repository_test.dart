import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';
import 'package:wasel/features/notes/data/repositories/sqlite_contact_note_repository.dart';
import 'package:wasel/features/notes/domain/entities/contact_note.dart';

void main() {
  late WaselDatabase database;
  late SqliteContactRepository contacts;
  late SqliteContactNoteRepository notes;

  setUpAll(sqfliteFfiInit);

  setUp(() {
    database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    contacts = SqliteContactRepository(database);
    notes = SqliteContactNoteRepository(database);
  });

  tearDown(() => database.close());

  Future<void> createContact(String id) async {
    final now = DateTime.utc(2026, 1, 1);
    await contacts.createContact(
      contact: Contact(
        id: id,
        displayName: id,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  ContactNote makeNote(String id, String contactId, String body, int day) {
    final at = DateTime.utc(2026, 1, day);
    return ContactNote(
      id: id,
      contactId: contactId,
      body: body,
      createdAt: at,
      updatedAt: at,
    );
  }

  test('persists notes and returns most recently updated first', () async {
    await createContact('person-1');
    await notes.addNote(makeNote('older', 'person-1', 'First note', 2));
    await notes.addNote(makeNote('newer', 'person-1', 'Second note', 3));

    final result = await notes.getNotesForContact('person-1');
    expect(result.map((note) => note.id), ['newer', 'older']);
    expect((await notes.getNoteById('older'))?.body, 'First note');
  });

  test('searches notes within one contact and paginates', () async {
    await createContact('person-1');
    await createContact('person-2');
    await notes.addNote(makeNote('one', 'person-1', 'Call about project', 1));
    await notes.addNote(makeNote('two', 'person-1', 'Project follow-up', 2));
    await notes.addNote(makeNote('three', 'person-2', 'Project private note', 3));

    final matches = await notes.getNotesForContact(
      'person-1',
      searchQuery: 'project',
    );
    expect(matches.map((note) => note.id), ['two', 'one']);

    final page = await notes.getNotesForContact(
      'person-1',
      limit: 1,
      offset: 1,
    );
    expect(page.single.id, 'one');
  });

  test('updates and deletes a note', () async {
    await createContact('person-1');
    final note = makeNote('note-1', 'person-1', 'Old text', 1);
    await notes.addNote(note);

    final edited = note.copyWith(
      body: 'New text',
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    await notes.updateNote(edited);
    expect((await notes.getNoteById('note-1'))?.body, 'New text');

    await notes.deleteNote('note-1');
    expect(await notes.getNoteById('note-1'), isNull);
  });

  test('deleting a contact cascades its notes', () async {
    await createContact('person-1');
    await notes.addNote(makeNote('note-1', 'person-1', 'Private details', 1));

    await contacts.permanentlyDeleteContact('person-1');

    expect(await notes.getNotesForContact('person-1'), isEmpty);
  });

  test('rejects invalid pagination and updates of missing notes', () async {
    await createContact('person-1');
    expect(
      () => notes.getNotesForContact('person-1', limit: 0),
      throwsArgumentError,
    );
    expect(
      () => notes.getNotesForContact('person-1', offset: -1),
      throwsArgumentError,
    );
    expect(
      () => notes.updateNote(makeNote('missing', 'person-1', 'x', 1)),
      throwsStateError,
    );
  });
  test('keeps note lifecycle synchronized with the contact timeline', () async {
    await createContact('person-1');
    final note = makeNote('timeline-note', 'person-1', 'Initial note', 1);
    await notes.addNote(note);

    var db = await database.database;
    var events = await db.query(
      'timeline_entries',
      where: 'related_entity_id = ?',
      whereArgs: [note.id],
    );
    expect(events, hasLength(1));
    expect(events.single['event_type'], 'noteAdded');

    await notes.updateNote(note.copyWith(
      body: 'Edited note',
      updatedAt: DateTime.utc(2026, 1, 2),
    ));
    events = await db.query(
      'timeline_entries',
      where: 'related_entity_id = ?',
      whereArgs: [note.id],
    );
    expect(events.single['description'], 'Edited note');

    await notes.deleteNote(note.id);
    events = await db.query(
      'timeline_entries',
      where: 'related_entity_id = ?',
      whereArgs: [note.id],
    );
    expect(events, isEmpty);
  });

}
