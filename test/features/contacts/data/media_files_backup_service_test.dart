import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wasel/features/contacts/data/storage/media_files_backup_service.dart';
import 'package:wasel/features/contacts/domain/entities/contact_media.dart';

void main() {
  late Directory temporaryDirectory;
  late Directory managedDirectory;
  late Directory backupDirectory;
  late MediaFilesBackupService service;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp('wasel_media_backup_');
    managedDirectory = Directory('${temporaryDirectory.path}/managed');
    backupDirectory = Directory('${temporaryDirectory.path}/backup');
    service = MediaFilesBackupService(managedMediaDirectory: managedDirectory);
    await managedDirectory.create();
  });

  tearDown(() async {
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  ContactMedia media(String id, String path) => ContactMedia(
        id: id,
        contactId: 'contact-1',
        storagePath: path,
        fileName: 'photo.jpg',
        mediaType: ContactMediaType.image,
        createdAt: DateTime.utc(2026, 1, 1),
      );

  test('backs up and restores media bytes with new managed paths', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');

    await service.createBackup(
      backupDirectory: backupDirectory,
      media: [media('media-1', original.path)],
    );
    final restored = await service.restoreBackup(
      backupDirectory: backupDirectory,
    );

    expect(restored.keys, contains('media-1'));
    final restoredFile = File(restored['media-1']!);
    expect(await restoredFile.readAsString(), 'image-payload');
    expect(restoredFile.parent.path, managedDirectory.path);
    expect(restoredFile.path, isNot(original.path));
  });

  test('refuses media paths outside the managed directory', () async {
    final outside = File('${temporaryDirectory.path}/outside.jpg');
    await outside.writeAsString('do-not-copy');

    await expectLater(
      service.createBackup(
        backupDirectory: backupDirectory,
        media: [media('media-1', outside.path)],
      ),
      throwsArgumentError,
    );
  });

  test('rejects path traversal entries before restoring any files', () async {
    await Directory('${backupDirectory.path}/media').create(recursive: true);
    await File('${backupDirectory.path}/wasel_media_manifest.json').writeAsString(
      jsonEncode({
        'formatVersion': 1,
        'files': [
          {'mediaId': 'media-1', 'backupFile': '../outside.jpg'},
        ],
      }),
    );

    await expectLater(
      service.restoreBackup(backupDirectory: backupDirectory),
      throwsA(isA<FormatException>()),
    );
    expect(managedDirectory.listSync(), isEmpty);
  });

  test('rejects duplicate media IDs before copying any file', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');
    await expectLater(
      service.createBackup(
        backupDirectory: backupDirectory,
        media: [
          media('duplicate-id', original.path),
          media('duplicate-id', original.path),
        ],
      ),
      throwsArgumentError,
    );
    expect(Directory('${backupDirectory.path}/media').listSync(), isEmpty);
  });


  test('rejects a symlinked managed root before creating a backup', () async {
    final realDirectory = Directory('${temporaryDirectory.path}/real-managed');
    await managedDirectory.rename(realDirectory.path);
    final outside = Directory('${temporaryDirectory.path}/outside-managed');
    await outside.create();
    await Link(managedDirectory.path).create(outside.path);

    await expectLater(
      service.createBackup(
        backupDirectory: backupDirectory,
        media: const [],
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(outside.listSync(), isEmpty);
  });

  test('rejects a symlinked managed root before restoring files', () async {
    await Directory('${backupDirectory.path}/media').create(recursive: true);
    await File('${backupDirectory.path}/wasel_media_manifest.json').writeAsString(
      jsonEncode({'formatVersion': 1, 'files': []}),
    );
    final realDirectory = Directory('${temporaryDirectory.path}/real-managed');
    await managedDirectory.rename(realDirectory.path);
    final outside = Directory('${temporaryDirectory.path}/outside-managed');
    await outside.create();
    await Link(managedDirectory.path).create(outside.path);

    await expectLater(
      service.restoreBackup(backupDirectory: backupDirectory),
      throwsA(isA<FileSystemException>()),
    );
    expect(outside.listSync(), isEmpty);
  });

  test('does not overwrite files in an existing media backup folder', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');
    final filesDirectory = Directory('${backupDirectory.path}/media');
    await filesDirectory.create(recursive: true);
    final sentinel = File('${filesDirectory.path}/keep.txt');
    await sentinel.writeAsString('keep');
    await expectLater(
      service.createBackup(
        backupDirectory: backupDirectory,
        media: [media('media-1', original.path)],
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await sentinel.readAsString(), 'keep');
  });

}

