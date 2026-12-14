import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/entities/contact_media.dart';

/// Copies media bytes into a portable backup folder.
///
/// Database metadata is exported by DatabaseBackupService. This service keeps
/// the file payload separate and returns an ID-to-new-path map on restore so
/// the caller can update restored metadata transactionally.
class MediaFilesBackupService {
  MediaFilesBackupService({
    required this.managedMediaDirectory,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final Directory managedMediaDirectory;
  final Uuid _uuid;

  static const int formatVersion = 1;
  static const String manifestFileName = 'wasel_media_manifest.json';

  Future<File> createBackup({
    required Directory backupDirectory,
    required List<ContactMedia> media,
  }) async {
    final managedRoot = p.normalize(p.absolute(managedMediaDirectory.path));
    await _validateManagedRoot(createIfMissing: false);
    final filesDirectory = Directory(p.join(backupDirectory.path, 'media'));
    await filesDirectory.create(recursive: true);
    if ((await filesDirectory.list(followLinks: false).toList()).isNotEmpty) {
      throw FileSystemException(
        'Media backup destination must be empty.',
        filesDirectory.path,
      );
    }
    final mediaIds = media.map((item) => item.id).toSet();
    if (mediaIds.length != media.length || media.any((item) => item.id.isEmpty)) {
      throw ArgumentError('Media backup entries must have unique, non-empty IDs.');
    }

    final entries = <Map<String, Object?>>[];
    final createdFiles = <String>[];
    try {
    for (final item in media) {
      final sourcePath = p.normalize(p.absolute(item.storagePath));
      if (!p.isWithin(managedRoot, sourcePath) ||
          p.equals(managedRoot, sourcePath) ||
          p.dirname(sourcePath) != managedRoot) {
        throw ArgumentError.value(
          item.storagePath,
          'media.storagePath',
          'Media must be inside the managed media directory.',
        );
      }
      final source = File(sourcePath);
      if (await FileSystemEntity.type(sourcePath, followLinks: false) !=
          FileSystemEntityType.file) {
        throw FileSystemException('Media file is missing.', sourcePath);
      }

      final extension = _safeExtension(sourcePath);
      final backupName = '${_uuid.v4()}$extension';
      final copied = await source.copy(p.join(filesDirectory.path, backupName));
      createdFiles.add(copied.path);
      entries.add({
        'mediaId': item.id,
        'backupFile': backupName,
        'fileName': item.fileName,
      });
    }

    final manifest = File(p.join(backupDirectory.path, manifestFileName));
    await manifest.writeAsString(jsonEncode({
      'formatVersion': formatVersion,
      'files': entries,
    }), flush: true);
    return manifest;
    } catch (_) {
      for (final path in createdFiles) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
      rethrow;
    }
  }

  /// Restores bytes under the managed directory with newly generated names.
  /// Returned paths are keyed by media ID; callers should persist them only
  /// after all files have been restored successfully.
  Future<Map<String, String>> restoreBackup({
    required Directory backupDirectory,
  }) async {
    final manifest = File(p.join(backupDirectory.path, manifestFileName));
    if (!await manifest.exists()) {
      throw const FormatException('Media backup manifest is missing.');
    }
    final decoded = jsonDecode(await manifest.readAsString());
    if (decoded is! Map<String, dynamic> ||
        decoded['formatVersion'] != formatVersion ||
        decoded['files'] is! List) {
      throw const FormatException('Unsupported or malformed media backup.');
    }

    final rawEntries = decoded['files'] as List;
    final validated = <({String id, String backupFile})>[];
    final seenIds = <String>{};
    for (final raw in rawEntries) {
      if (raw is! Map ||
          raw['mediaId'] is! String ||
          raw['backupFile'] is! String) {
        throw const FormatException('Invalid media backup entry.');
      }
      final id = raw['mediaId'] as String;
      final name = raw['backupFile'] as String;
      if (id.isEmpty ||
          !seenIds.add(id) ||
          name.isEmpty ||
          p.basename(name) != name ||
          name == '.' ||
          name == '..') {
        throw const FormatException('Invalid media backup path or identity.');
      }
      validated.add((id: id, backupFile: name));
    }

    await _validateManagedRoot(createIfMissing: true);
    final backupFilesRoot = p.normalize(
      p.absolute(p.join(backupDirectory.path, 'media')),
    );
    final restored = <String, String>{};
    final createdPaths = <String>[];
    try {
      for (final entry in validated) {
        final sourcePath = p.normalize(
          p.absolute(p.join(backupFilesRoot, entry.backupFile)),
        );
        if (!p.isWithin(backupFilesRoot, sourcePath)) {
          throw const FormatException('Media backup path escapes its directory.');
        }
        final source = File(sourcePath);
        if (await FileSystemEntity.type(sourcePath, followLinks: false) !=
            FileSystemEntityType.file) {
          throw FileSystemException('Backed up media file is missing.', sourcePath);
        }
        final destinationPath = p.join(
          managedMediaDirectory.path,
          '${_uuid.v4()}${_safeExtension(sourcePath)}',
        );
        await source.copy(destinationPath);
        createdPaths.add(destinationPath);
        restored[entry.id] = destinationPath;
      }
    } catch (_) {
      for (final path in createdPaths) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
      rethrow;
    }
    return restored;
  }


  /// Ensures the managed directory is a real directory, never a symlink.
  /// Media imports are stored as direct children, so nested paths are rejected.
  Future<void> _validateManagedRoot({required bool createIfMissing}) async {
    final root = p.normalize(p.absolute(managedMediaDirectory.path));
    var type = await FileSystemEntity.type(root, followLinks: false);
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.directory &&
            type != FileSystemEntityType.notFound)) {
      throw FileSystemException(
        'Managed media root must be a real directory.',
        root,
      );
    }
    if (type == FileSystemEntityType.notFound && createIfMissing) {
      await managedMediaDirectory.create(recursive: true);
      type = await FileSystemEntity.type(root, followLinks: false);
      if (type != FileSystemEntityType.directory) {
        throw FileSystemException(
          'Managed media root must be a real directory.',
          root,
        );
      }
    }
  }

  String _safeExtension(String path) {
    final extension = p.extension(path).toLowerCase();
    return RegExp(r'^\.[a-z0-9]{1,10}$').hasMatch(extension)
        ? extension
        : '';
  }
}
