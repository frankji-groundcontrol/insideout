/// Plain text for the print card. The server escapes user HTML before adding
/// its own tags. Decode once, after stripping those tags, so code stays visible.
String printPreviewText(String html) {
  final body = html
      .replaceAll(RegExp(r'<head\b[^>]*>[\s\S]*?</head>'), '')
      .replaceAll(RegExp(r'<style\b[^>]*>[\s\S]*?</style>'), '')
      .replaceAll(RegExp(r'<li\b[^>]*>'), '• ')
      .replaceAll(RegExp(r'</t[dh]>\s*<t[dh]\b[^>]*>'), '\t')
      .replaceAll(RegExp(r'</(?:li|tr)>\s*'), '\n')
      .replaceAll(RegExp(r'</(?:p|h[1-6]|pre|blockquote)>|<br\s*/?>'), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  return body
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#34;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
