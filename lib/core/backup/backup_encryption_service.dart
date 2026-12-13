import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Password-based authenticated encryption for portable backup payloads.
///
/// Each payload gets a fresh salt and nonce. The password is never stored in
/// the envelope. AES-256-GCM authenticates the ciphertext and PBKDF2-HMAC-SHA256
/// derives the key from the user-supplied passphrase.
class BackupEncryptionService {
  BackupEncryptionService({
    AesGcm? cipher,
    Pbkdf2? keyDerivation,
  })  : _cipher = cipher ?? AesGcm.with256bits(),
        _keyDerivation = keyDerivation ??
            Pbkdf2(
              macAlgorithm: Hmac.sha256(),
              iterations: 210000,
              bits: 256,
            );

  static const int formatVersion = 1;
  static const int _saltLength = 16;

  final AesGcm _cipher;
  final Pbkdf2 _keyDerivation;

  Future<Uint8List> encrypt({
    required List<int> plaintext,
    required String passphrase,
  }) async {
    _validatePassphrase(passphrase);
    final salt = _cipher.newNonce(); // replaced below with an independent KDF salt
    final kdfSalt = Cryptography.instance.newRandomBytes(_saltLength);
    final key = await _deriveKey(passphrase, kdfSalt);
    final box = await _cipher.encrypt(
      plaintext,
      secretKey: key,
    );
    final envelope = <String, Object>{
      'formatVersion': formatVersion,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': 210000,
      'cipher': 'AES-256-GCM',
      'salt': base64Encode(kdfSalt),
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'ciphertext': base64Encode(box.cipherText),
    };
    // Keep the generated salt distinct from the cipher nonce.
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  Future<Uint8List> decrypt({
    required List<int> encrypted,
    required String passphrase,
  }) async {
    _validatePassphrase(passphrase);
    final decoded = jsonDecode(utf8.decode(encrypted));
    if (decoded is! Map<String, dynamic> ||
        decoded['formatVersion'] != formatVersion ||
        decoded['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        decoded['iterations'] != 210000 ||
        decoded['cipher'] != 'AES-256-GCM' ||
        decoded['salt'] is! String ||
        decoded['nonce'] is! String ||
        decoded['mac'] is! String ||
        decoded['ciphertext'] is! String) {
      throw const FormatException('Unsupported or malformed encrypted backup.');
    }

    try {
      final salt = base64Decode(decoded['salt'] as String);
      final nonce = base64Decode(decoded['nonce'] as String);
      final mac = base64Decode(decoded['mac'] as String);
      final ciphertext = base64Decode(decoded['ciphertext'] as String);
      if (salt.length != _saltLength || nonce.length != 12 || mac.length != 16) {
        throw const FormatException('Invalid encrypted backup parameters.');
      }
      final key = await _deriveKey(passphrase, salt);
      final plaintext = await _cipher.decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      return Uint8List.fromList(plaintext);
    } on SecretBoxAuthenticationError {
      throw const FormatException(
        'Unable to decrypt backup: passphrase is incorrect or data was modified.',
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'Unable to decrypt backup: passphrase is incorrect or data was modified.',
      );
    }
  }

  Future<SecretKey> _deriveKey(String passphrase, List<int> salt) =>
      _keyDerivation.deriveKey(
        secretKey: SecretKey(utf8.encode(passphrase)),
        nonce: salt,
      );

  void _validatePassphrase(String passphrase) {
    if (passphrase.trim().length < 12) {
      throw ArgumentError.value(
        passphrase,
        'passphrase',
        'Use a passphrase with at least 12 characters.',
      );
    }
  }
}
