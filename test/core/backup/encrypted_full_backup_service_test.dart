import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/backup/backup_encryption_service.dart';
import 'package:wasel/core/backup/encrypted_full_backup_service.dart';
import 'package:wasel/core/backup/full_backup_service.dart';
import 'package:wasel/core/database/database_backup_service.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_media_repository.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/data/storage/media_files_backup_service.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';
import 'package:wasel/features/contacts/domain/entities/contact_media.dart';

void main() {
  late Directory temporaryDirectory;
  late Directory sourceMediaDirectory;
  late Directory targetMediaDirectory;
  late Directory encryptedDirectory;
  late WaselDatabase sourceDatabase;
  late WaselDatabase targetDatabase;

  setUpAll(() => sqfliteFfiInit());

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp('wasel_encrypted_full_');
    sourceMediaDirectory = Directory('${temporaryDirectory.path}/source_media');
    targetMediaDirectory = Directory('${temporaryDirectory.path}/target_media');
    encryptedDirectory = Directory('${temporaryDirectory.path}/encrypted_backup');
    await sourceMediaDirectory.create();
    await targetMediaDirectory.create();
    sourceDatabase = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: '${temporaryDirectory.path}/source.db',
    );
    targetDatabase = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: '${temporaryDirectory.path}/target.db',
    );
  });

  tearDown(() async {
    await sourceDatabase.close();
    await targetDatabase.close();
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  Contact contact(String id, String name) {
    final now = DateTime.utc(2026, 1, 1);
    return Contact(id: id, displayName: name, createdAt: now, updatedAt: now);
  }

  EncryptedFullBackupService service(WaselDatabase database, Directory media) {
    return EncryptedFullBackupService(
      fullBackup: FullBackupService(
        databaseBackup: DatabaseBackupService(database),
        mediaBackup: MediaFilesBackupService(managedMediaDirectory: media),
      ),
      encryption: BackupEncryptionService(),
      temporaryRoot: temporaryDirectory,
    );
  }

  test('round-trips complete database and media through encryption', () async {
    const passphrase = 'correct horse battery';
    await SqliteContactRepository(sourceDatabase).createContact(
      contact: contact('person-1', 'Hamada'),
    );
    final original = File('${sourceMediaDirectory.path}/private-photo.jpg');
    await original.writeAsBytes([1, 2, 3, 4, 5, 6]);
    await SqliteContactMediaRepository(sourceDatabase).addMedia(
      ContactMedia(
        id: 'media-1',
        contactId: 'person-1',
        storagePath: original.path,
        fileName: 'private-photo.jpg',
        mediaType: ContactMediaType.image,
        createdAt: DateTime.utc(2026, 1, 2),
        sizeBytes: 6,
      ),
    );

    await service(sourceDatabase, sourceMediaDirectory).createBackup(
      destinationDirectory: encryptedDirectory,
      passphrase: passphrase,
    );
    expect(await File('${encryptedDirectory.path}/manifest.enc').exists(), isTrue);
    expect(await File('${encryptedDirectory.path}/wasel_database_backup.json.enc').exists(), isTrue);

    await SqliteContactRepository(targetDatabase).createContact(
      contact: contact('old-person', 'Old record'),
    );
    await service(targetDatabase, targetMediaDirectory).restoreBackup(
      encryptedDirectory: encryptedDirectory,
      passphrase: passphrase,
    );

    final contacts = await SqliteContactRepository(targetDatabase).getContacts();
    expect(contacts.map((item) => item.id), ['person-1']);
    final media = await SqliteContactMediaRepository(targetDatabase)
        .getMediaForContact('person-1');
    expect(media, hasLength(1));
    expect(await File(media.single.storagePath).readAsBytes(), [1, 2, 3, 4, 5, 6]);
  });

  test('does not alter database when encrypted backup password is wrong', () async {
    await SqliteContactRepository(sourceDatabase).createContact(
      contact: contact('person-1', 'Hamada'),
    );
    await service(sourceDatabase, sourceMediaDirectory).createBackup(
      destinationDirectory: encryptedDirectory,
      passphrase: 'correct horse battery',
    );
    await SqliteContactRepository(targetDatabase).createContact(
      contact: contact('keep-me', 'Existing data'),
    );

    await expectLater(
      service(targetDatabase, targetMediaDirectory).restoreBackup(
        encryptedDirectory: encryptedDirectory,
        passphrase: 'incorrect horse battery',
      ),
      throwsA(isA<FormatException>()),
    );
    final contacts = await SqliteContactRepository(targetDatabase).getContacts();
    expect(contacts.map((item) => item.id), ['keep-me']);
  });

  test('keeps existing database unchanged when an encrypted media file is corrupted', () async {
    await SqliteContactRepository(sourceDatabase).createContact(
      contact: contact('person-1', 'Hamada'),
    );
    final original = File('${sourceMediaDirectory.path}/private-photo.jpg');
    await original.writeAsBytes([1, 2, 3, 4, 5, 6]);
    await SqliteContactMediaRepository(sourceDatabase).addMedia(
      ContactMedia(
        id: 'media-1',
        contactId: 'person-1',
        storagePath: original.path,
        fileName: 'private-photo.jpg',
        mediaType: ContactMediaType.image,
        createdAt: DateTime.utc(2026, 1, 2),
        sizeBytes: 6,
      ),
    );
    await service(sourceDatabase, sourceMediaDirectory).createBackup(
      destinationDirectory: encryptedDirectory,
      passphrase: 'correct horse battery',
    );

    final encryptedMediaDirectory = Directory('${encryptedDirectory.path}/media');
    final encryptedMediaFiles = await encryptedMediaDirectory
        .list()
        .where((entity) => entity is File && !entity.path.endsWith('.meta'))
        .cast<File>()
        .toList();
    expect(encryptedMediaFiles, hasLength(1));
    final bytes = await encryptedMediaFiles.single.readAsBytes();
    bytes[bytes.length - 3] ^= 0x40;
    await encryptedMediaFiles.single.writeAsBytes(bytes);

    await SqliteContactRepository(targetDatabase).createContact(
      contact: contact('keep-me', 'Existing data'),
    );
    await expectLater(
      service(targetDatabase, targetMediaDirectory).restoreBackup(
        encryptedDirectory: encryptedDirectory,
        passphrase: 'correct horse battery',
      ),
      throwsA(isA<FormatException>()),
    );
    final contacts = await SqliteContactRepository(targetDatabase).getContacts();
    expect(contacts.map((item) => item.id), ['keep-me']);
    expect(targetMediaDirectory.listSync(), isEmpty);
  });

}

