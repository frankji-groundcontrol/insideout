import '../../api/errors_l10n.dart';
import '../../api/models.dart';

/// The reply the browser's agent is writing, before it joins the transcript.
class LiveReply {
  String _text = '';
  // The other PRDs read since the coach last said something.
  List<MessageSource> _sources = const [];
  // The sections it wrote since then.
  List<PrdWrite> _changes = const [];
  // The worker's "activity"; null while the coach thinks.
  Map<String, dynamic>? _activity;

  bool get isEmpty => _text.isEmpty && _sources.isEmpty && _changes.isEmpty;

  ChatMessage get message => ChatMessage(
    id: '',
    role: 'assistant',
    content: _text,
    sources: _sources,
    changes: _changes,
  );

  /// Takes one message of the worker.
  void add(Map<String, dynamic> m) {
    switch (m['type']) {
      case 'delta':
        _text += m['text'] as String;
      case 'message':
        _text = m['text'] as String;
      case 'source':
        final source = MessageSource.fromJson(m);
        if (_sources.any((s) => s.id == source.id)) return;
        _sources = [..._sources, source];
      case 'drafted':
        final section = m['section'] as String;
        if (_changes.any((c) => c.section == section)) return;
        // The stored one, with its id and quotes, comes when the turn ends.
        _changes = [..._changes, PrdWrite(id: section, section: section)];
      case 'activity':
        _activity = m['what'] == null ? null : m;
    }
  }

  void clear() {
    _text = '';
    _sources = const [];
    _changes = const [];
    _activity = null;
  }

  /// What the coach is doing, in words. One this build cannot name is thinking:
  /// a command's own name never shows.
  String doing(TFn t) {
    final what = _activity?['what'];
    final section = _activity?['section'];
    final known = what == 'write'
        ? prdSectionKeys.contains(section)
        : const {
            'prd',
            'find',
            'read',
            'chat',
            'review',
            'web',
            'check',
            'plan',
            'look',
            'propose',
          }.contains(what);
    if (!known) return t('coach.thinking');
    return t('coach.doing.$what', {'section': t('prd.sections.$section')});
  }
}
