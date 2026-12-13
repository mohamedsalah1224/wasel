import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_media_repository.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_tag_repository.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';
import 'package:wasel/features/contacts/domain/entities/contact_media.dart';
import 'package:wasel/features/contacts/domain/entities/contact_tag.dart';
import 'package:wasel/features/timeline/data/repositories/sqlite_timeline_repository.dart';
import 'package:wasel/features/timeline/domain/entities/timeline_entry.dart';

void main() {
  late WaselDatabase database;
  late SqliteContactRepository contacts;
  late SqliteContactMediaRepository media;
  late SqliteContactTagRepository tags;
  late SqliteTimelineRepository timeline;

  setUpAll(sqfliteFfiInit);

  setUp(() {
    database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    contacts = SqliteContactRepository(database);
    media = SqliteContactMediaRepository(database);
    tags = SqliteContactTagRepository(database);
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

  test('media add, note update, and delete are reflected in timeline', () async {
    await createContact();
    await media.addMedia(ContactMedia(
      id: 'media-1',
      contactId: 'person-1',
      storagePath: '/private/media/photo.jpg',
      fileName: 'photo.jpg',
      mediaType: ContactMediaType.image,
      createdAt: DateTime.utc(2026, 1, 2),
    ));

    var entries = await timeline.getEntriesForContact('person-1');
    expect(entries, hasLength(1));
    expect(entries.single.type, TimelineEventType.mediaAdded);
    expect(entries.single.relatedEntityId, 'media-1');

    await media.updateMediaNote('media-1', 'Family photo');
    entries = await timeline.getEntriesForContact('person-1');
    expect(entries.single.description, 'Family photo');

    await media.deleteMedia('media-1');
    expect(await timeline.getEntriesForContact('person-1'), isEmpty);
  });

  test('tag assignment creates one event and removal deletes it', () async {
    await createContact();
    await tags.createTag(ContactTag(
      id: 'family',
      name: 'Family',
      createdAt: DateTime.utc(2026, 1, 1),
    ));

    await tags.assignTag(contactId: 'person-1', tagId: 'family');
    await tags.assignTag(contactId: 'person-1', tagId: 'family');

    var entries = await timeline.getEntriesForContact('person-1');
    expect(entries, hasLength(1));
    expect(entries.single.type, TimelineEventType.tagAssigned);
    expect(entries.single.description, 'Family');

    await tags.removeTag(contactId: 'person-1', tagId: 'family');
    expect(await timeline.getEntriesForContact('person-1'), isEmpty);
  });

  test('deleting a tag removes its assignment timeline events', () async {
    await createContact();
    await tags.createTag(ContactTag(
      id: 'work',
      name: 'Work',
      createdAt: DateTime.utc(2026, 1, 1),
    ));
    await tags.assignTag(contactId: 'person-1', tagId: 'work');
    await tags.deleteTag('work');

    expect(await timeline.getEntriesForContact('person-1'), isEmpty);
  });
}
