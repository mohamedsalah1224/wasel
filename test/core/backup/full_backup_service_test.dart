import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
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
  late Directory backupDirectory;
  late WaselDatabase sourceDatabase;
  late WaselDatabase targetDatabase;
  late FullBackupService backupService;

  setUpAll(() => sqfliteFfiInit());

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp('wasel_full_backup_');
    sourceMediaDirectory = Directory('${temporaryDirectory.path}/source_media');
    targetMediaDirectory = Directory('${temporaryDirectory.path}/target_media');
    backupDirectory = Directory('${temporaryDirectory.path}/backup');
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
    backupService = FullBackupService(
      databaseBackup: DatabaseBackupService(sourceDatabase),
      mediaBackup: MediaFilesBackupService(
        managedMediaDirectory: sourceMediaDirectory,
      ),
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
    return Contact(
      id: id,
      displayName: name,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('refuses a symlinked database backup destination without touching target', () async {
    final outside = File('${temporaryDirectory.path}/outside-backup.json');
    await outside.writeAsString('preserve-this');
    await backupDirectory.create();
    try {
      await Link(
        '${backupDirectory.path}/${FullBackupService.databaseBackupFileName}',
      ).create(outside.path);
    } on FileSystemException {
      return;
    }

    await expectLater(
      backupService.createBackup(backupDirectory: backupDirectory),
      throwsA(isA<FileSystemException>()),
    );
    expect(await outside.readAsString(), 'preserve-this');
  });

  test('refuses a symlinked database backup source before restoring', () async {
    final outside = File('${temporaryDirectory.path}/outside-backup.json');
    await outside.writeAsString('{}');
    await backupDirectory.create();
    try {
      await Link(
        '${backupDirectory.path}/${FullBackupService.databaseBackupFileName}',
      ).create(outside.path);
    } on FileSystemException {
      return;
    }

    await SqliteContactRepository(targetDatabase).createContact(
      contact: contact('keep-me', 'Keep this record'),
    );
    final targetService = FullBackupService(
      databaseBackup: DatabaseBackupService(targetDatabase),
      mediaBackup: MediaFilesBackupService(
        managedMediaDirectory: targetMediaDirectory,
      ),
    );
    await expectLater(
      targetService.restoreBackup(backupDirectory: backupDirectory),
      throwsA(isA<FileSystemException>()),
    );
    final contacts = await SqliteContactRepository(targetDatabase).getContacts();
    expect(contacts.map((item) => item.id), ['keep-me']);
    expect(await outside.readAsString(), '{}');
  });

  test('round-trips database metadata and media bytes together', () async {
    await SqliteContactRepository(sourceDatabase).createContact(
      contact: contact('person-1', 'Hamada'),
    );
    final originalFile = File('${sourceMediaDirectory.path}/photo.jpg');
    await originalFile.writeAsString('actual-image-bytes');
    await SqliteContactMediaRepository(sourceDatabase).addMedia(
      ContactMedia(
        id: 'media-1',
        contactId: 'person-1',
        storagePath: originalFile.path,
        fileName: 'photo.jpg',
        mediaType: ContactMediaType.image,
        createdAt: DateTime.utc(2026, 1, 2),
        sizeBytes: 18,
      ),
    );

    await backupService.createBackup(backupDirectory: backupDirectory);

    await SqliteContactRepository(targetDatabase).createContact(
      contact: contact('old-person', 'Old record'),
    );
    final targetService = FullBackupService(
      databaseBackup: DatabaseBackupService(targetDatabase),
      mediaBackup: MediaFilesBackupService(
        managedMediaDirectory: targetMediaDirectory,
      ),
    );
    await targetService.restoreBackup(backupDirectory: backupDirectory);

    final contacts = await SqliteContactRepository(targetDatabase).getContacts();
    expect(contacts.map((item) => item.id), ['person-1']);
    final media = await SqliteContactMediaRepository(targetDatabase)
        .getMediaForContact('person-1');
    expect(media, hasLength(1));
    expect(media.single.id, 'media-1');
    expect(media.single.storagePath, startsWith(targetMediaDirectory.path));
    expect(await File(media.single.storagePath).readAsString(), 'actual-image-bytes');
    expect(
      await (await targetDatabase.database).query('pending_media_deletions'),
      isEmpty,
    );
  });
  test('failed database restore preserves existing rows and removes restored media', () async {
    await SqliteContactRepository(sourceDatabase).createContact(
      contact: contact('source-person', 'Source record'),
    );
    final originalFile = File('${sourceMediaDirectory.path}/photo.jpg');
    await originalFile.writeAsString('actual-image-bytes');
    await SqliteContactMediaRepository(sourceDatabase).addMedia(
      ContactMedia(
        id: 'media-1',
        contactId: 'source-person',
        storagePath: originalFile.path,
        fileName: 'photo.jpg',
        mediaType: ContactMediaType.image,
        createdAt: DateTime.utc(2026, 1, 2),
        sizeBytes: 18,
      ),
    );

    await backupService.createBackup(backupDirectory: backupDirectory);
    final databaseFile = File(
      '${backupDirectory.path}/${FullBackupService.databaseBackupFileName}',
    );
    final payload = jsonDecode(await databaseFile.readAsString())
        as Map<String, dynamic>;
    final tables = payload['tables'] as Map<String, dynamic>;
    (tables['contacts'] as List).first['unexpected_column'] = 'invalid';
    await databaseFile.writeAsString(jsonEncode(payload), flush: true);

    await SqliteContactRepository(targetDatabase).createContact(
      contact: contact('existing-person', 'Keep this record'),
    );
    final targetService = FullBackupService(
      databaseBackup: DatabaseBackupService(targetDatabase),
      mediaBackup: MediaFilesBackupService(
        managedMediaDirectory: targetMediaDirectory,
      ),
    );

    await expectLater(
      targetService.restoreBackup(backupDirectory: backupDirectory),
      throwsFormatException,
    );

    final contacts = await SqliteContactRepository(targetDatabase).getContacts();
    expect(contacts.map((item) => item.id), ['existing-person']);
    expect(await targetMediaDirectory.list(followLinks: false).toList(), isEmpty);
    final pending = await (await targetDatabase.database).query(
      'pending_media_deletions',
    );
    expect(pending, hasLength(1));
    expect(
      (pending.single['storage_path']! as String)
          .startsWith(targetMediaDirectory.path),
      isTrue,
    );
  });

}
