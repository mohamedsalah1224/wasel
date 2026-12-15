import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_media_repository.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';
import 'package:wasel/features/contacts/domain/entities/contact_media.dart';
import 'package:wasel/features/timeline/data/repositories/sqlite_timeline_repository.dart';
import 'package:wasel/features/timeline/domain/entities/timeline_entry.dart';

void main() {
  late WaselDatabase database;
  late SqliteContactRepository contacts;
  late SqliteContactMediaRepository media;
  late SqliteTimelineRepository timeline;

  setUpAll(sqfliteFfiInit);

  setUp(() {
    database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    contacts = SqliteContactRepository(database);
    media = SqliteContactMediaRepository(database);
    timeline = SqliteTimelineRepository(database);
  });

  tearDown(() => database.close());

  Contact makeContact() {
    final now = DateTime.utc(2026, 1, 1);
    return Contact(
      id: 'person-1',
      displayName: 'Test Person',
      createdAt: now,
      updatedAt: now,
    );
  }

  ContactMedia makeMedia({
    String id = 'media-1',
    ContactMediaType type = ContactMediaType.image,
    String path = '/private/media/image.jpg',
  }) =>
      ContactMedia(
        id: id,
        contactId: 'person-1',
        storagePath: path,
        fileName: path.split('/').last,
        mediaType: type,
        mimeType: type == ContactMediaType.image ? 'image/jpeg' : null,
        sizeBytes: 1024,
        note: 'Captured together',
        latitude: 30.0444,
        longitude: 31.2357,
        capturedAt: DateTime.utc(2025, 12, 31),
        createdAt: DateTime.utc(2026, 1, 1),
      );

  test('persists media metadata and optional capture location', () async {
    await contacts.createContact(contact: makeContact());
    await media.addMedia(makeMedia());

    final stored = await media.getMediaById('media-1');
    expect(stored?.fileName, 'image.jpg');
    expect(stored?.hasLocation, isTrue);
    expect(stored?.sizeBytes, 1024);
    expect(stored?.capturedAt, DateTime.utc(2025, 12, 31));
  });

  test('filters attachments by type and updates notes', () async {
    await contacts.createContact(contact: makeContact());
    await media.addMedia(makeMedia());
    await media.addMedia(makeMedia(
      id: 'media-2',
      type: ContactMediaType.document,
      path: '/private/media/report.pdf',
    ));

    expect(await media.getMediaForContact('person-1'), hasLength(2));
    expect(
      await media.getMediaForContact(
        'person-1',
        mediaType: ContactMediaType.document,
      ),
      hasLength(1),
    );

    await media.updateMediaNote('media-1', 'Family event');
    expect((await media.getMediaById('media-1'))?.note, 'Family event');
    final events = await timeline.getEntriesForContact('person-1');
    final mediaEvent = events.singleWhere(
      (entry) => entry.relatedEntityId == 'media-1',
    );
    expect(mediaEvent.type, TimelineEventType.mediaAdded);
    expect(mediaEvent.description, 'Family event');
  });

  test('deleting media queues its file before removing metadata', () async {
    await contacts.createContact(contact: makeContact());
    await media.addMedia(makeMedia());

    await media.deleteMediaAndQueue('media-1');

    expect(await media.getMediaById('media-1'), isNull);
    final pending = await media.getPendingDeletions();
    expect(pending, hasLength(1));
    expect(pending.single['storage_path'], '/private/media/image.jpg');
    await media.completePendingDeletion(pending.single['id']! as String);
    expect(await media.getPendingDeletions(), isEmpty);
  });

  test('deleting contact queues all media before cascade removal', () async {
    await contacts.createContact(contact: makeContact());
    await media.addMedia(makeMedia());
    await media.addMedia(makeMedia(id: 'media-2', path: '/private/media/second.jpg'));

    await media.deleteContactAndQueue('person-1');

    expect(await contacts.getContactById('person-1'), isNull);
    expect(await media.getMediaForContact('person-1'), isEmpty);
    expect(await media.getPendingDeletions(), hasLength(2));
  });

  test('deleting contact cascades media metadata', () async {
    await contacts.createContact(contact: makeContact());
    await media.addMedia(makeMedia());

    await contacts.permanentlyDeleteContact('person-1');
    expect(await media.getMediaForContact('person-1'), isEmpty);
  });
}
