import 'package:flutter/widgets.dart';

import '../../api/models.dart';
import '../../theme/block_form.dart';

/// Applies a status pick. A pick that marks the node done while it has no
/// evidence asks for the person's word first, starting from [reason], what they
/// already gave. Cancel leaves the control unchanged. The reason applied is
/// null when evidence covers the move.
Future<void> pickRoadmapDoneStatus({
  required BuildContext context,
  required RoadmapNode node,
  required String current,
  required String? picked,
  required String? reason,
  required Future<List<NodeEvidence>> Function() loadEvidence,
  required void Function(String status, String? reason) apply,
  required String Function(String key) t,
}) async {
  final next = picked ?? current;
  final markingDone =
      node.status != 'done' && current != 'done' && next == 'done';
  if (!markingDone) {
    apply(next, reason);
    return;
  }
  List<NodeEvidence> rows;
  try {
    rows = await loadEvidence();
  } on Exception {
    // Unknown: a reason is enough for the server either way.
    rows = const [];
  }
  if (!context.mounted) return;
  if (rows.isNotEmpty) {
    apply(next, null);
    return;
  }
  final values = await showBlockForm(
    context: context,
    title: t('roadmap.completionReason'),
    confirmLabel: t('common.confirm'),
    fields: [
      BlockFormField(
        label: t('roadmap.completionReasonHint'),
        initial: reason ?? '',
        multiline: true,
        required: true,
        maxLength: 2000,
      ),
    ],
  );
  if (values == null || !context.mounted) return;
  apply(next, values.first.trim());
}
