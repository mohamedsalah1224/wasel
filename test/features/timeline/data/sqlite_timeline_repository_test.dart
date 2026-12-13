import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';
import 'package:wasel/features/timeline/data/repositories/sqlite_timeline_repository.dart';
import 'package:wasel/features/timeline/domain/entities/timeline_entry.dart';

void main() {
  late WaselDatabase database;
  late SqliteContactRepository contacts;
  late SqliteTimelineRepository timeline;
  setUpAll(sqfliteFfiInit);
  setUp(() {
    database = WaselDatabase(factory: databaseFactoryFfi, databasePath: inMemoryDatabasePath);
    contacts = SqliteContactRepository(database);
    timeline = SqliteTimelineRepository(database);
  });
  tearDown(() => database.close());

  Future<void> createContact() async {
    final now = DateTime.utc(2026, 1, 1);
    await contacts.createContact(contact: Contact(
      id: 'person-1',
      displayName: 'Test Person',
      createdAt: now,
      updatedAt: now,
    ));
  }

  TimelineEntry entry(String id, TimelineEventType type, DateTime at) => TimelineEntry(
    id: id,
    contactId: 'person-1',
    type: type,
    title: id,
    occurredAt: at,
    metadataJson: '{"source":"test"}',
  );

  test('persists events and returns newest first', () async {
    await createContact();
    await timeline.addEntry(entry('created', TimelineEventType.contactCreated, DateTime.utc(2026, 1, 1)));
    await timeline.addEntry(entry('call', TimelineEventType.call, DateTime.utc(2026, 1, 3)));
    final rows = await timeline.getEntriesForContact('person-1');
    expect(rows.map((e) => e.id), ['call', 'created']);
    expect(rows.first.metadataJson, '{"source":"test"}');
  });

  test('filters by type and date and supports pagination', () async {
    await createContact();
    await timeline.addEntry(entry('c1', TimelineEventType.call, DateTime.utc(2026, 1, 1)));
    await timeline.addEntry(entry('c2', TimelineEventType.call, DateTime.utc(2026, 1, 2)));
    await timeline.addEntry(entry('note', TimelineEventType.noteAdded, DateTime.utc(2026, 1, 3)));
    final calls = await timeline.getEntriesForContact(
      'person-1',
      type: TimelineEventType.call,
      from: DateTime.utc(2026, 1, 2),
      limit: 1,
    );
    expect(calls.map((e) => e.id), ['c2']);
    final page = await timeline.getEntriesForContact('person-1', limit: 1, offset: 1);
    expect(page.single.id, 'c2');
  });

  test('deleting a contact cascades timeline entries', () async {
    await createContact();
    await timeline.addEntry(entry('created', TimelineEventType.contactCreated, DateTime.utc(2026, 1, 1)));
    await contacts.permanentlyDeleteContact('person-1');
    expect(await timeline.getEntriesForContact('person-1'), isEmpty);
  });
}
