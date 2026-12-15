import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';

void main() {
  late Directory temporaryDirectory;
  late String databasePath;

  setUpAll(() => sqfliteFfiInit());

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp('wasel_migration_');
    databasePath = '${temporaryDirectory.path}/wasel.db';
  });

  tearDown(() async {
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test('upgrades a version 6 database by adding the media deletion queue', () async {
    final initial = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: databasePath,
    );
    final initialDb = await initial.database;
    await initialDb.insert('contacts', {
      'id': 'v6-contact',
      'display_name': 'Version Six Contact',
      'created_at': '2026-01-01T00:00:00.000Z',
      'updated_at': '2026-01-01T00:00:00.000Z',
    });
    await initialDb.insert('contact_media', {
      'id': 'v6-media',
      'contact_id': 'v6-contact',
      'storage_path': '/managed/v6-photo.jpg',
      'file_name': 'v6-photo.jpg',
      'media_type': 'image',
      'created_at': '2026-01-02T00:00:00.000Z',
    });
    await initial.close();

    final legacy = await databaseFactoryFfi.openDatabase(databasePath);
    await legacy.execute('DROP TABLE pending_media_deletions');
    await legacy.execute('PRAGMA user_version = 6');
    await legacy.close();

    final upgradedDatabase = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: databasePath,
    );
    final upgraded = await upgradedDatabase.database;
    final version = await upgraded.rawQuery('PRAGMA user_version');
    expect(version.single['user_version'], 7);
    expect(
      (await upgraded.query('contacts')).single['id'],
      'v6-contact',
    );
    expect(
      (await upgraded.query('contact_media')).single['id'],
      'v6-media',
    );
    expect(
      await upgraded.query('pending_media_deletions'),
      isEmpty,
    );
    expect(await upgraded.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await upgradedDatabase.close();
  });

  test('upgrades a version 1 database to the current schema without data loss',
      () async {
    final legacy = await databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE contacts (
              id TEXT PRIMARY KEY NOT NULL,
              display_name TEXT NOT NULL,
              notes TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              is_archived INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE contact_phone_numbers (
              id TEXT PRIMARY KEY NOT NULL,
              contact_id TEXT NOT NULL,
              value TEXT NOT NULL,
              normalized_value TEXT NOT NULL,
              label TEXT NOT NULL,
              is_primary INTEGER NOT NULL DEFAULT 0,
              FOREIGN KEY(contact_id) REFERENCES contacts(id) ON DELETE CASCADE
            )
          ''');
          await db.insert('contacts', {
            'id': 'legacy-contact',
            'display_name': 'Legacy Contact',
            'notes': 'Must survive migration',
            'created_at': '2025-01-01T00:00:00.000Z',
            'updated_at': '2025-01-02T00:00:00.000Z',
            'is_archived': 0,
          });
          await db.insert('contact_phone_numbers', {
            'id': 'legacy-phone',
            'contact_id': 'legacy-contact',
            'value': '+201000000000',
            'normalized_value': '+201000000000',
            'label': 'mobile',
            'is_primary': 1,
          });
        },
      ),
    );
    await legacy.close();

    final database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: databasePath,
    );
    final upgraded = await database.database;

    final contacts = await upgraded.query('contacts');
    final phones = await upgraded.query('contact_phone_numbers');
    expect(contacts, hasLength(1));
    expect(contacts.single['id'], 'legacy-contact');
    expect(contacts.single['notes'], 'Must survive migration');
    expect(phones, hasLength(1));
    expect(phones.single['id'], 'legacy-phone');

    final version = await upgraded.rawQuery('PRAGMA user_version');
    expect(version.single['user_version'], 7);

    for (final table in [
      'contact_tags',
      'contact_tag_assignments',
      'contact_media',
      'timeline_entries',
      'contact_notes',
      'call_records',
      'pending_media_deletions',
    ]) {
      final rows = await upgraded.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        [table],
      );
      expect(rows, hasLength(1), reason: 'Missing migrated table: $table');
    }

    expect(await upgraded.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await database.close();
  });
}
