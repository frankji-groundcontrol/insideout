import 'dart:async';

import '../api/client.dart';
import 'appearance.dart';
import 'auth_redirect.dart';

const _key = 'insideout_after_email';
const _lasts = Duration(days: 1);

/// What the tabs of this browser share: an emailed link opens in a new one.
SettingsStore emailedPageStore = SecureSettingsStore();

/// Has a sign-in link sent to [email], and remembers here that it leads to
/// [page]. The mail itself names no page: a mailbox is no place for it.
Future<String?> requestLinkTo(String page, ApiClient api, String email) {
  // First, since the mail can be faster than the answer.
  unawaited(_write('${DateTime.now().millisecondsSinceEpoch} $page'));
  return api.requestMagicLink(email);
}

/// The page this browser asked its last link for, once and for a day; else the
/// dashboard.
Future<String> takeEmailedPage() async {
  final String saved;
  try {
    saved = await emailedPageStore.read(_key) ?? '';
  } catch (_) {
    return '/dashboard'; // storage is blocked: nothing was remembered
  }
  unawaited(_write(''));
  final space = saved.indexOf(' ');
  final at = space < 0 ? null : int.tryParse(saved.substring(0, space));
  if (at == null) return '/dashboard';
  final age = DateTime.now().difference(
    DateTime.fromMillisecondsSinceEpoch(at),
  );
  return pageOfApp(age < _lasts ? saved.substring(space + 1) : null);
}

Future<void> _write(String value) async {
  try {
    await emailedPageStore.write(_key, value);
  } catch (_) {} // blocked, as above
}
