import 'dart:convert';

/// A title as the server quotes it, and a day.
const _title = r'"(?<title>(?:[^"\\]|\\.)*)"';
String _day(String name) => '(?<$name>\\d{4}-\\d\\d-\\d\\d|no date)';
const _lost =
    r' \((?<n>\d+) nodes\), discarding (?<evidence>\d+) evidence, '
    r'(?<done>\d+) done and (?<ok>\d+) validated';
const _note = r'(?:: (?<note>[\s\S]*))?';

/// The sentences the server writes into the feed (store/roadmap_*.go and
/// proposal_decisions.go), each with its key under `updateText.`.
final _sentences = <(String, RegExp)>[
  for (final (key, sentence) in [
    ('delegated', 'Delegated $_title$_note'),
    ('tookOn', 'Took on $_title$_note'),
    ('handedBack', 'Handed back $_title$_note'),
    ('noOwner', '$_title has no owner now$_note'),
    ('finished', 'Finished $_title'),
    (
      'moved',
      'Moved the date of $_title from ${_day('from')} to ${_day('to')}$_note',
    ),
    ('agreed', 'Agreed on ${_day('to')} for $_title'),
    (
      'suggested',
      'Suggested ${_day('to')} for $_title instead of ${_day('from')}$_note',
    ),
    (
      'accepted',
      'Accepted ${_day('to')} for $_title instead of ${_day('from')}',
    ),
    ('kept', 'Kept ${_day('to')} for $_title, not ${_day('from')}'),
    ('deleted', 'Deleted $_title$_lost'),
    ('deletedHidden', 'Deleted a restricted task$_lost'),
    ('rebuilt', 'Rebuilt the roadmap$_lost'),
    ('changesAccepted', r'Accepted suggested roadmap changes: (?<n>\d+)'),
    ('changesUndone', r'Undid suggested roadmap changes: (?<n>\d+)'),
    ('proposalAccepted', r'\[proposal accepted\] (?<text>[\s\S]*)'),
    ('proposalRejected', r'\[proposal rejected\] (?<text>[\s\S]*)'),
  ])
    (key, RegExp('^$sentence\$')),
];

/// What an update says, in the reader's language: a sentence the server wrote
/// is worded here, a person's own text stays as it is. [to] is who got the
/// task; '' leaves that out.
String updateText(
  String content,
  String Function(String key, [Map<String, Object?>? args]) t, {
  String to = '',
}) {
  for (final (key, pattern) in _sentences) {
    final match = pattern.firstMatch(content);
    if (match == null) continue;
    final args = <String, Object?>{'name': to};
    for (final name in match.groupNames) {
      final value = match.namedGroup(name) ?? '';
      args[name] = switch (name) {
        'title' => _unquote(value),
        'from' || 'to' when value == 'no date' => t('updateText.noDate'),
        _ => value,
      };
    }
    final toWhom = to.isNotEmpty && (key == 'delegated' || key == 'handedBack');
    final said = t('updateText.$key${toWhom ? 'To' : ''}', args);
    final note = args['note'] as String? ?? '';
    return note.isEmpty
        ? said
        : t('updateText.withNote', {'text': said, 'note': note});
  }
  return content;
}

/// The title without the marks Go's %q puts before quotes and backslashes.
String _unquote(String quoted) {
  try {
    return jsonDecode('"$quoted"') as String;
  } on FormatException {
    return quoted; // an escape JSON does not have
  }
}
