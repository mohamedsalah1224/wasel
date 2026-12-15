import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wasel/core/backup/backup_encryption_service.dart';

void main() {
  late BackupEncryptionService service;

  setUp(() {
    service = BackupEncryptionService();
  });

  test('encrypts and decrypts backup bytes with the same passphrase', () async {
    final original = utf8.encode('WASEL private backup payload');
    final encrypted = await service.encrypt(
      plaintext: original,
      passphrase: 'a-long-private-passphrase',
    );

    expect(utf8.decode(encrypted), isNot(utf8.decode(original)));
    final restored = await service.decrypt(
      encrypted: encrypted,
      passphrase: 'a-long-private-passphrase',
    );
    expect(restored, original);
  });

  test('uses a fresh salt and nonce for each encrypted payload', () async {
    final first = await service.encrypt(
      plaintext: [1, 2, 3],
      passphrase: 'a-long-private-passphrase',
    );
    final second = await service.encrypt(
      plaintext: [1, 2, 3],
      passphrase: 'a-long-private-passphrase',
    );
    expect(first, isNot(second));
  });

  test('rejects an incorrect passphrase', () async {
    final encrypted = await service.encrypt(
      plaintext: [1, 2, 3, 4],
      passphrase: 'a-long-private-passphrase',
    );

    await expectLater(
      service.decrypt(
        encrypted: encrypted,
        passphrase: 'a-different-private-passphrase',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects tampered ciphertext', () async {
    final encrypted = await service.encrypt(
      plaintext: [10, 20, 30],
      passphrase: 'a-long-private-passphrase',
    );
    final envelope = jsonDecode(utf8.decode(encrypted)) as Map<String, dynamic>;
    final ciphertext = base64Decode(envelope['ciphertext'] as String);
    ciphertext[0] ^= 0x01;
    envelope['ciphertext'] = base64Encode(ciphertext);

    await expectLater(
      service.decrypt(
        encrypted: utf8.encode(jsonEncode(envelope)),
        passphrase: 'a-long-private-passphrase',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('requires a strong passphrase', () async {
    await expectLater(
      service.encrypt(plaintext: [1], passphrase: 'short'),
      throwsArgumentError,
    );
  });

  test('encrypts and restores a directory tree', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_test_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final restored = Directory('${root.path}/restored');
    try {
      await Directory('${source.path}/media').create(recursive: true);
      await File('${source.path}/database.json').writeAsString('private database');
      await File('${source.path}/media/photo.bin').writeAsBytes([1, 2, 3, 4]);

      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );
      expect(await File('${encrypted.path}/database.json.enc').exists(), isTrue);
      expect(await File('${encrypted.path}/manifest.enc').exists(), isTrue);

      await service.decryptDirectory(
        encryptedDirectory: encrypted,
        destinationDirectory: restored,
        passphrase: 'a-long-private-passphrase',
      );
      expect(
        await File('${restored.path}/database.json').readAsString(),
        'private database',
      );
      expect(
        await File('${restored.path}/media/photo.bin').readAsBytes(),
        [1, 2, 3, 4],
      );
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('does not leave partial decrypted files after authentication failure', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_failure_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final restored = Directory('${root.path}/restored');
    try {
      await source.create();
      await File('${source.path}/a.txt').writeAsString('alpha');
      await File('${source.path}/b.txt').writeAsString('bravo');
      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );

      final file = File('${encrypted.path}/b.txt.enc');
      final bytes = await file.readAsBytes();
      bytes[bytes.length - 3] ^= 0x20;
      await file.writeAsBytes(bytes);

      await expectLater(
        service.decryptDirectory(
          encryptedDirectory: encrypted,
          destinationDirectory: restored,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FormatException>()),
      );
      expect(restored.listSync(recursive: true), isEmpty);
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('removes created files and directories after a partial encrypted restore', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_partial_restore_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final restored = Directory('${root.path}/restored');
    try {
      await Directory('${source.path}/nested').create(recursive: true);
      await File('${source.path}/nested/first.txt').writeAsString('first payload');
      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );

      final manifestBytes = await service.decrypt(
        encrypted: await File('${encrypted.path}/manifest.enc').readAsBytes(),
        passphrase: 'a-long-private-passphrase',
      );
      final manifest = jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>;
      manifest['files'] = ['nested/first.txt', 'missing/second.txt'];
      await File('${encrypted.path}/manifest.enc').writeAsBytes(
        await service.encrypt(
          plaintext: utf8.encode(jsonEncode(manifest)),
          passphrase: 'a-long-private-passphrase',
        ),
      );

      await expectLater(
        service.decryptDirectory(
          encryptedDirectory: encrypted,
          destinationDirectory: restored,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await restored.list(recursive: true).toList(), isEmpty);
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('streams large encrypted files without changing their bytes', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_large_stream_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final restored = Directory('${root.path}/restored');
    const length = 16 * 1024 * 1024;
    try {
      await source.create();
      final sourceFile = File('${source.path}/large.bin');
      final sink = sourceFile.openWrite();
      final chunk = List<int>.generate(64 * 1024, (i) => i % 251);
      for (var written = 0; written < length; written += chunk.length) {
        sink.add(chunk);
      }
      await sink.close();
      await File('${source.path}/empty.bin').create();

      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );
      expect(await File('${encrypted.path}/large.bin.enc').length(), length);
      expect(await File('${encrypted.path}/large.bin.enc.meta').exists(), isTrue);
      expect(await File('${encrypted.path}/empty.bin.enc').exists(), isTrue);

      await service.decryptDirectory(
        encryptedDirectory: encrypted,
        destinationDirectory: restored,
        passphrase: 'a-long-private-passphrase',
      );
      final restoredFile = File('${restored.path}/large.bin');
      expect(await restoredFile.length(), length);
      expect(await File('${restored.path}/empty.bin').length(), 0);
      final restoredBytes = await restoredFile.openRead(0, 64 * 1024).fold<List<int>>(
        <int>[],
        (all, bytes) => all..addAll(bytes),
      );
      expect(restoredBytes, chunk);
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('rejects a root source file that collides with the encrypted manifest', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_manifest_collision_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    try {
      await source.create();
      await File('${source.path}/manifest').writeAsString('reserved');
      await expectLater(
        service.encryptDirectory(
          sourceDirectory: source,
          destinationDirectory: encrypted,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        await encrypted.list(followLinks: false).toList(),
        isEmpty,
      );
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('restores legacy version 1 encrypted directory backups', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_legacy_');
    final encrypted = Directory('${root.path}/encrypted');
    final restored = Directory('${root.path}/restored');
    try {
      await encrypted.create();
      final legacyPayload = await service.encrypt(
        plaintext: utf8.encode('legacy file contents'),
        passphrase: 'a-long-private-passphrase',
      );
      await File('${encrypted.path}/legacy.txt.enc').writeAsBytes(legacyPayload);
      final legacyManifest = await service.encrypt(
        plaintext: utf8.encode(jsonEncode({
          'formatVersion': 1,
          'files': ['legacy.txt'],
        })),
        passphrase: 'a-long-private-passphrase',
      );
      await File('${encrypted.path}/manifest.enc').writeAsBytes(legacyManifest);

      await service.decryptDirectory(
        encryptedDirectory: encrypted,
        destinationDirectory: restored,
        passphrase: 'a-long-private-passphrase',
      );
      expect(
        await File('${restored.path}/legacy.txt').readAsString(),
        'legacy file contents',
      );
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('refuses to write into a non-empty encryption destination', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_existing_');
    final source = Directory('${root.path}/source');
    final destination = Directory('${root.path}/destination');
    try {
      await source.create();
      await destination.create();
      final sentinel = File('${destination.path}/keep.txt');
      await sentinel.writeAsString('do not overwrite');
      await expectLater(
        service.encryptDirectory(
          sourceDirectory: source,
          destinationDirectory: destination,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await sentinel.readAsString(), 'do not overwrite');
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('refuses to decrypt into a non-empty destination', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_restore_existing_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final destination = Directory('${root.path}/destination');
    try {
      await source.create();
      await File('${source.path}/safe.txt').writeAsString('safe');
      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );
      await destination.create();
      final sentinel = File('${destination.path}/keep.txt');
      await sentinel.writeAsString('keep existing data');
      await expectLater(
        service.decryptDirectory(
          encryptedDirectory: encrypted,
          destinationDirectory: destination,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await sentinel.readAsString(), 'keep existing data');
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('rejects Windows-style traversal paths in encrypted manifests', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_windows_path_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final restored = Directory('${root.path}/restored');
    try {
      await source.create();
      await File('${source.path}/safe.txt').writeAsString('safe');
      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );
      final manifest = await service.decrypt(
        encrypted: await File('${encrypted.path}/manifest.enc').readAsBytes(),
        passphrase: 'a-long-private-passphrase',
      );
      final decoded = jsonDecode(utf8.decode(manifest)) as Map<String, dynamic>;
      decoded['files'] = [r'..\\outside.txt'];
      await File('${encrypted.path}/manifest.enc').writeAsBytes(
        await service.encrypt(
          plaintext: utf8.encode(jsonEncode(decoded)),
          passphrase: 'a-long-private-passphrase',
        ),
      );
      await expectLater(
        service.decryptDirectory(
          encryptedDirectory: encrypted,
          destinationDirectory: restored,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FormatException>()),
      );
      expect(await restored.exists(), isFalse);
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });


  test('rejects a symbolic-link source directory', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_source_link_');
    final outside = Directory('${root.path}/outside');
    final sourceLink = Link('${root.path}/source');
    final destination = Directory('${root.path}/encrypted');
    try {
      await outside.create();
      await File('${outside.path}/secret.txt').writeAsString('secret');
      await sourceLink.create(outside.path);

      await expectLater(
        service.encryptDirectory(
          sourceDirectory: Directory(sourceLink.path),
          destinationDirectory: destination,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await destination.exists(), isFalse);
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('rejects a symbolic-link encryption destination', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_destination_link_');
    final source = Directory('${root.path}/source');
    final outside = Directory('${root.path}/outside');
    final destinationLink = Link('${root.path}/encrypted');
    try {
      await source.create();
      await File('${source.path}/safe.txt').writeAsString('safe');
      await outside.create();
      final sentinel = File('${outside.path}/keep.txt');
      await sentinel.writeAsString('keep me');
      await destinationLink.create(outside.path);

      await expectLater(
        service.encryptDirectory(
          sourceDirectory: source,
          destinationDirectory: Directory(destinationLink.path),
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await sentinel.readAsString(), 'keep me');
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('rejects a symbolic-link encrypted backup root', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_encrypted_root_link_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final encryptedLink = Link('${root.path}/encrypted-link');
    final restored = Directory('${root.path}/restored');
    try {
      await source.create();
      await File('${source.path}/safe.txt').writeAsString('safe');
      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );
      await encryptedLink.create(encrypted.path);

      await expectLater(
        service.decryptDirectory(
          encryptedDirectory: Directory(encryptedLink.path),
          destinationDirectory: restored,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await restored.exists(), isFalse);
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('rejects a symbolic-link encrypted manifest', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_manifest_link_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final outsideManifest = File('${root.path}/outside-manifest.enc');
    final restored = Directory('${root.path}/restored');
    try {
      await source.create();
      await File('${source.path}/safe.txt').writeAsString('safe');
      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );
      await File('${encrypted.path}/manifest.enc').delete();
      await outsideManifest.writeAsBytes([1, 2, 3]);
      await Link('${encrypted.path}/manifest.enc').create(outsideManifest.path);

      await expectLater(
        service.decryptDirectory(
          encryptedDirectory: encrypted,
          destinationDirectory: restored,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FormatException>()),
      );
      expect(await restored.exists(), isFalse);
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

  test('rejects symbolic-link parent directories in encrypted payloads', () async {
    final root = await Directory.systemTemp.createTemp('wasel_crypto_payload_parent_link_');
    final source = Directory('${root.path}/source');
    final encrypted = Directory('${root.path}/encrypted');
    final outsideMedia = Directory('${root.path}/outside-media');
    final restored = Directory('${root.path}/restored');
    try {
      await Directory('${source.path}/media').create(recursive: true);
      await File('${source.path}/media/photo.bin').writeAsBytes([1, 2, 3]);
      await service.encryptDirectory(
        sourceDirectory: source,
        destinationDirectory: encrypted,
        passphrase: 'a-long-private-passphrase',
      );

      await Directory('${encrypted.path}/media').rename(outsideMedia.path);
      await Link('${encrypted.path}/media').create(outsideMedia.path);

      await expectLater(
        service.decryptDirectory(
          encryptedDirectory: encrypted,
          destinationDirectory: restored,
          passphrase: 'a-long-private-passphrase',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await restored.exists(), isTrue);
      expect(await restored.list(recursive: true).toList(), isEmpty);
    } finally {
      if (await root.exists()) await root.delete(recursive: true);
    }
  });

}
