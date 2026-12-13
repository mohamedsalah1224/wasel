import 'dart:convert';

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
}
