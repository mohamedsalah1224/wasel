import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  static AppLocalizations of(BuildContext context) {
    final value = Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    );
    assert(value != null, 'AppLocalizations is not available in this context.');
    return value!;
  }

  bool get isArabic => locale.languageCode == 'ar';

  String get appName => 'WASEL';
  String get welcome => isArabic ? 'كل ملفاتك في مكان واحد' : 'Everything in one place';
  String get dashboard => isArabic ? 'الرئيسية' : 'Home';
  String get contacts => isArabic ? 'الأشخاص' : 'People';
  String get archive => isArabic ? 'الأرشيف' : 'Archive';
  String get settings => isArabic ? 'الإعدادات' : 'Settings';
  String get searchHint => isArabic ? 'ابحث عن شخص أو ملف...' : 'Search people or files...';
  String get profilesTitle => isArabic ? 'ملفات الأشخاص' : 'People profiles';
  String get profilesSubtitle => isArabic
      ? 'احتفظ بالمكالمات والوسائط والمستندات مرتبطة بكل شخص.'
      : 'Keep calls, media and documents organized by person.';
  String get recentActivity => isArabic ? 'النشاط الأخير' : 'Recent activity';
  String get emptyActivity => isArabic ? 'سيظهر نشاطك هنا عند إضافة بياناتك.' : 'Your activity will appear here as you add data.';
  String get addPerson => isArabic ? 'إضافة شخص' : 'Add person';
  String get language => isArabic ? 'English' : 'العربية';
  String get appearance => isArabic ? 'المظهر' : 'Appearance';
  String get darkMode => isArabic ? 'الوضع الداكن' : 'Dark mode';
  String get lightMode => isArabic ? 'الوضع الفاتح' : 'Light mode';
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.supportedLocales.any(
        (supported) => supported.languageCode == locale.languageCode,
      );

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture<AppLocalizations>(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
