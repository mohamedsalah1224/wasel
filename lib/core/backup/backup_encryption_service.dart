import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/helpers.dart' show randomBytes;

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
  static const int directoryFormatVersion = 2;
  static const int _legacyDirectoryFormatVersion = 1;
  static const int _saltLength = 16;
  static const int _maxManifestEntries = 100000;

  final AesGcm _cipher;
  final Pbkdf2 _keyDerivation;

  Future<Uint8List> encrypt({
    required List<int> plaintext,
    required String passphrase,
  }) async {
    _validatePassphrase(passphrase);
    final kdfSalt = randomBytes(_saltLength);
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


  /// Encrypts every regular file in [sourceDirectory] into a separate
  /// authenticated payload while preserving its relative path.
  ///
  /// The file list is itself encrypted as manifest.enc. File names in the
  /// backup are therefore not exposed by the index.
  Future<void> encryptDirectory({
    required Directory sourceDirectory,
    required Directory destinationDirectory,
    required String passphrase,
  }) async {
    _validatePassphrase(passphrase);
    await _validateRealDirectory(sourceDirectory, createIfMissing: false);
    if (!await sourceDirectory.exists()) {
      throw const FileSystemException('Backup source directory does not exist.');
    }
    final sourceRoot = p.normalize(p.absolute(sourceDirectory.path));
    final destinationRoot = p.normalize(p.absolute(destinationDirectory.path));
    if (p.equals(sourceRoot, destinationRoot) ||
        p.isWithin(sourceRoot, destinationRoot) ||
        p.isWithin(destinationRoot, sourceRoot)) {
      throw ArgumentError('Source and destination directories must differ.');
    }

    await _ensureEmptyDirectory(destinationDirectory);
    final relativePaths = <String>[];
    final createdFiles = <String>[];
    final createdDirectories = <String>[];
    try {
      await for (final entity in sourceDirectory.list(recursive: true, followLinks: false)) {
        if (entity is Link) {
          throw const FormatException('Symbolic links are not supported in backups.');
        }
        if (entity is! File) continue;
        final absolutePath = p.normalize(p.absolute(entity.path));
        if (!p.isWithin(sourceRoot, absolutePath)) {
          throw const FormatException('Source file escapes backup directory.');
        }
        final relativePath = p.relative(absolutePath, from: sourceRoot);
        _validateRelativePath(relativePath);
        if (relativePath == 'manifest') {
          throw const FormatException(
            'A source file named manifest is reserved by the backup format.',
          );
        }
        final encryptedRelative = '$relativePath.enc';
        final outputPath = p.join(destinationRoot, encryptedRelative);
        await _createTrackedDirectory(
          p.dirname(outputPath),
          destinationRoot,
          createdDirectories,
        );
        // Stream payloads so large files are not buffered in memory.
        createdFiles.add(outputPath);
        final metadataPath = '$outputPath.meta';
        createdFiles.add(metadataPath);
        await _encryptFileStream(
          source: entity,
          destination: File(outputPath),
          metadataFile: File(metadataPath),
          passphrase: passphrase,
          associatedData: utf8.encode(relativePath),
        );
        relativePaths.add(relativePath);
      }

      final manifest = utf8.encode(jsonEncode({
        'formatVersion': directoryFormatVersion,
        'files': relativePaths,
      }));
      final encryptedManifest = await encrypt(
        plaintext: manifest,
        passphrase: passphrase,
      );
      final manifestFile = File(p.join(destinationRoot, 'manifest.enc'));
      createdFiles.add(manifestFile.path);
      await manifestFile.writeAsBytes(encryptedManifest, flush: true);
    } catch (_) {
      await _cleanupCreatedOutput(createdFiles, createdDirectories);
      rethrow;
    }
  }

  /// Decrypts a directory created by [encryptDirectory].
  ///
  /// The encrypted manifest is authenticated before any output files are
  /// written. Relative paths are validated to prevent directory traversal.
  Future<void> decryptDirectory({
    required Directory encryptedDirectory,
    required Directory destinationDirectory,
    required String passphrase,
  }) async {
    _validatePassphrase(passphrase);
    final encryptedRoot = p.normalize(p.absolute(encryptedDirectory.path));
    final destinationRoot = p.normalize(p.absolute(destinationDirectory.path));
    await _validateRealDirectory(encryptedDirectory, createIfMissing: false);
    if (!await encryptedDirectory.exists()) {
      throw const FileSystemException('Encrypted backup directory does not exist.');
    }
    if (p.equals(encryptedRoot, destinationRoot) ||
        p.isWithin(encryptedRoot, destinationRoot) ||
        p.isWithin(destinationRoot, encryptedRoot)) {
      throw ArgumentError('Decrypted output must be outside encrypted backup.');
    }

    final manifestFile = File(p.join(encryptedRoot, 'manifest.enc'));
    if (await FileSystemEntity.type(manifestFile.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const FormatException('Encrypted backup manifest is missing.');
    }
    final manifestBytes = await decrypt(
      encrypted: await manifestFile.readAsBytes(),
      passphrase: passphrase,
    );
    final decoded = jsonDecode(utf8.decode(manifestBytes));
    final directoryVersion =
        decoded is Map<String, dynamic> ? decoded['formatVersion'] : null;
    if (decoded is! Map<String, dynamic> ||
        (directoryVersion != _legacyDirectoryFormatVersion &&
            directoryVersion != directoryFormatVersion) ||
        decoded['files'] is! List ||
        (decoded['files'] as List).length > _maxManifestEntries ||
        (decoded['files'] as List).any((item) => item is! String)) {
      throw const FormatException('Invalid encrypted backup manifest.');
    }
    final paths = (decoded['files'] as List).cast<String>();
    if (paths.toSet().length != paths.length) {
      throw const FormatException('Duplicate paths in encrypted backup manifest.');
    }
    for (final relativePath in paths) {
      _validateRelativePath(relativePath);
    }

    await _ensureEmptyDirectory(destinationDirectory);
    final createdFiles = <String>[];
    final createdDirectories = <String>[];
    try {
      for (final relativePath in paths) {
        final encryptedPath = p.normalize(
          p.join(encryptedRoot, '$relativePath.enc'),
        );
        if (!p.isWithin(encryptedRoot, encryptedPath)) {
          throw const FormatException('Encrypted file path escapes backup directory.');
        }
        final encryptedParent = p.dirname(encryptedPath);
        await _validateDirectoryChain(encryptedRoot, encryptedParent);
        final encryptedFile = File(encryptedPath);
        if (await FileSystemEntity.type(encryptedPath, followLinks: false) !=
            FileSystemEntityType.file) {
          throw FileSystemException('Encrypted backup file is missing.', encryptedPath);
        }
        final outputPath = p.normalize(p.join(destinationRoot, relativePath));
        if (!p.isWithin(destinationRoot, outputPath)) {
          throw const FormatException('Restore path escapes destination directory.');
        }
        await _createTrackedDirectory(
          p.dirname(outputPath),
          destinationRoot,
          createdDirectories,
        );
        // Track before writing so a partial write is removed on failure.
        createdFiles.add(outputPath);
        if (directoryVersion == _legacyDirectoryFormatVersion) {
          final plaintext = await decrypt(
            encrypted: await encryptedFile.readAsBytes(),
            passphrase: passphrase,
          );
          await File(outputPath).writeAsBytes(plaintext, flush: true);
        } else {
          final metadataFile = File('$encryptedPath.meta');
          if (await FileSystemEntity.type(metadataFile.path, followLinks: false) !=
              FileSystemEntityType.file) {
            throw FileSystemException(
              'Encrypted backup file metadata is missing.',
              metadataFile.path,
            );
          }
          await _decryptFileStream(
            encryptedFile: encryptedFile,
            metadataFile: metadataFile,
            destination: File(outputPath),
            passphrase: passphrase,
            associatedData: utf8.encode(relativePath),
          );
        }
      }
    } catch (_) {
      await _cleanupCreatedOutput(createdFiles, createdDirectories);
      rethrow;
    }
  }

  Future<void> _encryptFileStream({
    required File source,
    required File destination,
    required File metadataFile,
    required String passphrase,
    required List<int> associatedData,
  }) async {
    final salt = randomBytes(_saltLength);
    final nonce = _cipher.newNonce();
    final key = await _deriveKey(passphrase, salt);
    Mac? mac;
    final sink = destination.openWrite();
    try {
      await sink.addStream(_cipher.encryptStream(
        source.openRead(),
        secretKey: key,
        nonce: nonce,
        aad: associatedData,
        onMac: (value) => mac = value,
      ));
      await sink.flush();
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      rethrow;
    }
    await sink.close();
    final finalMac = mac;
    if (finalMac == null) {
      throw StateError('Streaming encryption did not produce an authentication tag.');
    }
    await metadataFile.writeAsString(jsonEncode({
      'formatVersion': directoryFormatVersion,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': 210000,
      'cipher': 'AES-256-GCM',
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'mac': base64Encode(finalMac.bytes),
    }), flush: true);
  }

  Future<void> _decryptFileStream({
    required File encryptedFile,
    required File metadataFile,
    required File destination,
    required String passphrase,
    required List<int> associatedData,
  }) async {
    final decoded = jsonDecode(await metadataFile.readAsString());
    if (decoded is! Map<String, dynamic> ||
        decoded['formatVersion'] != directoryFormatVersion ||
        decoded['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        decoded['iterations'] != 210000 ||
        decoded['cipher'] != 'AES-256-GCM' ||
        decoded['salt'] is! String ||
        decoded['nonce'] is! String ||
        decoded['mac'] is! String) {
      throw const FormatException('Invalid encrypted media metadata.');
    }

    try {
      final salt = base64Decode(decoded['salt'] as String);
      final nonce = base64Decode(decoded['nonce'] as String);
      final macBytes = base64Decode(decoded['mac'] as String);
      if (salt.length != _saltLength || nonce.length != 12 || macBytes.length != 16) {
        throw const FormatException('Invalid encrypted media parameters.');
      }
      final key = await _deriveKey(passphrase, salt);
      final sink = destination.openWrite();
      try {
        await sink.addStream(_cipher.decryptStream(
          encryptedFile.openRead(),
          secretKey: key,
          nonce: nonce,
          mac: Mac(macBytes),
          aad: associatedData,
        ));
        await sink.flush();
      } catch (_) {
        try {
          await sink.close();
        } catch (_) {}
        rethrow;
      }
      await sink.close();
    } on SecretBoxAuthenticationError {
      throw const FormatException(
        'Unable to decrypt backup: passphrase is incorrect or data was modified.',
      );
    } on FormatException {
      rethrow;
    }
  }

  Future<void> _createTrackedDirectory(
    String path,
    String root,
    List<String> createdDirectories,
  ) async {
    final normalizedPath = p.normalize(p.absolute(path));
    final normalizedRoot = p.normalize(p.absolute(root));
    if (!p.equals(normalizedPath, normalizedRoot) &&
        !p.isWithin(normalizedRoot, normalizedPath)) {
      throw const FormatException('Output directory escapes backup destination.');
    }

    final missing = <String>[];
    var current = normalizedPath;
    while (!p.equals(current, normalizedRoot)) {
      final type = await FileSystemEntity.type(current, followLinks: false);
      if (type == FileSystemEntityType.directory) break;
      if (type != FileSystemEntityType.notFound) {
        throw FileSystemException(
          'Output path contains a non-directory or symbolic link.',
          current,
        );
      }
      missing.add(current);
      current = p.dirname(current);
      if (!p.equals(current, normalizedRoot) &&
          !p.isWithin(normalizedRoot, current)) {
        throw const FormatException('Output directory escapes backup destination.');
      }
    }

    for (final directoryPath in missing.reversed) {
      await Directory(directoryPath).create();
      createdDirectories.add(directoryPath);
    }
  }

  Future<void> _cleanupCreatedOutput(
    List<String> files,
    List<String> directories,
  ) async {
    for (final path in files.reversed) {
      if (await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.file) {
        await File(path).delete();
      }
    }
    for (final path in directories.reversed) {
      if (await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.directory) {
        final directory = Directory(path);
        if (await directory.list(followLinks: false).isEmpty) {
          await directory.delete();
        }
      }
    }
  }

  void _validateRelativePath(String value) {
    final segments = value.split(RegExp(r'[/\\\\]'));
    if (value.isEmpty ||
        value.contains('\u0000') ||
        value.contains('\\') ||
        value.contains(':') ||
        p.isAbsolute(value) ||
        segments.any((segment) => segment == '..' || segment == '.' || segment.isEmpty)) {
      throw const FormatException('Invalid path in encrypted backup.');
    }
  }

  Future<void> _validateRealDirectory(
    Directory directory, {
    required bool createIfMissing,
  }) async {
    final path = p.normalize(p.absolute(directory.path));
    var type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.directory &&
            type != FileSystemEntityType.notFound)) {
      throw FileSystemException('Expected a real directory.', path);
    }
    if (type == FileSystemEntityType.notFound && createIfMissing) {
      await directory.create(recursive: true);
      type = await FileSystemEntity.type(path, followLinks: false);
      if (type != FileSystemEntityType.directory) {
        throw FileSystemException('Expected a real directory.', path);
      }
    }
  }

  Future<void> _validateDirectoryChain(String root, String target) async {
    if (!p.isWithin(root, target) && !p.equals(root, target)) {
      throw const FormatException('Encrypted directory path escapes backup root.');
    }
    final relative = p.relative(target, from: root);
    var current = root;
    if (relative == '.') return;
    for (final segment in p.split(relative)) {
      current = p.join(current, segment);
      if (await FileSystemEntity.type(current, followLinks: false) !=
          FileSystemEntityType.directory) {
        throw FileSystemException(
          'Encrypted backup contains a missing or symbolic-link directory.',
          current,
        );
      }
    }
  }

  Future<void> _ensureEmptyDirectory(Directory directory) async {
    await _validateRealDirectory(directory, createIfMissing: true);
    if ((await directory.list(followLinks: false).toList()).isNotEmpty) {
      throw FileSystemException(
        'Backup destination must be an empty directory.',
        directory.path,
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
