import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';

/// Shows the AI-drafted roadmap [tree] (`{title, children}`) read-only
/// (rv5-FEAT-09): the draft writes nothing, so this is the one look they get
/// before [apply] creates it. Resolves to what [apply] answered; while that is
/// null, or an error, the draft stays open. The button follows [busy].
Future<String?> showDraftedRoadmap(
  BuildContext context,
  Map<String, dynamic> tree, {
  required ValueNotifier<bool> busy,
  required Future<String?> Function() apply,
}) async {
  final t = context.read<Appearance>().t;
  final navigator = Navigator.of(context, rootNavigator: true);
  final body = GlobalKey();
  final error = ValueNotifier<String?>(null);
  // Closing the dialog does not stop a write under way: its result still counts.
  Future<String?>? writing;
  Future<String?> write() async {
    try {
      return await apply();
    } on Object catch (e) {
      error.value = localizedError(e, t);
      // Down to the reason, which stands under the draft.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = body.currentContext;
        if (at != null) Scrollable.ensureVisible(at, alignment: 1);
      });
      return null;
    }
  }

  Future<void> onApply() async {
    error.value = null;
    final done = await (writing = write());
    final at = body.currentContext;
    if (done == null || at == null || !at.mounted) return;
    if (ModalRoute.of(at)?.isCurrent ?? false) navigator.pop(done);
  }

  final done = await showBlockModal<String>(
    context: context,
    title: t('prd.buildReviewTitle'),
    body: Column(
      key: body,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('prd.buildReviewHint')),
        const SizedBox(height: Cobalt.space3),
        DraftedRoadmapTree(node: tree),
        ValueListenableBuilder(
          valueListenable: error,
          builder: (_, why, _) => why == null
              ? const SizedBox.shrink()
              : Semantics(liveRegion: true, child: BlockBanner(message: why)),
        ),
      ],
    ),
    footer: [
      BlockButton(
        label: t('common.cancel'),
        variant: BlockButtonVariant.secondary,
        onPressed: () => navigator.pop(),
      ),
      ValueListenableBuilder(
        valueListenable: busy,
        builder: (_, on, _) => BlockButton(
          label: t('prd.buildApply'),
          busy: on,
          onPressed: onApply,
        ),
      ),
    ],
  );
  return done ?? await writing;
}

/// One drafted node and, indented under it, its children.
class DraftedRoadmapTree extends StatelessWidget {
  const DraftedRoadmapTree({super.key, required this.node, this.depth = 0});

  final Map<String, dynamic> node;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final children = (node['children'] as List?) ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: depth * Cobalt.space4,
            bottom: Cobalt.space2,
          ),
          child: Text(
            node['title']?.toString() ?? '',
            style: depth == 0 ? text.titleSmall : text.bodyMedium,
          ),
        ),
        for (final c in children)
          if (c is Map)
            DraftedRoadmapTree(
              node: Map<String, dynamic>.from(c),
              depth: depth + 1,
            ),
      ],
    );
  }
}
