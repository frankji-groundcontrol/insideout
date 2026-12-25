import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../l10n/l10n.dart';

abstract class SettingsStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class MemorySettingsStore implements SettingsStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

class SecureSettingsStore implements SettingsStore {
  SecureSettingsStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

class Appearance extends ChangeNotifier {
  Appearance({
    SettingsStore? store,
    this.locale = defaultLocale,
    this.dark = true,
  }) : _store = store ?? MemorySettingsStore();

  static const localeKey = 'insideout_locale';
  static const themeKey = 'insideout_theme';

  final SettingsStore _store;
  String locale;
  bool dark;

  ThemeMode get themeMode => dark ? ThemeMode.dark : ThemeMode.light;

  /// What Material's own text (date picker, dialog buttons, tooltips) renders
  /// in. [locale] holds 'zh-CN' / 'en-US', which is not a parsed [Locale].
  Locale get materialLocale =>
      locale == 'zh-CN' ? const Locale('zh', 'CN') : const Locale('en', 'US');

  String t(String key, [Map<String, Object?>? args]) =>
      lookup(locale, key, args);

  List<String> suggestions(String stage) => coachSuggestions(locale, stage);

  Future<void> hydrate() async {
    String? savedLocale;
    String? savedTheme;
    try {
      savedLocale = await _store.read(localeKey);
      savedTheme = await _store.read(themeKey);
    } catch (_) {
      // On plain-HTTP non-localhost web origins, crypto.subtle is unavailable
      // so flutter_secure_storage throws; fall back to defaults cleanly.
    }
    if (savedLocale == 'en-US' || savedLocale == 'zh-CN') {
      locale = savedLocale!;
    } else {
      // First visit: honor the browser's language; once a choice is
      // stored the branch above keeps it authoritative.
      locale = seedLocale(WidgetsBinding.instance.platformDispatcher.locales);
    }
    if (savedTheme == 'dark') dark = true;
    if (savedTheme == 'light') dark = false;
    notifyListeners();
  }

  Future<void> toggleLocale() async {
    locale = locale == 'zh-CN' ? 'en-US' : 'zh-CN';
    notifyListeners();
    await _persist(localeKey, locale);
  }

  Future<void> toggleTheme() async {
    dark = !dark;
    notifyListeners();
    await _persist(themeKey, dark ? 'dark' : 'light');
  }

  Future<void> _persist(String key, String value) async {
    try {
      await _store.write(key, value);
    } catch (_) {
      // Keep the in-memory toggle working even when web crypto storage fails.
    }
  }
}
