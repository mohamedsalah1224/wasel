import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Copies imported media into an app-owned directory using generated filenames.
///
/// The caller is responsible for choosing an app-private directory. This class
/// never trusts a user-provided filename as a destination path.
class LocalContactMediaStorage {
  LocalContactMediaStorage({
    required this.rootDirectory,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final Directory rootDirectory;
  final Uuid _uuid;

  Future<String> importFile(String sourcePath) async {
    final sourceType = await FileSystemEntity.type(
      sourcePath,
      followLinks: false,
    );
    if (sourceType != FileSystemEntityType.file) {
      throw FileSystemException(
        'Media source must be a regular file.',
        sourcePath,
      );
    }

    final source = File(sourcePath);
    final extension = p.extension(source.path).toLowerCase();
    final safeExtension = RegExp(r'^\.[a-z0-9]{1,10}$').hasMatch(extension)
        ? extension
        : '';
    await rootDirectory.create(recursive: true);
    await _validateRoot();

    final destination = File(
      p.join(rootDirectory.path, '${_uuid.v4()}$safeExtension'),
    );
    await source.copy(destination.path);
    return destination.path;
  }

  Future<void> deleteFile(String storagePath) async {
    await _validateRoot();

    final root = p.normalize(p.absolute(rootDirectory.path));
    final target = p.normalize(p.absolute(storagePath));
    if (p.equals(root, target) || !p.isWithin(root, target)) {
      throw ArgumentError.value(
        storagePath,
        'storagePath',
        'The file must be inside the managed media directory.',
      );
    }

    // Reject symlinks in every path segment. Checking only the final path
    // would still allow a symlinked parent directory to escape the managed
    // root while passing a lexical isWithin check.
    var current = root;
    final relative = p.relative(target, from: root);
    final segments = p.split(relative);
    for (var index = 0; index < segments.length; index++) {
      current = p.join(current, segments[index]);
      final type = await FileSystemEntity.type(
        current,
        followLinks: false,
      );
      if (type == FileSystemEntityType.link) {
        throw ArgumentError.value(
          storagePath,
          'storagePath',
          'Symbolic links are not allowed in managed media paths.',
        );
      }
      if (index < segments.length - 1 &&
          type != FileSystemEntityType.directory) {
        throw ArgumentError.value(
          storagePath,
          'storagePath',
          'Parent path must be a managed directory.',
        );
      }
      if (index == segments.length - 1 &&
          type != FileSystemEntityType.notFound &&
          type != FileSystemEntityType.file) {
        throw ArgumentError.value(
          storagePath,
          'storagePath',
          'Only regular files can be deleted from managed media storage.',
        );
      }
    }

    final file = File(target);
    if (await file.exists()) await file.delete();
  }

  Future<void> _validateRoot() async {
    final rootPath = p.normalize(p.absolute(rootDirectory.path));
    final type = await FileSystemEntity.type(
      rootPath,
      followLinks: false,
    );
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.directory &&
            type != FileSystemEntityType.notFound)) {
      throw FileSystemException(
        'Managed media root must be a real directory.',
        rootPath,
      );
    }
  }
}
).hasMatch(extension)
        ? extension
        : '';
    await rootDirectory.create(recursive: true);
    await _validateRoot();

    final destination = File(
      p.join(rootDirectory.path, '${_uuid.v4()}$safeExtension'),
    );
    await source.copy(destination.path);
    return destination.path;
  }

  Future<void> deleteFile(String storagePath) async {
    await _validateRoot();

    final root = p.normalize(p.absolute(rootDirectory.path));
    final target = p.normalize(p.absolute(storagePath));
    if (p.equals(root, target) || !p.isWithin(root, target)) {
      throw ArgumentError.value(
        storagePath,
        'storagePath',
        'The file must be inside the managed media directory.',
      );
    }

    // Reject symlinks in every path segment. Checking only the final path
    // would still allow a symlinked parent directory to escape the managed
    // root while passing a lexical isWithin check.
    var current = root;
    final relative = p.relative(target, from: root);
    final segments = p.split(relative);
    for (var index = 0; index < segments.length; index++) {
      current = p.join(current, segments[index]);
      final type = await FileSystemEntity.type(
        current,
        followLinks: false,
      );
      if (type == FileSystemEntityType.link) {
        throw ArgumentError.value(
          storagePath,
          'storagePath',
          'Symbolic links are not allowed in managed media paths.',
        );
      }
      if (index < segments.length - 1 &&
          type != FileSystemEntityType.directory) {
        throw ArgumentError.value(
          storagePath,
          'storagePath',
          'Parent path must be a managed directory.',
        );
      }
      if (index == segments.length - 1 &&
          type != FileSystemEntityType.notFound &&
          type != FileSystemEntityType.file) {
        throw ArgumentError.value(
          storagePath,
          'storagePath',
          'Only regular files can be deleted from managed media storage.',
        );
      }
    }

    final file = File(target);
    if (await file.exists()) await file.delete();
  }

  Future<void> _validateRoot() async {
    final rootPath = p.normalize(p.absolute(rootDirectory.path));
    final type = await FileSystemEntity.type(
      rootPath,
      followLinks: false,
    );
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.directory &&
            type != FileSystemEntityType.notFound)) {
      throw FileSystemException(
        'Managed media root must be a real directory.',
        rootPath,
      );
    }
  }
}
