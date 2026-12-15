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
        version: 7,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createContactsSchema(db);
          await _createTagSchema(db);
          await _createMediaSchema(db);
          await _createTimelineSchema(db);
          await _createNotesSchema(db);
          await _createCallRecordsSchema(db);
          await _createPendingMediaDeletionsSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createTagSchema(db);
          if (oldVersion < 3) await _createMediaSchema(db);
          if (oldVersion < 4) await _createTimelineSchema(db);
          if (oldVersion < 5) await _createNotesSchema(db);
          if (oldVersion < 6) await _createCallRecordsSchema(db);
          if (oldVersion < 7) await _createPendingMediaDeletionsSchema(db);
        },
      ),
    );
    _database = opened;
    return opened;
  }

  Future<void> _createContactsSchema(DatabaseExecutor db) async {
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
  }

  Future<void> _createTagSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE contact_tags (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        color_value INTEGER,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE contact_tag_assignments (
        contact_id TEXT NOT NULL,
        tag_id TEXT NOT NULL,
        assigned_at TEXT NOT NULL,
        PRIMARY KEY (contact_id, tag_id),
        FOREIGN KEY(contact_id) REFERENCES contacts(id) ON DELETE CASCADE,
        FOREIGN KEY(tag_id) REFERENCES contact_tags(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_tag_assignments_tag ON contact_tag_assignments(tag_id)',
    );
  }

  Future<void> _createMediaSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE contact_media (
        id TEXT PRIMARY KEY NOT NULL,
        contact_id TEXT NOT NULL,
        storage_path TEXT NOT NULL UNIQUE,
        file_name TEXT NOT NULL,
        media_type TEXT NOT NULL,
        mime_type TEXT,
        size_bytes INTEGER,
        note TEXT,
        latitude REAL,
        longitude REAL,
        captured_at TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY(contact_id) REFERENCES contacts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_contact_media_contact ON contact_media(contact_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_contact_media_type ON contact_media(contact_id, media_type)',
    );
  }

  Future<void> _createTimelineSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE timeline_entries (
        id TEXT PRIMARY KEY NOT NULL,
        contact_id TEXT NOT NULL,
        event_type TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT,
        occurred_at TEXT NOT NULL,
        related_entity_id TEXT,
        metadata_json TEXT,
        FOREIGN KEY(contact_id) REFERENCES contacts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_timeline_contact_date ON timeline_entries(contact_id, occurred_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_timeline_type_date ON timeline_entries(event_type, occurred_at DESC)',
    );
  }

  Future<void> _createNotesSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE contact_notes (
        id TEXT PRIMARY KEY NOT NULL,
        contact_id TEXT NOT NULL,
        body TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY(contact_id) REFERENCES contacts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_contact_notes_contact_updated ON contact_notes(contact_id, updated_at DESC)',
    );
  }

  Future<void> _createCallRecordsSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE call_records (
        id TEXT PRIMARY KEY NOT NULL,
        contact_id TEXT NOT NULL,
        started_at TEXT NOT NULL,
        direction TEXT NOT NULL,
        duration_seconds INTEGER NOT NULL DEFAULT 0,
        phone_number TEXT,
        note TEXT,
        FOREIGN KEY(contact_id) REFERENCES contacts(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_call_records_contact_date ON call_records(contact_id, started_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_call_records_direction_date ON call_records(contact_id, direction, started_at DESC)',
    );
  }

  Future<void> _createPendingMediaDeletionsSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE pending_media_deletions (
        id TEXT PRIMARY KEY NOT NULL,
        storage_path TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_pending_media_deletions_created ON pending_media_deletions(created_at)',
    );
  }

  Future<void> close() async {
    final current = _database;
    _database = null;
    await current?.close();
  }
}
