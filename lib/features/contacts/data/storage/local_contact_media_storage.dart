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
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('Media source does not exist.', sourcePath);
    }

    final extension = p.extension(source.path).toLowerCase();
    final safeExtension = RegExp(r'^\.[a-z0-9]{1,10}$').hasMatch(extension)
        ? extension
        : '';
    await rootDirectory.create(recursive: true);

    final destination = File(
      p.join(rootDirectory.path, '${_uuid.v4()}$safeExtension'),
    );
    await source.copy(destination.path);
    return destination.path;
  }

  Future<void> deleteFile(String storagePath) async {
    final root = p.normalize(p.absolute(rootDirectory.path));
    final target = p.normalize(p.absolute(storagePath));
    if (p.equals(root, target) || !p.isWithin(root, target)) {
      throw ArgumentError.value(
        storagePath,
        'storagePath',
        'The file must be inside the managed media directory.',
      );
    }

    final file = File(target);
    if (await file.exists()) await file.delete();
  }
}
