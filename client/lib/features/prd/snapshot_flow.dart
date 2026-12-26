import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_form.dart';

/// One snapshot flow for every caller (CQ-03): prd_page and revisions_page
/// carried byte-diverged copies of this modal + write + tail. [onCreated]
/// runs after a successful snapshot while the context is still mounted:
/// each page shows the new version. A refused snapshot leaves the form open
/// with the note and the reason.
Future<void> showSnapshotRevision(
  BuildContext context, {
  required String prdId,
  void Function()? onCreated,
}) async {
  final t = context.read<Appearance>().t;
  final api = context.read<Session>().api;
  final saved = await showBlockForm(
    context: context,
    title: t('prd.snapshotRevision'),
    confirmLabel: t('common.save'),
    fields: [BlockFormField(label: t('prd.revisionNote'), maxLength: 2000)],
    onSubmit: (values) {
      final note = values.single.trim();
      return api.createRevision(prdId, note: note.isEmpty ? null : note);
    },
  );
  if (saved == null || !context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(t('prd.snapshotSaved'))));
  onCreated?.call();
}
