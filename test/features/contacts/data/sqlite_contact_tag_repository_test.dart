import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_tag_repository.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';
import 'package:wasel/features/contacts/domain/entities/contact_tag.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';

void main() {
  late WaselDatabase database;
  late SqliteContactTagRepository tags;
  late SqliteContactRepository contacts;

  setUpAll(sqfliteFfiInit);

  setUp(() {
    database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    tags = SqliteContactTagRepository(database);
    contacts = SqliteContactRepository(database);
  });

  tearDown(() => database.close());

  Contact makeContact(String id) {
    final now = DateTime.utc(2026, 1, 1);
    return Contact(id: id, displayName: id, createdAt: now, updatedAt: now);
  }

  ContactTag makeTag(String id, String name) => ContactTag(
        id: id,
        name: name,
        colorValue: 0xFF008577,
        createdAt: DateTime.utc(2026, 1, 1),
      );

  test('creates, searches, renames and preserves tag identity', () async {
    await tags.createTag(makeTag('family', 'Family'));
    expect((await tags.getTags(searchQuery: 'fam')).single.id, 'family');

    await tags.updateTag(makeTag('family', 'Close Family'));
    final updated = await tags.getTagById('family');
    expect(updated?.name, 'Close Family');
    expect(updated?.id, 'family');
  });

  test('assigns tags to contacts and removes assignments', () async {
    await contacts.createContact(contact: makeContact('person-1'));
    await contacts.createContact(contact: makeContact('person-2'));
    await tags.createTag(makeTag('work', 'Work'));

    await tags.assignTag(contactId: 'person-1', tagId: 'work');
    await tags.assignTag(contactId: 'person-1', tagId: 'work');
    await tags.assignTag(contactId: 'person-2', tagId: 'work');

    expect(await tags.getContactIdsForTag('work'), hasLength(2));
    expect((await tags.getTagsForContact('person-1')).single.name, 'Work');

    await tags.removeTag(contactId: 'person-1', tagId: 'work');
    expect(await tags.getContactIdsForTag('work'), ['person-2']);
  });

  test('deleting a contact or tag cascades to assignments', () async {
    await contacts.createContact(contact: makeContact('person-1'));
    await tags.createTag(makeTag('family', 'Family'));
    await tags.assignTag(contactId: 'person-1', tagId: 'family');

    await contacts.permanentlyDeleteContact('person-1');
    expect(await tags.getContactIdsForTag('family'), isEmpty);

    await contacts.createContact(contact: makeContact('person-2'));
    await tags.assignTag(contactId: 'person-2', tagId: 'family');
    await tags.deleteTag('family');
    expect(await tags.getTagsForContact('person-2'), isEmpty);
  });
}
