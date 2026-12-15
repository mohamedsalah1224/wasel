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
    await backupDirectory.create(recursive: true);
    await _requireRealDirectory(backupDirectory.path, 'Backup directory');
    final managedRoot = p.normalize(p.absolute(managedMediaDirectory.path));
    await _validateManagedRoot(createIfMissing: false);

    final filesDirectory = Directory(p.join(backupDirectory.path, 'media'));
    await filesDirectory.create(recursive: true);
    await _requireRealDirectory(filesDirectory.path, 'Media backup directory');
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
        final destinationPath = p.join(filesDirectory.path, backupName);
        // Register the destination before copying so a failed/partial copy is
        // also removed by the failure cleanup below.
        createdFiles.add(destinationPath);
        await source.copy(destinationPath);
        entries.add({
          'mediaId': item.id,
          'backupFile': backupName,
          'fileName': item.fileName,
        });
      }

      final manifest = File(p.join(backupDirectory.path, manifestFileName));
      final manifestType = await FileSystemEntity.type(
        manifest.path,
        followLinks: false,
      );
      if (manifestType != FileSystemEntityType.notFound &&
          manifestType != FileSystemEntityType.file) {
        throw FileSystemException(
          'Media backup manifest must be a regular file.',
          manifest.path,
        );
      }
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
    Set<String>? expectedMediaIds,
    Future<void> Function(List<String> paths)? onBeforeCopy,
  }) async {
    await _requireRealDirectory(backupDirectory.path, 'Backup directory');
    final manifest = File(p.join(backupDirectory.path, manifestFileName));
    await _requireRegularFile(manifest.path, 'Media backup manifest');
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
    if (expectedMediaIds != null) {
      final manifestIds = validated.map((entry) => entry.id).toSet();
      if (manifestIds.length != expectedMediaIds.length ||
          !manifestIds.containsAll(expectedMediaIds)) {
        throw const FormatException(
          'Media manifest does not match database backup metadata.',
        );
      }
    }

    final backupFilesRoot = Directory(
      p.join(backupDirectory.path, 'media'),
    );
    await _requireRealDirectory(backupFilesRoot.path, 'Media backup directory');
    await _validateManagedRoot(createIfMissing: true);

    final backupRoot = p.normalize(p.absolute(backupFilesRoot.path));
    final sourcePaths = <String, String>{};
    final restored = <String, String>{};
    for (final entry in validated) {
      final sourcePath = p.normalize(
        p.absolute(p.join(backupRoot, entry.backupFile)),
      );
      if (!p.isWithin(backupRoot, sourcePath) ||
          p.dirname(sourcePath) != backupRoot) {
        throw const FormatException('Media backup path escapes its directory.');
      }
      await _requireRegularFile(sourcePath, 'Backed up media file');
      sourcePaths[entry.id] = sourcePath;
      restored[entry.id] = p.join(
        managedMediaDirectory.path,
        '${_uuid.v4()}${_safeExtension(sourcePath)}',
      );
    }

    // Persist cleanup intent before the first destination file is created.
    // The database restore clears these intents atomically with its commit.
    await onBeforeCopy?.call(restored.values.toList(growable: false));

    final createdPaths = <String>[];
    try {
      for (final entry in validated) {
        final destinationPath = restored[entry.id]!;
        // Register before copying: File.copy may fail after creating a partial
        // destination, which must not be left behind after a failed restore.
        createdPaths.add(destinationPath);
        await File(sourcePaths[entry.id]!).copy(destinationPath);
      }
    } catch (_) {
      for (final path in createdPaths) {
        if (await FileSystemEntity.type(path, followLinks: false) ==
            FileSystemEntityType.file) {
          await File(path).delete();
        }
      }
      rethrow;
    }
    return restored;
  }

  Future<void> _requireRealDirectory(String path, String label) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.directory) {
      throw FileSystemException('$label must be a real directory.', path);
    }
  }

  Future<void> _requireRegularFile(String path, String label) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      throw FileSystemException('$label must be a regular file.', path);
    }
  }

  /// Ensures the managed directory is a real directory, never a symlink.
  /// Media imports are stored as direct children, so nested paths are rejected.
  Future<void> _validateManagedRoot({required bool createIfMissing}) async {
    final root = p.normalize(p.absolute(managedMediaDirectory.path));
    var current = root;
    while (true) {
      final type = await FileSystemEntity.type(current, followLinks: false);
      if (type == FileSystemEntityType.link ||
          (type != FileSystemEntityType.directory &&
              type != FileSystemEntityType.notFound)) {
        throw FileSystemException(
          'Managed media path must not contain symbolic links or non-directories.',
          current,
        );
      }
      final parent = p.dirname(current);
      if (parent == current) break;
      current = parent;
    }
    if (await FileSystemEntity.type(root, followLinks: false) ==
            FileSystemEntityType.notFound &&
        createIfMissing) {
      await managedMediaDirectory.create(recursive: true);
      if (await FileSystemEntity.type(root, followLinks: false) !=
          FileSystemEntityType.directory) {
        throw FileSystemException(
          'Managed media root must be a real directory.',
          root,
        );
      }
    }
  }

  String _safeExtension(String path) {
    final extension = p.extension(path).toLowerCase();
    return RegExp(r'^\\.[a-z0-9]{1,10}$').hasMatch(extension)
        ? extension
        : '';
  }
}
