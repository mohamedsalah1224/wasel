import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wasel/app/wasel_app.dart';
import 'package:wasel/core/database/wasel_database.dart';
import 'package:wasel/core/settings/app_settings_controller.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_repository.dart';
import 'package:wasel/features/contacts/data/repositories/sqlite_contact_tag_repository.dart';
import 'package:wasel/features/contacts/presentation/controllers/contacts_controller.dart';
import 'package:wasel/features/contacts/presentation/controllers/contact_tags_controller.dart';

void main() {
  late WaselDatabase database;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    database = WaselDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
  });

  tearDown(() => database.close());

  testWidgets('WASEL contacts screen renders in Arabic by default', (tester) async {
    final repository = SqliteContactRepository(database);
    final tagRepository = SqliteContactTagRepository(database);
    final settings = await AppSettingsController.load();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider(
            create: (_) => ContactsController(repository),
          ),
          ChangeNotifierProvider(
            create: (_) => ContactTagsController(tagRepository),
          ),
        ],
        child: const WaselApp(),
      ),
    );
    // The app may contain repeating animations; advance frames without waiting
    // for every ticker to become idle.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('الأشخاص'), findsOneWidget);
    expect(find.text('إضافة شخص'), findsOneWidget);
  });
}
