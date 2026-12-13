import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app/wasel_app.dart';
import 'core/database/wasel_database.dart';
import 'core/settings/app_settings_controller.dart';
import 'features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'features/contacts/data/repositories/sqlite_contact_tag_repository.dart';
import 'features/contacts/presentation/controllers/contact_tags_controller.dart';
import 'features/contacts/presentation/controllers/contacts_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = WaselDatabase();
  await database.database;
  final contactsRepository = SqliteContactRepository(database);
  final tagsRepository = SqliteContactTagRepository(database);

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
      ],
      child: const WaselApp(),
    ),
  );
}
