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

    await SqliteContactRepository(target).createContact(
      contact: contact('old-person', 'Old data'),
    );
    await DatabaseBackupService(target).restoreBackup(backup);

    final restored = await SqliteContactRepository(target).getContacts();
    expect(restored.map((item) => item.id), ['person-1']);
    expect(restored.single.displayName, 'Hamada');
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
