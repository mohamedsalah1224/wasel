import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/call_records/data/repositories/sqlite_call_record_repository.dart';
import 'package:wasel/features/call_records/domain/entities/call_record.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';
import 'package:wasel/features/timeline/data/repositories/sqlite_timeline_repository.dart';
import 'package:wasel/features/timeline/domain/entities/timeline_entry.dart';

void main() {
  late WaselDatabase database;
  late SqliteContactRepository contacts;
  late SqliteCallRecordRepository calls;
  late SqliteTimelineRepository timeline;

  setUpAll(sqfliteFfiInit);

  setUp(() {
    database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    contacts = SqliteContactRepository(database);
    calls = SqliteCallRecordRepository(database);
    timeline = SqliteTimelineRepository(database);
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

  CallRecord record(
    String id, {
    CallDirection direction = CallDirection.incoming,
    int duration = 60,
    int day = 1,
  }) =>
      CallRecord(
        id: id,
        contactId: 'person-1',
        startedAt: DateTime.utc(2026, 2, day, 10),
        direction: direction,
        durationSeconds: duration,
        phoneNumber: '+201000000000',
        note: 'Call note',
      );

  test('persists call and creates a linked timeline event atomically', () async {
    await createContact('person-1');
    await calls.addCallRecord(record('call-1', direction: CallDirection.missed));

    final stored = await calls.getCallRecordById('call-1');
    final events = await timeline.getEntriesForContact('person-1');

    expect(stored?.direction, CallDirection.missed);
    expect(stored?.durationSeconds, 60);
    expect(events, hasLength(1));
    expect(events.single.type, TimelineEventType.call);
    expect(events.single.relatedEntityId, 'call-1');
    expect(events.single.description, 'Call note');
  });

  test('filters call history by direction and date with pagination', () async {
    await createContact('person-1');
    await calls.addCallRecord(record('incoming-old', day: 1));
    await calls.addCallRecord(record(
      'missed-new',
      direction: CallDirection.missed,
      day: 3,
    ));
    await calls.addCallRecord(record(
      'incoming-new',
      direction: CallDirection.incoming,
      day: 2,
    ));

    final result = await calls.getCallRecordsForContact(
      'person-1',
      direction: CallDirection.incoming,
      from: DateTime.utc(2026, 2, 2),
      limit: 1,
    );
    expect(result.single.id, 'incoming-new');

    final page = await calls.getCallRecordsForContact(
      'person-1',
      limit: 1,
      offset: 1,
    );
    expect(page.single.id, 'incoming-new');
  });

  test('updates call note in both record and timeline', () async {
    await createContact('person-1');
    await calls.addCallRecord(record('call-1'));
    await calls.updateCallRecordNote('call-1', 'Updated discussion');

    expect(
      (await calls.getCallRecordById('call-1'))?.note,
      'Updated discussion',
    );
    expect(
      (await timeline.getEntriesForContact('person-1')).single.description,
      'Updated discussion',
    );
  });

  test('deleting a call removes its timeline event', () async {
    await createContact('person-1');
    await calls.addCallRecord(record('call-1'));
    await calls.deleteCallRecord('call-1');

    expect(await calls.getCallRecordById('call-1'), isNull);
    expect(await timeline.getEntriesForContact('person-1'), isEmpty);
  });

  test('deleting a contact cascades its call records and timeline events', () async {
    await createContact('person-1');
    await calls.addCallRecord(record('call-1'));
    await contacts.permanentlyDeleteContact('person-1');

    expect(await calls.getCallRecordsForContact('person-1'), isEmpty);
    expect(await timeline.getEntriesForContact('person-1'), isEmpty);
  });

  test('rejects invalid pagination and reversed date ranges', () async {
    await createContact('person-1');
    expect(
      () => calls.getCallRecordsForContact('person-1', limit: 0),
      throwsArgumentError,
    );
    expect(
      () => calls.getCallRecordsForContact('person-1', offset: -1),
      throwsArgumentError,
    );
    expect(
      () => calls.getCallRecordsForContact(
        'person-1',
        from: DateTime.utc(2026, 2, 3),
        to: DateTime.utc(2026, 2, 1),
      ),
      throwsArgumentError,
    );
  });
}
