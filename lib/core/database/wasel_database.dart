import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Owns the local SQLite connection and versioned schema migrations.
class WaselDatabase {
  WaselDatabase({DatabaseFactory? factory, this.databasePath}) : _factory = factory;

  final DatabaseFactory? _factory;
  final String? databasePath;
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null) return existing;

    final factory = _factory ?? databaseFactory;
    final path = databasePath ?? p.join(await getDatabasesPath(), 'wasel.db');
    final opened = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE contacts (
              id TEXT PRIMARY KEY NOT NULL,
              display_name TEXT NOT NULL,
              notes TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              is_archived INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE contact_phone_numbers (
              id TEXT PRIMARY KEY NOT NULL,
              contact_id TEXT NOT NULL,
              value TEXT NOT NULL,
              normalized_value TEXT NOT NULL,
              label TEXT NOT NULL,
              is_primary INTEGER NOT NULL DEFAULT 0,
              FOREIGN KEY(contact_id) REFERENCES contacts(id) ON DELETE CASCADE
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_contacts_display_name ON contacts(display_name COLLATE NOCASE)',
          );
          await db.execute(
            'CREATE INDEX idx_phones_contact_id ON contact_phone_numbers(contact_id)',
          );
          await db.execute(
            'CREATE INDEX idx_phones_normalized ON contact_phone_numbers(normalized_value)',
          );
        },
      ),
    );
    _database = opened;
    return opened;
  }

  Future<void> close() async {
    final current = _database;
    _database = null;
    await current?.close();
  }
}
