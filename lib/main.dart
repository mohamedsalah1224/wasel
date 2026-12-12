import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app/wasel_app.dart';
import 'core/settings/app_settings_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(
    ChangeNotifierProvider(
      create: (_) => AppSettingsController(),
      child: const WaselApp(),
    ),
  );
}
