import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wasel/features/contacts/data/storage/local_contact_media_storage.dart';

void main() {
  late Directory tempDirectory;
  late Directory storageDirectory;
  late LocalContactMediaStorage storage;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('wasel_media_test_');
    storageDirectory = Directory('${tempDirectory.path}/managed_media');
    storage = LocalContactMediaStorage(rootDirectory: storageDirectory);
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('imports a file with generated name and preserves its contents', () async {
    final source = File('${tempDirectory.path}/source photo.jpg');
    await source.writeAsString('sample-image-content');

    final storedPath = await storage.importFile(source.path);
    final stored = File(storedPath);

    expect(await stored.exists(), isTrue);
    expect(stored.parent.path, storageDirectory.path);
    expect(stored.path.endsWith('.jpg'), isTrue);
    expect(await stored.readAsString(), 'sample-image-content');
    expect(stored.path, isNot(contains('source photo')));
  });

  test('rejects missing source files', () async {
    expect(
      () => storage.importFile('${tempDirectory.path}/missing.pdf'),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('refuses to delete files outside managed storage', () async {
    final outside = File('${tempDirectory.path}/outside.txt');
    await outside.writeAsString('keep');
    expect(
      () => storage.deleteFile(outside.path),
      throwsArgumentError,
    );
    expect(await outside.exists(), isTrue);
  });

  test('refuses to create managed storage through a symbolic-link ancestor', () async {
    final realParent = Directory('${tempDirectory.path}/real-parent');
    await realParent.create();
    final linkedParent = Directory('${tempDirectory.path}/linked-parent');
    try {
      await Link(linkedParent.path).create(realParent.path);
    } on FileSystemException {
      return;
    }
    final nestedStorage = LocalContactMediaStorage(
      rootDirectory: Directory('${linkedParent.path}/managed_media'),
    );
    final source = File('${tempDirectory.path}/ancestor-source.txt');
    await source.writeAsString('private');

    await expectLater(
      nestedStorage.importFile(source.path),
      throwsA(isA<FileSystemException>()),
    );
    expect(await realParent.list(followLinks: false).toList(), isEmpty);
  });

  test('refuses to create managed storage through a symbolic-link root', () async {
    final outside = Directory('${tempDirectory.path}/outside');
    await outside.create();
    try {
      await Link(storageDirectory.path).create(outside.path);
    } on FileSystemException {
      return; // Symlink creation is unavailable on this platform.
    }
    final source = File('${tempDirectory.path}/source.txt');
    await source.writeAsString('private');

    expect(
      () => storage.importFile(source.path),
      throwsA(isA<FileSystemException>()),
    );
    expect(await outside.list(followLinks: false).toList(), isEmpty);
  });

  test('refuses to import a symbolic link as a source file', () async {
    final source = File('${tempDirectory.path}/source.txt');
    await source.writeAsString('private');
    final linkPath = '${tempDirectory.path}/source-link.txt';
    try {
      await Link(linkPath).create(source.path);
    } on FileSystemException {
      return; // Symlink creation is unavailable on this platform.
    }

    expect(
      () => storage.importFile(linkPath),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('refuses to delete through a symbolic-link parent', () async {
    final outside = Directory('${tempDirectory.path}/outside');
    await outside.create();
    final protected = File('${outside.path}/protected.txt');
    await protected.writeAsString('keep');
    await storageDirectory.create();
    final linkPath = '${storageDirectory.path}/linked';
    try {
      await Link(linkPath).create(outside.path);
    } on FileSystemException {
      return; // Symlink creation is unavailable on this platform.
    }

    expect(
      () => storage.deleteFile('$linkPath/protected.txt'),
      throwsArgumentError,
    );
    expect(await protected.readAsString(), 'keep');
  });

  test('deletes an imported file', () async {
    final source = File('${tempDirectory.path}/source.pdf');
    await source.writeAsString('document');
    final storedPath = await storage.importFile(source.path);

    await storage.deleteFile(storedPath);
    expect(await File(storedPath).exists(), isFalse);
  });
}
