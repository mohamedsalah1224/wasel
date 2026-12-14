import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_media_repository.dart';
import 'package:wasel/features/contacts/data/storage/local_contact_media_storage.dart';
import 'package:wasel/features/contacts/domain/entities/contact_media.dart';
import 'package:wasel/features/contacts/presentation/controllers/contacts_controller.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_tag_repository.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';
import 'package:wasel/features/contacts/domain/entities/contact_phone_number.dart';
import 'package:wasel/features/contacts/domain/entities/contact_tag.dart';

void main() {
  late WaselDatabase database;
  late SqliteContactRepository repository;
  late SqliteContactTagRepository tags;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    repository = SqliteContactRepository(database);
    tags = SqliteContactTagRepository(database);
  });

  tearDown(() => database.close());

  Contact makeContact(String id, String name) {
    final now = DateTime.utc(2026, 1, 1);
    return Contact(
      id: id,
      displayName: name,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('normalizes phone punctuation without guessing a country code', () {
    expect(
      ContactsController.normalizePhoneNumber(' +20 (100) 000-0001 '),
      '+201000000001',
    );
    expect(
      ContactsController.normalizePhoneNumber('0100 000 0002'),
      '01000000002',
    );
  });

  test('rejects malformed phone numbers', () {
    for (final value in ['123', '+20+1000000000', '0100ABC0000', '1234567890123456']) {
      expect(
        () => ContactsController.normalizePhoneNumber(value),
        throwsArgumentError,
      );
    }
  });

  test('rejects duplicate normalized phone numbers before writing', () async {
    final controller = ContactsController(repository);
    await expectLater(
      controller.save(
        name: 'Duplicate',
        notes: '',
        phoneValues: ['+20 100 000 0001', '+201000000001'],
      ),
      throwsArgumentError,
    );
    expect(await repository.getContacts(), isEmpty);
    controller.dispose();
  });

  test('rejects blank contact names before writing', () async {
    final controller = ContactsController(repository);
    await expectLater(
      controller.save(name: '  ', notes: '', phoneValues: []),
      throwsArgumentError,
    );
    expect(await repository.getContacts(), isEmpty);
    controller.dispose();
  });

  test('persists a contact and multiple phone numbers', () async {
    await repository.createContact(
      contact: makeContact('c1', 'Hamada'),
      phoneNumbers: const [
        ContactPhoneNumber(
          id: 'p1',
          contactId: 'c1',
          value: '+20 100 000 0001',
          normalizedValue: '+201000000001',
          isPrimary: true,
        ),
        ContactPhoneNumber(
          id: 'p2',
          contactId: 'c1',
          value: '+20 100 000 0002',
          normalizedValue: '+201000000002',
        ),
      ],
    );

    expect((await repository.getContacts()).single.displayName, 'Hamada');
    final phones = await repository.getPhoneNumbers('c1');
    expect(phones, hasLength(2));
    expect(phones.first.isPrimary, isTrue);
  });

  test('searches by phone number and archives/restores contacts', () async {
    await repository.createContact(
      contact: makeContact('c2', 'Test Person'),
      phoneNumbers: const [
        ContactPhoneNumber(
          id: 'p3',
          contactId: 'c2',
          value: '01000000003',
          normalizedValue: '01000000003',
        ),
      ],
    );

    expect(await repository.getContacts(searchQuery: '00000003'), hasLength(1));
    await repository.archiveContact('c2');
    expect(await repository.getContacts(), isEmpty);
    expect(await repository.getContacts(includeArchived: true), hasLength(1));
    await repository.restoreContact('c2');
    expect(await repository.getContacts(), hasLength(1));
  });

  test('replaces phone numbers while preserving the contact ID', () async {
    await repository.createContact(
      contact: makeContact('c-replace', 'Replace Phones'),
      phoneNumbers: const [
        ContactPhoneNumber(
          id: 'p-old',
          contactId: 'c-replace',
          value: '111',
          normalizedValue: '111',
          isPrimary: true,
        ),
      ],
    );

    await repository.replacePhoneNumbers('c-replace', const [
      ContactPhoneNumber(
        id: 'p-new',
        contactId: 'c-replace',
        value: '222',
        normalizedValue: '222',
        isPrimary: true,
      ),
    ]);

    expect((await repository.getContactById('c-replace'))?.id, 'c-replace');
    final phones = await repository.getPhoneNumbers('c-replace');
    expect(phones, hasLength(1));
    expect(phones.single.value, '222');
  });

  test('rolls back contact changes when replacing phone numbers fails', () async {
    await repository.createContact(
      contact: makeContact('c-atomic', 'Original name'),
      phoneNumbers: const [
        ContactPhoneNumber(
          id: 'p-original',
          contactId: 'c-atomic',
          value: '111',
          normalizedValue: '111',
          isPrimary: true,
        ),
      ],
    );

    await expectLater(
      repository.updateContactWithPhoneNumbers(
        contact: makeContact('c-atomic', 'Changed name'),
        phoneNumbers: const [
          ContactPhoneNumber(
            id: 'p-duplicate',
            contactId: 'c-atomic',
            value: '222',
            normalizedValue: '222',
          ),
          ContactPhoneNumber(
            id: 'p-duplicate',
            contactId: 'c-atomic',
            value: '333',
            normalizedValue: '333',
          ),
        ],
      ),
      throwsA(isA<DatabaseException>()),
    );

    expect((await repository.getContactById('c-atomic'))?.displayName, 'Original name');
    final phones = await repository.getPhoneNumbers('c-atomic');
    expect(phones, hasLength(1));
    expect(phones.single.value, '111');
  });

  test('deleting a contact cascades to its phone numbers', () async {
    await repository.createContact(
      contact: makeContact('c3', 'Delete Me'),
      phoneNumbers: const [
        ContactPhoneNumber(
          id: 'p4',
          contactId: 'c3',
          value: '123',
          normalizedValue: '123',
        ),
      ],
    );

    await repository.permanentlyDeleteContact('c3');
    expect(await repository.getPhoneNumbers('c3'), isEmpty);
  });

  test('permanent contact deletion removes managed attachment files', () async {
    final temp = await Directory.systemTemp.createTemp('wasel-contact-delete-');
    addTearDown(() => temp.delete(recursive: true));
    final mediaFile = File('${temp.path}/attachment.jpg');
    await mediaFile.writeAsBytes([1, 2, 3]);
    final mediaRepository = SqliteContactMediaRepository(database);
    await repository.createContact(contact: makeContact('with-media', 'With media'));
    await mediaRepository.addMedia(ContactMedia(
      id: 'media-to-delete',
      contactId: 'with-media',
      storagePath: mediaFile.path,
      fileName: 'attachment.jpg',
      mediaType: ContactMediaType.image,
      createdAt: DateTime.utc(2026, 1, 1),
    ));

    final controller = ContactsController(
      repository,
      mediaRepository: mediaRepository,
      mediaStorage: LocalContactMediaStorage(rootDirectory: temp),
    );
    await controller.delete('with-media');

    expect(await repository.getContactById('with-media'), isNull);
    expect(await mediaRepository.getMediaForContact('with-media'), isEmpty);
    expect(await mediaFile.exists(), isFalse);
    controller.dispose();
  });

  test('filters contacts by assigned tag while preserving text search', () async {
    await repository.createContact(contact: makeContact('tagged', 'Family member'));
    await repository.createContact(contact: makeContact('untagged', 'Family friend'));
    await repository.createContact(contact: makeContact('work', 'Work colleague'));
    await tags.createTag(ContactTag(
      id: 'family',
      name: 'Family',
      createdAt: DateTime.utc(2026, 1, 1),
    ));
    await tags.assignTag(contactId: 'tagged', tagId: 'family');
    await tags.assignTag(contactId: 'untagged', tagId: 'family');

    final filtered = await repository.getContacts(tagId: 'family');
    expect(filtered.map((contact) => contact.id).toSet(), {'tagged', 'untagged'});

    final searched = await repository.getContacts(
      searchQuery: 'member',
      tagId: 'family',
    );
    expect(searched.map((contact) => contact.id), ['tagged']);
  });

}
