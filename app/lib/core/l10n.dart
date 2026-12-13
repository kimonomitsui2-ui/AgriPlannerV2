import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Starter UI localization (en/fil/ceb).
///
/// Plain dictionary lookup (no codegen) so the app never throws when a key is
/// missing — untranslated strings fall back to English. Add keys here and call
/// [tr] from any screen.
class L10n {
  L10n._();

  static const Locale en = Locale('en');
  static const Locale fil = Locale('fil');
  static const Locale ceb = Locale('ceb');
  static const List<Locale> supported = [en, fil, ceb];
  static const String appName = 'Agri Planner';

  static const Map<String, Map<String, String>> _labels = {
    'en': {'en': 'English', 'fil': 'Filipino', 'ceb': 'Cebuano'},
    'fil': {'en': 'English', 'fil': 'Filipino', 'ceb': 'Cebuano'},
    'ceb': {'en': 'English', 'fil': 'Filipino', 'ceb': 'Cebuano'},
  };

  /// English is the fallback source-of-truth.
  static const Map<String, String> _en = {
    'appName': 'Agri Planner',
    'navHome': 'Home',
    'navLivestock': 'Livestock',
    'navBreeding': 'Breeding',
    'navMore': 'More',
    'navSales': 'Sales',
    'settings': 'Settings',
    'language': 'Language',
    'server': 'Server address',
    'farmLocation': 'Farm location',
    'remindersTitle': 'Reminders & notifications',
    'enableReminders': 'Enable reminders',
    'dailyCheckin': 'Daily check-in time',
    'sendTestReminder': 'Send a test reminder',
    'account': 'Account',
    'signOut': 'Sign out',
    'save': 'Save',
  };

  /// MaterialApp localization delegates. The bundled Global* delegates only
  /// know [en]/[fil]; [ceb] gets an English-UI fallback while our dictionary
  /// still translates the starter keys.
  static const List<LocalizationsDelegate<dynamic>> delegates = [
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    _CebMaterialDelegate(),
    _CebCupertinoDelegate(),
    _CebWidgetsDelegate(),
  ];

  static const Map<String, Map<String, String>> _dicts = {
    'fil': {
      'navHome': 'Tahanan',
      'navLivestock': 'Hayupan',
      'navBreeding': 'Pagpaparami',
      'navMore': 'Iba pa',
      'navSales': 'Benta',
      'settings': 'Mga Setting',
      'language': 'Wika',
      'server': 'Address ng server',
      'farmLocation': 'Lokasyon ng bukid',
      'remindersTitle': 'Mga paalala at abiso',
      'enableReminders': 'I-enable ang mga paalala',
      'dailyCheckin': 'Oras ng pang-araw-araw na check-in',
      'sendTestReminder': 'Magpadala ng test reminder',
      'account': 'Account',
      'signOut': 'Mag-sign out',
      'save': 'I-save',
    },
    'ceb': {
      'navHome': 'Panimalay',
      'navLivestock': 'Hayop',
      'navBreeding': 'Pagpasanay',
      'navMore': 'Uban pa',
      'navSales': 'Pamaligya',
      'settings': 'Settings',
      'language': 'Pinulongan',
      'server': 'Address sa server',
      'farmLocation': 'Lokasyon sa umahan',
      'remindersTitle': 'Mga pahinumdom ug abiso',
      'enableReminders': 'I-enable ang mga pahinumdom',
      'dailyCheckin': 'Oras sa kada adlaw nga check-in',
      'sendTestReminder': 'Ipadala ang test reminder',
      'account': 'Account',
      'signOut': 'Sign out',
      'save': 'I-save',
    },
  };

  static String labelFor(Locale l) {
    final code = l.languageCode;
    return _labels[code]?[code] ?? l.languageCode.toUpperCase();
  }

  /// Looks up [key] in the active locale, falling back to English text.
  static String tr(BuildContext context, String key) {
    final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'en';
    final dict = _dicts[code];
    if (dict != null && dict.containsKey(key)) return dict[key]!;
    return _en[key] ?? key;
  }
}

/// Persists and exposes the selected app locale so the MaterialApp can rebuild
/// when the user switches language in Settings.
class LocaleService extends ChangeNotifier {
  LocaleService._();
  static final LocaleService instance = LocaleService._();

  static const String kPrefKey = 'app_locale';

  Locale _locale = L10n.en;
  bool _loaded = false;

  Locale get locale => _locale;
  bool get loaded => _loaded;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _apply(prefs.getString(kPrefKey));
    _loaded = true;
    notifyListeners();
  }

  void _apply(String? code) {
    switch (code) {
      case 'fil':
        _locale = L10n.fil;
      case 'ceb':
        _locale = L10n.ceb;
      default:
        _locale = L10n.en;
    }
  }

  Future<void> set(Locale locale) async {
    _apply(locale.languageCode);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kPrefKey, locale.languageCode);
  }
}

class _CebMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _CebMaterialDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ceb';

  @override
  Future<MaterialLocalizations> load(Locale locale) async =>
      DefaultMaterialLocalizations();

  @override
  bool shouldReload(_CebMaterialDelegate old) => false;
}

class _CebWidgetsDelegate extends LocalizationsDelegate<WidgetsLocalizations> {
  const _CebWidgetsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ceb';

  @override
  Future<WidgetsLocalizations> load(Locale locale) async =>
      DefaultWidgetsLocalizations();

  @override
  bool shouldReload(_CebWidgetsDelegate old) => false;
}

class _CebCupertinoDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const _CebCupertinoDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ceb';

  @override
  Future<CupertinoLocalizations> load(Locale locale) async =>
      DefaultCupertinoLocalizations();

  @override
  bool shouldReload(_CebCupertinoDelegate old) => false;
}
