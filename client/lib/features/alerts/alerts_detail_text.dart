import '../../api/errors_l10n.dart';
import '../../api/models.dart';

/// Formats a quiet alert's body text, rendering structured `followed_update`
/// diffs (`op`, `parentTitle`, `status`/`deadline`/`owner` before→after) with
/// clean fallback to the legacy `note` string.
String formatNoticeBody(Notice n, TFn t) {
  final name = n.from.isEmpty ? t('alerts.goneName') : n.from;
  if (n.kind == 'followed_update') {
    final detail = n.eventDetail;
    if (detail != null) {
      return _formatFollowedDetail(detail, name, t);
    }
    final base = t('alerts.followed_update', {'name': name});
    if (n.note.isEmpty) return base;
    final legacy = t('alerts.followed_update.${n.note}');
    if (legacy == 'alerts.followed_update.${n.note}') return base;
    return '$base${t('alerts.followed_update.sep')}$legacy';
  }
  final base = t('alerts.${n.kind}', {'name': name, 'date': n.note});
  if (const {
        'access_asked',
        'assigned',
        'returned',
        'review_rejected',
      }.contains(n.kind) &&
      n.note.isNotEmpty) {
    return '$base${t('alerts.followed_update.sep')}${n.note}';
  }
  return base;
}

String _formatFollowedDetail(FollowedEventDetail d, String name, TFn t) {
  final parts = <String>[];
  if (d.op == 'insert') {
    final creator = d.creatorName.isNotEmpty
        ? d.creatorName
        : t('alerts.goneName');
    parts.add(
      d.parentTitle.isNotEmpty
          ? t('alerts.followed_update.insertUnder', {
              'name': creator,
              'parent': d.parentTitle,
            })
          : t('alerts.followed_update.insert', {'name': creator}),
    );
  }
  final diffs = _formatDiffs(d.changes, t);
  if (diffs.isNotEmpty) {
    final summary = diffs.join(t('alerts.followed_update.join'));
    // Merged diffs may span multiple editors; keep wording neutral so we never
    // attribute another person's field edit to the latest editor or creator.
    if (parts.isEmpty) {
      parts.add(summary);
    } else {
      parts.add(summary);
    }
  } else if (parts.isEmpty) {
    parts.add(t('alerts.followed_update', {'name': name}));
  }
  return parts.join(t('alerts.followed_update.sep'));
}

List<String> _formatDiffs(Map<String, FollowedFieldDiff> changes, TFn t) {
  final out = <String>[];
  String orNone(String? v) =>
      (v == null || v.isEmpty) ? t('alerts.followed_update.none') : v;
  if (changes['status'] case final s?) {
    String statusName(String? raw) {
      if (raw == null || raw.isEmpty) return t('alerts.followed_update.none');
      final key = 'roadmap.status.$raw';
      final label = t(key);
      return label == key ? raw : label;
    }

    out.add(
      t('alerts.followed_update.diffStatus', {
        'from': statusName(s.from),
        'to': statusName(s.to),
      }),
    );
  }
  if (changes['deadline'] case final dl?) {
    out.add(
      t('alerts.followed_update.diffDeadline', {
        'from': orNone(dl.from),
        'to': orNone(dl.to),
      }),
    );
  }
  if (changes['owner'] case final ow?) {
    String ownerName(String? raw) {
      if (raw == null) return t('alerts.followed_update.none');
      if (raw.isEmpty) return t('alerts.goneName');
      return raw;
    }

    out.add(
      t('alerts.followed_update.diffOwner', {
        'from': ownerName(ow.from),
        'to': ownerName(ow.to),
      }),
    );
  }
  return out;
}
