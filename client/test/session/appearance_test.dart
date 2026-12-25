import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/session/appearance.dart';

class _ThrowingSettingsStore implements SettingsStore {
  @override
  Future<String?> read(String key) =>
      Future.error(UnsupportedError('crypto.subtle unavailable'));

  @override
  Future<void> write(String key, String value) =>
      Future.error(UnsupportedError('crypto.subtle unavailable'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('starts on the default locale and dark theme', () {
    final appearance = Appearance(store: MemorySettingsStore());
    expect(appearance.locale, 'zh-CN');
    expect(appearance.dark, isTrue);
    expect(appearance.t('nav.dashboard'), '工作台');
  });

  test('toggle locale and theme persist through hydrate', () async {
    final store = MemorySettingsStore();
    final first = Appearance(store: store);
    await first.toggleLocale();
    await first.toggleTheme();
    expect(first.locale, 'en-US');
    expect(first.dark, isFalse);
    expect(first.t('nav.dashboard'), 'Dashboard');

    final restored = Appearance(store: store);
    await restored.hydrate();
    expect(restored.locale, 'en-US');
    expect(restored.dark, isFalse);
  });

  test(
    'toggle and hydrate still update listeners when storage throws '
    '(e.g. plain HTTP LAN origin without crypto.subtle)',
    () async {
      final appearance = Appearance(store: _ThrowingSettingsStore());
      var notifications = 0;
      appearance.addListener(() => notifications++);

      await appearance.hydrate();
      expect(notifications, 1);
      final beforeLocale = appearance.locale;
      final beforeDark = appearance.dark;

      await appearance.toggleLocale();
      expect(appearance.locale, isNot(beforeLocale));
      expect(notifications, 2);

      await appearance.toggleTheme();
      expect(appearance.dark, isNot(beforeDark));
      expect(notifications, 3);
    },
  );
}
