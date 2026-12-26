import '../../api/errors.dart';
import '../../api/errors_l10n.dart';

/// Why a sign-in step failed: [refused] only when the server refused what was
/// typed (null: nothing it could refuse). A lockout, a dead connection or a server fault says so instead, so
/// nobody resets a password that is right.
String signInError(Object error, TFn t, {required String? refused}) =>
    refused != null &&
        error is ApiException &&
        (error.status == 400 || error.status == 401)
    ? t(refused)
    : localizedError(error, t);

/// Why a register attempt failed.
///
/// The server answers 403 both when registration is closed and when the
/// invitation is missing, wrong or expired, and the body carries no code to
/// tell them apart. The sign-up mode the form fetched from /auth/config is the
/// structured signal: a closed server gets the closed copy, and every other
/// 403, including one that arrives before the mode did, keeps the invitation
/// copy.
String registerError(Object error, TFn t, String? signupMode) {
  if (error is ApiException && error.status == 403) {
    return t(
      signupMode == 'closed' ? 'register.closedError' : 'register.inviteError',
    );
  }
  return localizedError(error, t);
}

// The server's own rule (emailPattern in server/internal/api/auth.go).
final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// The key of what is wrong with a typed email, or null.
String? emailErrorKey(String typed) {
  final email = typed.trim();
  if (email.isEmpty) return 'common.fieldRequired';
  return _email.hasMatch(email) ? null : 'auth.emailInvalid';
}

String? requiredErrorKey(String typed) =>
    typed.isEmpty ? 'common.fieldRequired' : null;

String? newPasswordErrorKey(String typed) =>
    typed.length < 8 ? 'reset.tooShort' : null;
