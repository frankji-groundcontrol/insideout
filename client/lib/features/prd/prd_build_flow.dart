import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_modal.dart';
import '../../widgets/guarded_action.dart';
import 'prd_build_preview.dart';

/// Drafts a roadmap from the PRD in the language of its text, or in the app's
/// when it has none; null when that failed.
/// The server writes nothing on /build, so the person reviews the drafted tree
/// first (rv5-FEAT-09). Anything it refuses (say `prd_not_approved`) surfaces
/// through the guard.
Future<Map<String, dynamic>?> draftRoadmap(
  BuildContext context,
  String prdId,
) async {
  final api = context.read<Session>().api;
  final locale = context.read<Appearance>().locale;
  Map<String, dynamic>? tree;
  await guardWrite(context, () async {
    final draft = await api.buildFromPrd(prdId, locale);
    tree = Map<String, dynamic>.from(draft['tree'] as Map);
  }, failedKey: 'prd.buildFailed');
  return tree;
}

/// Shows the drafted [tree] and, once applied, opens the project /build/confirm
/// names: the draft carries none for an unlinked PRD. A refused write leaves
/// the draft open, for it cost a model call.
Future<void> applyDraftedRoadmap(
  BuildContext context,
  String prdId,
  Map<String, dynamic> tree,
) async {
  final busy = ValueNotifier(false);
  final projectId = await showDraftedRoadmap(
    context,
    tree,
    busy: busy,
    apply: () => _confirm(context, prdId, tree, busy),
  );
  if (projectId != null && projectId.isNotEmpty && context.mounted) {
    context.go('/projects/$projectId/roadmap');
  }
}

/// Writes [tree] and answers its project, or null when the person would rather
/// keep the roadmap that is there. A replace answers 409: `replace_conflict`
/// asks for the live count back, `roadmap_replace_has_history` for `force` once
/// the person has read what will be lost (rv5 row 1.5).
Future<String?> _confirm(
  BuildContext context,
  String prdId,
  Map<String, dynamic> tree,
  ValueNotifier<bool> busy,
) async {
  final api = context.read<Session>().api;
  int? expected;
  var force = false;
  while (true) {
    busy.value = true;
    try {
      final result = await api.confirmBuildFromPrd(
        prdId,
        tree,
        expectedCount: expected,
        force: force,
      );
      return result['projectId']?.toString() ?? '';
    } on ApiException catch (e) {
      final live = e.liveCount;
      final history = e.code == 'roadmap_replace_has_history' && !force;
      // A second replace_conflict with a new count means the tree moved.
      final replace = e.code == 'replace_conflict' && expected != live;
      if (live == null || !(history || replace)) rethrow;
      busy.value = false;
      if (!context.mounted || !await _mayReplace(context, e, live, history)) {
        return null;
      }
      expected = live;
      force = force || history;
    } finally {
      busy.value = false;
    }
  }
}

Future<bool> _mayReplace(
  BuildContext context,
  ApiException e,
  int live,
  bool history,
) {
  final t = context.read<Appearance>().t;
  String count(String many, String one, int n) =>
      t(n == 1 ? one : many, {'n': n});
  final counts = {
    'nodes': count('prd.nodeCount', 'prd.nodeCountOne', live),
    'evidence': count(
      'prd.evidenceCount',
      'prd.evidenceCountOne',
      e.evidenceCount ?? 0,
    ),
  };
  return showBlockConfirm(
    context: context,
    title: t(history ? 'prd.buildHistoryTitle' : 'prd.buildMVP'),
    message: history
        ? t('prd.buildHistoryConfirm', {
            ...counts,
            'done': e.doneCount ?? 0,
            'validated': e.validatedCount ?? 0,
          })
        : t('prd.buildReplaceConfirm', counts),
    confirmText: history ? t('prd.buildHistoryAction') : t('common.confirm'),
    danger: true,
  );
}
