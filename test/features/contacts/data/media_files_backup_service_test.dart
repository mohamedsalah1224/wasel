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
    final restored = await service.restoreBackup(backupDirectory: backupDirectory);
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
      service.createBackup(backupDirectory: backupDirectory, media: [media('media-1', outside.path)]),
      throwsArgumentError,
    );
  });

  test('registers restore cleanup paths before copying any media bytes', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');
    await service.createBackup(
      backupDirectory: backupDirectory,
      media: [media('media-1', original.path)],
    );
    var callbackCalled = false;

    final restored = await service.restoreBackup(
      backupDirectory: backupDirectory,
      onBeforeCopy: (paths) async {
        callbackCalled = true;
        expect(paths, hasLength(1));
        expect(managedDirectory.listSync(), hasLength(1));
        expect(await original.readAsString(), 'image-payload');
      },
    );

    expect(callbackCalled, isTrue);
    expect(await File(restored['media-1']!).readAsString(), 'image-payload');
  });

  test('rejects manifest IDs that do not match database metadata before copying', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');
    await service.createBackup(
      backupDirectory: backupDirectory,
      media: [media('manifest-id', original.path)],
    );

    await expectLater(
      service.restoreBackup(
        backupDirectory: backupDirectory,
        expectedMediaIds: {'database-id'},
      ),
      throwsA(isA<FormatException>()),
    );
    expect(managedDirectory.listSync(), hasLength(1));
    expect(await original.readAsString(), 'image-payload');
  });

  test('rejects path traversal entries before restoring any files', () async {
    await Directory('${backupDirectory.path}/media').create(recursive: true);
    await File('${backupDirectory.path}/wasel_media_manifest.json').writeAsString(
      jsonEncode({'formatVersion': 1, 'files': [{'mediaId': 'media-1', 'backupFile': '../outside.jpg'}]}),
    );
    await expectLater(service.restoreBackup(backupDirectory: backupDirectory), throwsA(isA<FormatException>()));
    expect(managedDirectory.listSync(), isEmpty);
  });

  test('rejects duplicate media IDs before copying any file', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');
    await expectLater(
      service.createBackup(backupDirectory: backupDirectory, media: [media('duplicate-id', original.path), media('duplicate-id', original.path)]),
      throwsArgumentError,
    );
    expect(Directory('${backupDirectory.path}/media').listSync(), isEmpty);
  });

  test('rejects a symlinked ancestor of the managed root', () async {
    final realParent = Directory('${temporaryDirectory.path}/real-parent');
    await realParent.create();
    final linkedParent = Directory('${temporaryDirectory.path}/linked-parent');
    try {
      await Link(linkedParent.path).create(realParent.path);
    } on FileSystemException {
      return;
    }
    final nestedService = MediaFilesBackupService(
      managedMediaDirectory: Directory('${linkedParent.path}/managed'),
    );
    await Directory('${backupDirectory.path}/media').create(recursive: true);
    await File('${backupDirectory.path}/wasel_media_manifest.json').writeAsString(
      jsonEncode({'formatVersion': 1, 'files': []}),
    );
    await expectLater(
      nestedService.restoreBackup(backupDirectory: backupDirectory),
      throwsA(isA<FileSystemException>()),
    );
    expect(await realParent.list(followLinks: false).toList(), isEmpty);
  });

  test('rejects a symlinked managed root before creating a backup', () async {
    final realDirectory = Directory('${temporaryDirectory.path}/real-managed');
    await managedDirectory.rename(realDirectory.path);
    final outside = Directory('${temporaryDirectory.path}/outside-managed');
    await outside.create();
    await Link(managedDirectory.path).create(outside.path);
    await expectLater(service.createBackup(backupDirectory: backupDirectory, media: const []), throwsA(isA<FileSystemException>()));
    expect(outside.listSync(), isEmpty);
  });

  test('rejects a symlinked managed root before restoring files', () async {
    await Directory('${backupDirectory.path}/media').create(recursive: true);
    await File('${backupDirectory.path}/wasel_media_manifest.json').writeAsString(jsonEncode({'formatVersion': 1, 'files': []}));
    final realDirectory = Directory('${temporaryDirectory.path}/real-managed');
    await managedDirectory.rename(realDirectory.path);
    final outside = Directory('${temporaryDirectory.path}/outside-managed');
    await outside.create();
    await Link(managedDirectory.path).create(outside.path);
    await expectLater(service.restoreBackup(backupDirectory: backupDirectory), throwsA(isA<FileSystemException>()));
    expect(outside.listSync(), isEmpty);
  });

  test('does not overwrite files in an existing media backup folder', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');
    final filesDirectory = Directory('${backupDirectory.path}/media');
    await filesDirectory.create(recursive: true);
    final sentinel = File('${filesDirectory.path}/keep.txt');
    await sentinel.writeAsString('keep');
    await expectLater(service.createBackup(backupDirectory: backupDirectory, media: [media('media-1', original.path)]), throwsA(isA<FileSystemException>()));
    expect(await sentinel.readAsString(), 'keep');
  });

  test('rejects a symlinked media directory during restore', () async {
    final outside = Directory('${temporaryDirectory.path}/outside-media');
    await outside.create();
    final externalPayload = File('${outside.path}/payload.jpg');
    await externalPayload.writeAsString('outside-secret');
    await backupDirectory.create();
    await Link('${backupDirectory.path}/media').create(outside.path);
    await File('${backupDirectory.path}/wasel_media_manifest.json').writeAsString(
      jsonEncode({'formatVersion': 1, 'files': [{'mediaId': 'media-1', 'backupFile': 'payload.jpg'}]}),
    );
    await expectLater(service.restoreBackup(backupDirectory: backupDirectory), throwsA(isA<FileSystemException>()));
    expect(managedDirectory.listSync(), isEmpty);
    expect(await externalPayload.readAsString(), 'outside-secret');
  });

  test('rejects a symlinked backup directory before reading its manifest', () async {
    final outside = Directory('${temporaryDirectory.path}/outside-backup');
    await outside.create();
    await File('${outside.path}/wasel_media_manifest.json').writeAsString(jsonEncode({'formatVersion': 1, 'files': []}));
    await Link(backupDirectory.path).create(outside.path);
    await expectLater(service.restoreBackup(backupDirectory: backupDirectory), throwsA(isA<FileSystemException>()));
    expect(managedDirectory.listSync(), isEmpty);
  });

  test('rejects a symlinked manifest during restore', () async {
    final outsideManifest = File('${temporaryDirectory.path}/outside-manifest.json');
    await outsideManifest.writeAsString(jsonEncode({'formatVersion': 1, 'files': []}));
    await Directory('${backupDirectory.path}/media').create(recursive: true);
    await Link('${backupDirectory.path}/wasel_media_manifest.json').create(outsideManifest.path);
    await expectLater(service.restoreBackup(backupDirectory: backupDirectory), throwsA(isA<FileSystemException>()));
    expect(managedDirectory.listSync(), isEmpty);
  });

  test('rejects a symlinked media destination during backup', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');
    final outside = Directory('${temporaryDirectory.path}/outside-media');
    await outside.create();
    await backupDirectory.create();
    await Link('${backupDirectory.path}/media').create(outside.path);
    await expectLater(
      service.createBackup(backupDirectory: backupDirectory, media: [media('media-1', original.path)]),
      throwsA(isA<FileSystemException>()),
    );
    expect(outside.listSync(), isEmpty);
  });

  test('rejects a symlinked manifest destination during backup', () async {
    final original = File('${managedDirectory.path}/original.jpg');
    await original.writeAsString('image-payload');
    final outsideManifest = File('${temporaryDirectory.path}/outside-manifest.json');
    await outsideManifest.writeAsString('preserve-this');
    await Directory('${backupDirectory.path}/media').create(recursive: true);
    await Link('${backupDirectory.path}/wasel_media_manifest.json').create(outsideManifest.path);
    await expectLater(
      service.createBackup(backupDirectory: backupDirectory, media: [media('media-1', original.path)]),
      throwsA(isA<FileSystemException>()),
    );
    expect(await outsideManifest.readAsString(), 'preserve-this');
    expect(Directory('${backupDirectory.path}/media').listSync(), isEmpty);
  });
}
