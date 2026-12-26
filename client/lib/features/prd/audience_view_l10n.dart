import '../../session/appearance.dart';

/// Older servers send English without a locale. Fall back to the client's
/// translations when the reader's language and the server's copy differ.
String audienceText(
  Appearance l10n,
  String key,
  String? text,
  String? serverLocale,
) {
  if ((serverLocale ?? 'en-US') == l10n.locale &&
      text != null &&
      text.isNotEmpty) {
    return text;
  }
  final translated = l10n.t(key);
  return translated == key ? (text ?? '') : translated;
}
