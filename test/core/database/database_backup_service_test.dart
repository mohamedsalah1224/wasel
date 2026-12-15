import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/database_backup_service.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/domain/entities/contact.dart';

void main() {
  late WaselDatabase source;
  late WaselDatabase target;

  setUpAll(() => sqfliteFfiInit());

  setUp(() {
    source = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    target = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await source.close();
    await target.close();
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

  test('exports and restores database rows across database instances', () async {
    await SqliteContactRepository(source).createContact(
      contact: contact('person-1', 'Hamada'),
    );
    final backup = await DatabaseBackupService(source).createBackup();
    final decoded = jsonDecode(backup) as Map<String, dynamic>;
    final exportedTables = decoded['tables'] as Map<String, dynamic>;
    // The deletion queue is device-local and contains absolute file paths.
    // It must not travel to another device as part of a portable backup.
    expect(exportedTables, isNot(contains('pending_media_deletions')));
    await SqliteContactRepository(target).createContact(
      contact: contact('old-person', 'Old data'),
    );
    await target.database.then((db) => db.insert('pending_media_deletions', {
      'id': 'target-pending',
      'storage_path': '/target/device/orphan.jpg',
      'created_at': '2026-01-02T00:00:00.000Z',
    }));
    await DatabaseBackupService(target).restoreBackup(backup);

    final pending = await (await target.database).query('pending_media_deletions');
    expect(pending.map((row) => row['id']), ['target-pending']);
    final restored = await SqliteContactRepository(target).getContacts();
    expect(restored.map((item) => item.id), ['person-1']);
    expect(restored.single.displayName, 'Hamada');
  });

  test('clears restore cleanup intents atomically with a successful restore', () async {
    final service = DatabaseBackupService(target);
    final backup = await service.createBackup();
    const restoredPath = '/managed/restore-pending.jpg';
    await service.queuePendingMediaDeletions([restoredPath]);

    await service.restoreBackup(
      backup,
      completePendingMediaDeletions: [restoredPath],
    );

    final pending = await (await target.database).query(
      'pending_media_deletions',
      where: 'storage_path = ?',
      whereArgs: [restoredPath],
    );
    expect(pending, isEmpty);
  });

  test('keeps restore cleanup intents when database restore rolls back', () async {
    final service = DatabaseBackupService(target);
    final backup = jsonDecode(await service.createBackup())
        as Map<String, dynamic>;
    final tables = backup['tables'] as Map<String, dynamic>;
    tables['contacts'] = [];
    tables['contact_phone_numbers'] = [
      {
        'id': 'orphan-phone',
        'contact_id': 'missing-contact',
        'value': '+10000000000',
        'normalized_value': '+10000000000',
        'label': 'mobile',
        'is_primary': 0,
      },
    ];
    const restoredPath = '/managed/failed-restore.jpg';
    await service.queuePendingMediaDeletions([restoredPath]);

    await expectLater(
      service.restoreBackup(
        jsonEncode(backup),
        completePendingMediaDeletions: [restoredPath],
      ),
      throwsA(isA<Exception>()),
    );

    final pending = await (await target.database).query(
      'pending_media_deletions',
      where: 'storage_path = ?',
      whereArgs: [restoredPath],
    );
    expect(pending, hasLength(1));
  });

  test('rejects unsupported versions without changing existing data', () async {
    await SqliteContactRepository(target).createContact(
      contact: contact('keep-me', 'Keep me'),
    );
    final invalid = jsonEncode({
      'formatVersion': 99,
      'databaseVersion': 6,
      'tables': <String, Object?>{},
    });

    await expectLater(
      DatabaseBackupService(target).restoreBackup(invalid),
      throwsA(isA<FormatException>()),
    );
    final remaining = await SqliteContactRepository(target).getContacts();
    expect(remaining.map((item) => item.id), ['keep-me']);
  });

  test('rejects malformed rows before clearing the current database', () async {
    await SqliteContactRepository(target).createContact(
      contact: contact('keep-me', 'Keep me'),
    );
    final valid = jsonDecode(await DatabaseBackupService(source).createBackup())
        as Map<String, dynamic>;
    final tables = valid['tables'] as Map<String, dynamic>;
    tables['contacts'] = ['not-a-row'];

    await expectLater(
      DatabaseBackupService(target).restoreBackup(jsonEncode(valid)),
      throwsA(isA<FormatException>()),
    );
    final remaining = await SqliteContactRepository(target).getContacts();
    expect(remaining.map((item) => item.id), ['keep-me']);
  });
}
