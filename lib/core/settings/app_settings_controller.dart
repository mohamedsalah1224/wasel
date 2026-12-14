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

  void setLocale(Locale locale) {
    if (locale == _locale) return;
    if (locale.languageCode != 'ar' && locale.languageCode != 'en') {
      return;
    }
    _locale = Locale(locale.languageCode);
    unawaited(_preferences.setString(_localeKey, _locale.languageCode));
    notifyListeners();
  }

  void toggleLocale() {
    setLocale(isArabic ? const Locale('en') : const Locale('ar'));
  }

  void setThemeMode(ThemeMode themeMode) {
    if (themeMode == _themeMode) return;
    _themeMode = themeMode;
    unawaited(_preferences.setString(_themeModeKey, themeMode.name));
    notifyListeners();
  }

  void toggleThemeMode() {
    setThemeMode(
      _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
    );
  }
}
