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
    expect(p.basename(stored.path) == 'source photo.jpg', isFalse);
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

  test('deletes an imported file', () async {
    final source = File('${tempDirectory.path}/source.pdf');
    await source.writeAsString('document');
    final storedPath = await storage.importFile(source.path);

    await storage.deleteFile(storedPath);
    expect(await File(storedPath).exists(), isFalse);
  });
}
