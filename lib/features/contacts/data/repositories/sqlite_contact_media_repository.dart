import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../timeline/domain/entities/timeline_entry.dart';
import '../../../../core/database/wasel_database.dart';
import '../../domain/entities/contact_media.dart';
import '../../domain/repositories/contact_media_repository.dart';

/// Persists attachment metadata; file bytes remain in app-managed storage.
class SqliteContactMediaRepository implements ContactMediaRepository {
  SqliteContactMediaRepository(this._database);

  final WaselDatabase _database;
  final _uuid = const Uuid();

  @override
  Future<void> addMedia(ContactMedia media) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert('contact_media', _toRow(media));
      await txn.insert('timeline_entries', {
        'id': 'media-event-${media.id}',
        'contact_id': media.contactId,
        'event_type': TimelineEventType.mediaAdded.name,
        'title': 'Attachment added',
        'description': media.fileName,
        'occurred_at': media.createdAt.toUtc().toIso8601String(),
        'related_entity_id': media.id,
        'metadata_json': null,
      });
    });
  }

  @override
  Future<ContactMedia?> getMediaById(String mediaId) async {
    final db = await _database.database;
    final rows = await db.query(
      'contact_media',
      where: 'id = ?',
      whereArgs: [mediaId],
      limit: 1,
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<List<ContactMedia>> getMediaForContact(
    String contactId, {
    ContactMediaType? mediaType,
  }) async {
    final db = await _database.database;
    final rows = await db.query(
      'contact_media',
      where: mediaType == null
          ? 'contact_id = ?'
          : 'contact_id = ? AND media_type = ?',
      whereArgs: mediaType == null
          ? [contactId]
          : [contactId, mediaType.name],
      orderBy: 'created_at DESC, rowid DESC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> updateMediaNote(String mediaId, String? note) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final changed = await txn.update(
        'contact_media',
        {'note': note},
        where: 'id = ?',
        whereArgs: [mediaId],
      );
      if (changed == 0) throw StateError('Media $mediaId does not exist.');
      await txn.update(
        'timeline_entries',
        {'description': note},
        where: 'related_entity_id = ? AND event_type = ?',
        whereArgs: [mediaId, TimelineEventType.mediaAdded.name],
      );
    });
  }

  /// Atomically removes media metadata and records its file for durable cleanup.
  Future<void> deleteMediaAndQueue(String mediaId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'contact_media',
        columns: ['storage_path'],
        where: 'id = ?',
        whereArgs: [mediaId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      await _enqueueDeletion(txn, rows.single['storage_path']! as String);
      await txn.delete('contact_media', where: 'id = ?', whereArgs: [mediaId]);
      await txn.delete(
        'timeline_entries',
        where: 'related_entity_id = ? AND event_type = ?',
        whereArgs: [mediaId, TimelineEventType.mediaAdded.name],
      );
    });
  }

  /// Queues every attachment before the contact cascade removes its metadata.
  Future<void> deleteContactAndQueue(String contactId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'contact_media',
        columns: ['storage_path'],
        where: 'contact_id = ?',
        whereArgs: [contactId],
      );
      for (final row in rows) {
        await _enqueueDeletion(txn, row['storage_path']! as String);
      }
      await txn.delete('contacts', where: 'id = ?', whereArgs: [contactId]);
    });
  }

  Future<List<Map<String, Object?>>> getPendingDeletions() async {
    final db = await _database.database;
    return db.query('pending_media_deletions', orderBy: 'created_at ASC');
  }

  Future<void> completePendingDeletion(String id) async {
    final db = await _database.database;
    await db.delete('pending_media_deletions', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> _enqueueDeletion(Transaction txn, String storagePath) async {
    await txn.insert('pending_media_deletions', {
      'id': _uuid.v4(),
      'storage_path': storagePath,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  @override
  Future<void> deleteMedia(String mediaId) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('contact_media', where: 'id = ?', whereArgs: [mediaId]);
      await txn.delete(
        'timeline_entries',
        where: 'related_entity_id = ? AND event_type = ?',
        whereArgs: [mediaId, TimelineEventType.mediaAdded.name],
      );
    });
  }

  ContactMedia _fromRow(Map<String, Object?> row) => ContactMedia(
        id: row['id']! as String,
        contactId: row['contact_id']! as String,
        storagePath: row['storage_path']! as String,
        fileName: row['file_name']! as String,
        mediaType: ContactMediaType.values.firstWhere(
          (type) => type.name == row['media_type'],
          orElse: () => ContactMediaType.document,
        ),
        mimeType: row['mime_type'] as String?,
        sizeBytes: row['size_bytes'] as int?,
        note: row['note'] as String?,
        latitude: (row['latitude'] as num?)?.toDouble(),
        longitude: (row['longitude'] as num?)?.toDouble(),
        capturedAt: row['captured_at'] == null
            ? null
            : DateTime.parse(row['captured_at']! as String).toUtc(),
        createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
      );

  Map<String, Object?> _toRow(ContactMedia media) => {
        'id': media.id,
        'contact_id': media.contactId,
        'storage_path': media.storagePath,
        'file_name': media.fileName,
        'media_type': media.mediaType.name,
        'mime_type': media.mimeType,
        'size_bytes': media.sizeBytes,
        'note': media.note,
        'latitude': media.latitude,
        'longitude': media.longitude,
        'captured_at': media.capturedAt?.toUtc().toIso8601String(),
        'created_at': media.createdAt.toUtc().toIso8601String(),
      };
}
