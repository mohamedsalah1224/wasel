import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wasel/core/settings/app_settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('uses Arabic and dark mode as first-run defaults', () async {
    final settings = await AppSettingsController.load();

    expect(settings.locale, const Locale('ar'));
    expect(settings.themeMode, ThemeMode.dark);
  });

  test('persists locale and theme mode across controller instances', () async {
    final first = await AppSettingsController.load();
    await Future.wait([
      first.setLocale(const Locale('en')),
      first.setThemeMode(ThemeMode.light),
    ]);

    final second = await AppSettingsController.load();

    expect(second.locale, const Locale('en'));
    expect(second.themeMode, ThemeMode.light);
  });

  test('persists the latest value when settings change rapidly', () async {
    final settings = await AppSettingsController.load();

    await Future.wait([
      settings.setLocale(const Locale('en')),
      settings.setLocale(const Locale('ar')),
      settings.setLocale(const Locale('en')),
      settings.setThemeMode(ThemeMode.light),
      settings.setThemeMode(ThemeMode.system),
      settings.setThemeMode(ThemeMode.light),
    ]);

    final reloaded = await AppSettingsController.load();
    expect(reloaded.locale, const Locale('en'));
    expect(reloaded.themeMode, ThemeMode.light);
  });

  test('ignores unsupported locales without changing saved settings', () async {
    final settings = await AppSettingsController.load();
    await settings.setLocale(const Locale('fr'));

    expect(settings.locale, const Locale('ar'));
    expect(
      (await SharedPreferences.getInstance()).getString('settings.locale'),
      isNull,
    );
  });
}
