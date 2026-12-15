import '../repositories/sqlite_contact_media_repository.dart';
import 'local_contact_media_storage.dart';

/// Retries file deletions that were durably queued before metadata removal.
class PendingMediaDeletionRecoveryService {
  PendingMediaDeletionRecoveryService({
    required SqliteContactMediaRepository repository,
    required LocalContactMediaStorage storage,
  })  : _repository = repository,
        _storage = storage;

  final SqliteContactMediaRepository _repository;
  final LocalContactMediaStorage _storage;

  Future<void> retry() async {
    final pending = await _repository.getPendingDeletions();
    for (final item in pending) {
      try {
        await _storage.deleteFile(item['storage_path']! as String);
        await _repository.completePendingDeletion(item['id']! as String);
      } catch (_) {
        // Preserve failed work for the next app launch or retry.
      }
    }
  }
}
