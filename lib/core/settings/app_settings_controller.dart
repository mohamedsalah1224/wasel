import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettingsController extends ChangeNotifier {
  AppSettingsController._(this._preferences)
      : _locale = _readLocale(_preferences),
        _themeMode = _readThemeMode(_preferences);

  static const _localeKey = 'settings.locale';
  static const _themeModeKey = 'settings.theme_mode';

  final SharedPreferences _preferences;
  Locale _locale;
  ThemeMode _themeMode;
  Future<void> _pendingWrites = Future<void>.value();

  /// Loads saved preferences before the application is displayed.
  static Future<AppSettingsController> load() async {
    final preferences = await SharedPreferences.getInstance();
    return AppSettingsController._(preferences);
  }

  Locale get locale => _locale;
  ThemeMode get themeMode => _themeMode;

  bool get isArabic => _locale.languageCode == 'ar';

  static Locale _readLocale(SharedPreferences preferences) {
    return preferences.getString(_localeKey) == 'en'
        ? const Locale('en')
        : const Locale('ar');
  }

  static ThemeMode _readThemeMode(SharedPreferences preferences) {
    switch (preferences.getString(_themeModeKey)) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      case 'dark':
      default:
        return ThemeMode.dark;
    }
  }

  Future<void> setLocale(Locale locale) async {
    if (locale == _locale) return;
    if (locale.languageCode != 'ar' && locale.languageCode != 'en') {
      return;
    }
    _locale = Locale(locale.languageCode);
    notifyListeners();
    await _queuePreferenceWrite(_localeKey, _locale.languageCode);
  }

  Future<void> toggleLocale() {
    return setLocale(isArabic ? const Locale('en') : const Locale('ar'));
  }

  Future<void> setThemeMode(ThemeMode themeMode) async {
    if (themeMode == _themeMode) return;
    _themeMode = themeMode;
    notifyListeners();
    await _queuePreferenceWrite(_themeModeKey, themeMode.name);
  }

  Future<void> toggleThemeMode() {
    return setThemeMode(
      _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
    );
  }

  Future<void> _queuePreferenceWrite(String key, String value) {
    final write = _pendingWrites.then((_) async {
      await _preferences.setString(key, value);
    });
    _pendingWrites = write;
    return write;
  }
}
