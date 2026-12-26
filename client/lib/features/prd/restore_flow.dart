import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/cobalt.dart';
import '../../widgets/write_dialog.dart';

/// Asks, and makes the text of [revision] the PRD's again. The PRD after it,
/// or null when nothing was restored.
Future<Prd?> restoreRevision(
  BuildContext context,
  Prd prd,
  PrdRevision revision,
) async {
  final t = context.read<Appearance>().t;
  final api = context.read<Session>().api;
  final n = {'n': revision.revision};
  Prd? restored;
  await showWriteDialog(
    context: context,
    title: t('prd.restoreTitle', n),
    confirmLabel: t('prd.restoreConfirm'),
    body: Text(
      [
        t(revision.title == null ? 'prd.restoreBodyOld' : 'prd.restoreBody', n),
        if (prd.status == 'approved') t('prd.restoreApproved'),
      ].join('\n\n'),
      style: Theme.of(
        context,
      ).textTheme.bodyMedium!.copyWith(color: Cobalt.of(context).fgSecondary),
    ),
    write: () async {
      restored = await api.restoreRevision(prd.id, revision.revision);
      return true;
    },
  );
  if (restored != null && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('prd.restored', n))));
  }
  return restored;
}
