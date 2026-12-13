import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app/wasel_app.dart';
import 'core/database/wasel_database.dart';
import 'core/settings/app_settings_controller.dart';
import 'features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'features/contacts/data/repositories/sqlite_contact_tag_repository.dart';
import 'features/contacts/data/repositories/sqlite_contact_media_repository.dart';
import 'features/timeline/data/repositories/sqlite_timeline_repository.dart';
import 'features/timeline/domain/repositories/timeline_repository.dart';
import 'features/notes/data/repositories/sqlite_contact_note_repository.dart';
import 'features/notes/domain/repositories/contact_note_repository.dart';
import 'features/contacts/presentation/controllers/contact_tags_controller.dart';
import 'features/contacts/presentation/controllers/contacts_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = WaselDatabase();
  await database.database;
  final contactsRepository = SqliteContactRepository(database);
  final tagsRepository = SqliteContactTagRepository(database);
  final mediaRepository = SqliteContactMediaRepository(database);
  final timelineRepository = SqliteTimelineRepository(database);
  final noteRepository = SqliteContactNoteRepository(database);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppSettingsController()),
        ChangeNotifierProvider(
          create: (_) => ContactsController(contactsRepository),
        ),
        ChangeNotifierProvider(
          create: (_) => ContactTagsController(tagsRepository),
        ),
        Provider.value(value: mediaRepository),
        Provider<TimelineRepository>.value(value: timelineRepository),
        Provider<ContactNoteRepository>.value(value: noteRepository),
      ],
      child: const WaselApp(),
    ),
  );
}
