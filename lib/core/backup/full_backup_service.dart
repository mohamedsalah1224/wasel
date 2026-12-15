import 'dart:convert';
import 'dart:io';

import '../../features/contacts/data/storage/media_files_backup_service.dart';
import '../../features/contacts/domain/entities/contact_media.dart';
import '../database/database_backup_service.dart';

/// Coordinates a complete WASEL backup: SQLite rows plus managed media bytes.
///
/// The backup directory contains [DatabaseBackupService]'s JSON payload in
/// [databaseBackupFileName] and the media manifest/files created by
/// [MediaFilesBackupService].
class FullBackupService {
  FullBackupService({
    required DatabaseBackupService databaseBackup,
    required MediaFilesBackupService mediaBackup,
  })  : _databaseBackup = databaseBackup,
        _mediaBackup = mediaBackup;

  static const String databaseBackupFileName = 'wasel_database_backup.json';

  final DatabaseBackupService _databaseBackup;
  final MediaFilesBackupService _mediaBackup;

  /// Creates both halves of a backup from the same exported metadata snapshot.
  Future<Directory> createBackup({
    required Directory backupDirectory,
  }) async {
    await _ensureRealDirectory(backupDirectory);
    final databaseFile = File(
      '${backupDirectory.path}/$databaseBackupFileName',
    );
    await _requireRegularFileOrMissing(databaseFile.path, 'Database backup file');
    final databaseJson = await _databaseBackup.createBackup();
    final decoded = jsonDecode(databaseJson) as Map<String, dynamic>;
    final tables = decoded['tables'] as Map<String, dynamic>;
    final mediaRows = (tables['contact_media'] as List)
        .cast<Map<String, dynamic>>();
    final media = mediaRows.map(_mediaFromRow).toList(growable: false);

    await _mediaBackup.createBackup(
      backupDirectory: backupDirectory,
      media: media,
    );
    await databaseFile.writeAsString(databaseJson, flush: true);
    return backupDirectory;
  }

  /// Restores media first, rewrites each stored path in the database payload,
  /// then applies the database backup transactionally.
  ///
  /// If database restoration fails, newly restored files are removed so a
  /// failed operation does not leave orphaned media in managed storage.
  Future<void> restoreBackup({
    required Directory backupDirectory,
  }) async {
    await _requireRealDirectory(backupDirectory);
    final databaseFile = File(
      '${backupDirectory.path}/$databaseBackupFileName',
    );
    if (!await databaseFile.exists()) {
      throw const FormatException('Database backup file is missing.');
    }
    await _requireRegularFile(databaseFile.path, 'Database backup file');

    final decoded = jsonDecode(await databaseFile.readAsString());
    if (decoded is! Map<String, dynamic> ||
        decoded['tables'] is! Map<String, dynamic>) {
      throw const FormatException('Malformed database backup.');
    }
    final tables = decoded['tables'] as Map<String, dynamic>;
    final rawMediaRows = tables['contact_media'];
    if (rawMediaRows is! List) {
      throw const FormatException('Media metadata is missing from database backup.');
    }
    final mediaRows = <Map<String, dynamic>>[];
    for (final raw in rawMediaRows) {
      if (raw is! Map<String, dynamic> ||
          raw['id'] is! String ||
          raw['storage_path'] is! String) {
        throw const FormatException('Invalid media metadata in database backup.');
      }
      mediaRows.add(raw);
    }

    final expectedIds = mediaRows.map((row) => row['id'] as String).toSet();
    final restoredPaths = await _mediaBackup.restoreBackup(
      backupDirectory: backupDirectory,
      expectedMediaIds: expectedIds,
      onBeforeCopy: _databaseBackup.queuePendingMediaDeletions,
    );
    if (restoredPaths.keys.toSet().length != expectedIds.length ||
        !restoredPaths.keys.toSet().containsAll(expectedIds)) {
      await _deleteRestoredFiles(restoredPaths.values);
      throw const FormatException(
        'Media files do not match the database backup metadata.',
      );
    }

    for (final row in mediaRows) {
      row['storage_path'] = restoredPaths[row['id'] as String]!;
    }
    try {
      await _databaseBackup.restoreBackup(
        jsonEncode(decoded),
        completePendingMediaDeletions: restoredPaths.values,
      );
    } catch (_) {
      await _deleteRestoredFiles(restoredPaths.values);
      rethrow;
    }
  }

  Future<void> _ensureRealDirectory(Directory directory) async {
    var type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.directory &&
            type != FileSystemEntityType.notFound)) {
      throw FileSystemException(
        'Backup destination must be a real directory.',
        directory.path,
      );
    }
    await directory.create(recursive: true);
    type = await FileSystemEntity.type(directory.path, followLinks: false);
    if (type != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Backup destination must be a real directory.',
        directory.path,
      );
    }
  }

  Future<void> _requireRealDirectory(Directory directory) async {
    if (await FileSystemEntity.type(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw FileSystemException(
        'Backup source must be a real directory.',
        directory.path,
      );
    }
  }

  Future<void> _requireRegularFileOrMissing(String path, String label) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw FileSystemException('$label must be a regular file.', path);
    }
  }

  Future<void> _requireRegularFile(String path, String label) async {
    if (await FileSystemEntity.type(path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException('$label must be a regular file.', path);
    }
  }

  ContactMedia _mediaFromRow(Map<String, dynamic> row) {
    final typeName = row['media_type'] as String;
    return ContactMedia(
      id: row['id'] as String,
      contactId: row['contact_id'] as String,
      storagePath: row['storage_path'] as String,
      fileName: row['file_name'] as String,
      mediaType: ContactMediaType.values.firstWhere(
        (type) => type.name == typeName,
        orElse: () => ContactMediaType.document,
      ),
      createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
      mimeType: row['mime_type'] as String?,
      sizeBytes: row['size_bytes'] as int?,
      note: row['note'] as String?,
      latitude: (row['latitude'] as num?)?.toDouble(),
      longitude: (row['longitude'] as num?)?.toDouble(),
      capturedAt: row['captured_at'] == null
          ? null
          : DateTime.parse(row['captured_at'] as String).toUtc(),
    );
  }

  Future<void> _deleteRestoredFiles(Iterable<String> paths) async {
    for (final path in paths) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }
}
