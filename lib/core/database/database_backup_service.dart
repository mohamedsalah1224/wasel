import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'wasel_database.dart';

/// Creates and restores versioned JSON backups of WASEL's local database.
///
/// The payload contains database rows only; files referenced by media records
/// must be backed up separately by the media-storage layer.
class DatabaseBackupService {
  DatabaseBackupService(this._database);

  final WaselDatabase _database;

  static const int formatVersion = 1;
  static const int databaseVersion = 6;

  static const List<String> _tablesInInsertOrder = [
    'contacts',
    'contact_phone_numbers',
    'contact_tags',
    'contact_tag_assignments',
    'contact_media',
    'timeline_entries',
    'contact_notes',
    'call_records',
  ];

  static const List<String> _tablesInDeleteOrder = [
    'call_records',
    'contact_notes',
    'timeline_entries',
    'contact_media',
    'contact_tag_assignments',
    'contact_phone_numbers',
    'contact_tags',
    'contacts',
  ];

  Future<String> createBackup() async {
    final db = await _database.database;
    // Read every table from one SQLite snapshot. Without a read transaction,
    // writes between table queries could produce a backup with mismatched
    // parent/child rows or media metadata from different points in time.
    return db.transaction((txn) async {
      final tables = <String, List<Map<String, Object?>>>{};
      for (final table in _tablesInInsertOrder) {
        tables[table] = await txn.query(table);
      }

      return jsonEncode({
        'formatVersion': formatVersion,
        'databaseVersion': databaseVersion,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'tables': tables,
      });
    });
  }

  /// Validates the complete payload before changing the current database.
  /// All deletes and inserts then run in one SQLite transaction.
  /// Persists cleanup intent before restored media bytes are copied. If the
  /// process stops mid-restore, startup cleanup can remove these paths.
  Future<void> queuePendingMediaDeletions(Iterable<String> storagePaths) async {
    final paths = storagePaths.toSet();
    if (paths.isEmpty) return;
    final db = await _database.database;
    final createdAt = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      for (final path in paths) {
        await txn.insert('pending_media_deletions', {
          'id': const Uuid().v4(),
          'storage_path': path,
          'created_at': createdAt,
        });
      }
    });
  }

  Future<void> restoreBackup(
    String source, {
    Iterable<String> completePendingMediaDeletions = const [],
  }) async {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }
    if (decoded['formatVersion'] != formatVersion ||
        decoded['databaseVersion'] != databaseVersion) {
      throw const FormatException('Unsupported backup version.');
    }
    final rawTables = decoded['tables'];
    if (rawTables is! Map<String, dynamic>) {
      throw const FormatException('Backup tables are missing.');
    }
    if (rawTables.length != _tablesInInsertOrder.length ||
        !_tablesInInsertOrder.every(rawTables.containsKey)) {
      throw const FormatException('Backup table set does not match this app version.');
    }

    final db = await _database.database;
    final rowsByTable = <String, List<Map<String, Object?>>>{};
    for (final table in _tablesInInsertOrder) {
      final rawRows = rawTables[table];
      if (rawRows is! List) {
        throw FormatException('Invalid rows for table: $table');
      }
      final info = await db.rawQuery('PRAGMA table_info($table)');
      final columns = info.map((column) => column['name'] as String).toSet();
      final rows = <Map<String, Object?>>[];
      for (final rawRow in rawRows) {
        if (rawRow is! Map) {
          throw FormatException('Invalid row in table: $table');
        }
        final row = <String, Object?>{};
        for (final entry in rawRow.entries) {
          if (entry.key is! String || !columns.contains(entry.key)) {
            throw FormatException('Unknown column in table: $table');
          }
          row[entry.key as String] = entry.value;
        }
        rows.add(row);
      }
      rowsByTable[table] = rows;
    }

    await db.transaction((txn) async {
      for (final table in _tablesInDeleteOrder) {
        await txn.delete(table);
      }
      for (final table in _tablesInInsertOrder) {
        for (final row in rowsByTable[table]!) {
          await txn.insert(table, row);
        }
      }
      // Clearing restore-cleanup intents in the same transaction as metadata
      // commit prevents startup cleanup from deleting media now referenced by
      // the restored database.
      for (final path in completePendingMediaDeletions.toSet()) {
        await txn.delete(
          'pending_media_deletions',
          where: 'storage_path = ?',
          whereArgs: [path],
        );
      }
    });
  }
}
