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
}
