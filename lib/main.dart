import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'app/wasel_app.dart';
import 'core/database/wasel_database.dart';
import 'core/settings/app_settings_controller.dart';
import 'features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'features/contacts/data/repositories/sqlite_contact_tag_repository.dart';
import 'features/contacts/data/repositories/sqlite_contact_media_repository.dart';
import 'features/contacts/data/storage/local_contact_media_storage.dart';
import 'features/timeline/data/repositories/sqlite_timeline_repository.dart';
import 'features/timeline/domain/repositories/timeline_repository.dart';
import 'features/call_records/data/repositories/sqlite_call_record_repository.dart';
import 'features/call_records/domain/repositories/call_record_repository.dart';
import 'features/notes/data/repositories/sqlite_contact_note_repository.dart';
import 'features/notes/domain/repositories/contact_note_repository.dart';
import 'features/contacts/presentation/controllers/contact_tags_controller.dart';
import 'features/contacts/presentation/controllers/contacts_controller.dart';

Future<void> _retryPendingMediaDeletions(
  SqliteContactMediaRepository repository,
  LocalContactMediaStorage storage,
) async {
  final pending = await repository.getPendingDeletions();
  for (final item in pending) {
    try {
      await storage.deleteFile(item['storage_path']! as String);
      await repository.completePendingDeletion(item['id']! as String);
    } catch (_) {
      // Keep the durable queue entry for the next app launch or retry.
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settingsController = await AppSettingsController.load();
  final database = WaselDatabase();
  await database.database;
  final contactsRepository = SqliteContactRepository(database);
  final tagsRepository = SqliteContactTagRepository(database);
  final mediaRepository = SqliteContactMediaRepository(database);
  final appDocuments = await getApplicationDocumentsDirectory();
  // Resolve platform aliases (for example, iOS /var paths) before the
  // managed-media validator checks every ancestor for symbolic links.
  final canonicalAppDocumentsPath = await appDocuments.resolveSymbolicLinks();
  final mediaStorage = LocalContactMediaStorage(
    rootDirectory: Directory(p.join(canonicalAppDocumentsPath, 'wasel_media')),
  );
  // Retry durable media deletions left by an interrupted or failed operation.
  unawaited(_retryPendingMediaDeletions(mediaRepository, mediaStorage).catchError((_) {}));
  final timelineRepository = SqliteTimelineRepository(database);
  final callRecordRepository = SqliteCallRecordRepository(database);
  final noteRepository = SqliteContactNoteRepository(database);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settingsController),
        Provider<WaselDatabase>.value(value: database),
        ChangeNotifierProvider(
          create: (_) => ContactsController(
            contactsRepository,
            mediaRepository: mediaRepository,
            mediaStorage: mediaStorage,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => ContactTagsController(tagsRepository),
        ),
        Provider.value(value: mediaRepository),
        Provider<TimelineRepository>.value(value: timelineRepository),
        Provider<CallRecordRepository>.value(value: callRecordRepository),
        Provider<ContactNoteRepository>.value(value: noteRepository),
      ],
      child: const WaselApp(),
    ),
  );
}
