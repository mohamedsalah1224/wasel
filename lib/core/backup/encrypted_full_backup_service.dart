import 'dart:io';

import 'package:path/path.dart' as p;

import 'backup_encryption_service.dart';
import 'full_backup_service.dart';

/// Adds password protection around a complete database + media backup.
class EncryptedFullBackupService {
  EncryptedFullBackupService({
    required FullBackupService fullBackup,
    required BackupEncryptionService encryption,
    required Directory temporaryRoot,
  })  : _fullBackup = fullBackup,
        _encryption = encryption,
        _temporaryRoot = temporaryRoot;

  final FullBackupService _fullBackup;
  final BackupEncryptionService _encryption;
  final Directory _temporaryRoot;

  Future<void> createBackup({
    required Directory destinationDirectory,
    required String passphrase,
  }) async {
    final workDirectory = await _createWorkDirectory('wasel_encrypt_');
    final plainBackup = Directory(p.join(workDirectory.path, 'plain'));
    try {
      await _fullBackup.createBackup(backupDirectory: plainBackup);
      await _encryption.encryptDirectory(
        sourceDirectory: plainBackup,
        destinationDirectory: destinationDirectory,
        passphrase: passphrase,
      );
    } finally {
      if (await workDirectory.exists()) {
        await workDirectory.delete(recursive: true);
      }
    }
  }

  Future<void> restoreBackup({
    required Directory encryptedDirectory,
    required String passphrase,
  }) async {
    final workDirectory = await _createWorkDirectory('wasel_decrypt_');
    final plainBackup = Directory(p.join(workDirectory.path, 'plain'));
    try {
      await _encryption.decryptDirectory(
        encryptedDirectory: encryptedDirectory,
        destinationDirectory: plainBackup,
        passphrase: passphrase,
      );
      await _fullBackup.restoreBackup(backupDirectory: plainBackup);
    } finally {
      if (await workDirectory.exists()) {
        await workDirectory.delete(recursive: true);
      }
    }
  }

  Future<Directory> _createWorkDirectory(String prefix) async {
    await _temporaryRoot.create(recursive: true);
    return Directory.systemTemp.createTemp(prefix);
  }
}
