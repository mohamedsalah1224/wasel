import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_media_repository.dart';
import 'package:wasel/features/contacts/data/storage/local_contact_media_storage.dart';
import 'package:wasel/features/contacts/data/storage/pending_media_deletion_recovery_service.dart';

void main() {
  late Directory temporaryDirectory;
  late WaselDatabase database;
  late SqliteContactMediaRepository repository;

  setUpAll(() => sqfliteFfiInit());

  setUp(() async {
    temporaryDirectory =
        await Directory.systemTemp.createTemp('wasel_media_recovery_');
    database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    await database.database;
    repository = SqliteContactMediaRepository(database);
  });

  tearDown(() async {
    await database.close();
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  Future<void> queuePath(String id, String path) async {
    await (await database.database).insert('pending_media_deletions', {
      'id': id,
      'storage_path': path,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  test('deletes pending files and completes their queue entries', () async {
    final root = Directory('${temporaryDirectory.path}/managed');
    await root.create();
    final file = File('${root.path}/pending.jpg');
    await file.writeAsString('orphaned');
    await queuePath('pending-1', file.path);

    await PendingMediaDeletionRecoveryService(
      repository: repository,
      storage: LocalContactMediaStorage(rootDirectory: root),
    ).retry();

    expect(await file.exists(), isFalse);
    expect(await repository.getPendingDeletions(), isEmpty);
  });

  test('retains queue entries when a managed root is a symbolic link', () async {
    final realRoot = Directory('${temporaryDirectory.path}/real');
    await realRoot.create();
    final externalFile = File('${realRoot.path}/keep.jpg');
    await externalFile.writeAsString('keep');
    final linkedRoot = Directory('${temporaryDirectory.path}/linked');
    try {
      await Link(linkedRoot.path).create(realRoot.path);
    } on FileSystemException {
      return;
    }
    await queuePath('pending-link', '${linkedRoot.path}/keep.jpg');

    await PendingMediaDeletionRecoveryService(
      repository: repository,
      storage: LocalContactMediaStorage(rootDirectory: linkedRoot),
    ).retry();

    expect(await externalFile.readAsString(), 'keep');
    expect(await repository.getPendingDeletions(), hasLength(1));
  });

  test('completes queue entries for files that are already absent', () async {
    final root = Directory('${temporaryDirectory.path}/managed');
    await root.create();
    await queuePath('already-gone', '${root.path}/missing.jpg');

    await PendingMediaDeletionRecoveryService(
      repository: repository,
      storage: LocalContactMediaStorage(rootDirectory: root),
    ).retry();

    expect(await repository.getPendingDeletions(), isEmpty);
  });
}
