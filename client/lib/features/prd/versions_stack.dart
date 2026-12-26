import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../theme/block_field.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../../widgets/pressable_block.dart';
import 'versions_front_card.dart';
import 'versions_working_card.dart';

/// Lock C — centered fanned commit stack, not a 300px list + detail row.
class VersionsStack extends StatelessWidget {
  const VersionsStack({
    super.key,
    required this.prdId,
    this.prdTitle,
    required this.commits,
    required this.selected,
    required this.readiness,
    required this.audience,
    required this.onSelect,
    required this.onAudience,
    required this.onCommit,
  });

  final String prdId;
  final String? prdTitle;
  final List<PrdCommit> commits;
  final PrdCommit? selected;
  final PrdReadiness? readiness;
  final String audience;
  final void Function(String id) onSelect;
  final void Function(String audience) onAudience;
  final VoidCallback? onCommit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    // Farthest back first: the newest of them is the one closest to the front.
    final behind = [
      ...commits.where((c) => c.id != selected?.id).take(2),
    ].reversed.toList();
    // Every edit is a revision, so commits pin numbers with gaps: the position
    // is how many commits are at or before the front one, not its revision.
    final rev = selected?.revision;
    final position = rev == null
        ? 0
        : commits.where((c) => c.revision <= rev).length;
    final narrow = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            narrow ? Cobalt.space4 : Cobalt.space6,
            Cobalt.space4,
            narrow ? Cobalt.space4 : Cobalt.space6,
            ProductDock.clearance,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (prdTitle case final title?) ...[
                      Text(title, style: theme.textTheme.titleLarge),
                      const SizedBox(height: Cobalt.space3),
                    ],
                    WorkingVersionCard(
                      prdId: prdId,
                      readiness: readiness,
                      audience: audience,
                      onAudience: onAudience,
                      onCommit: onCommit,
                    ),
                    const SizedBox(height: Cobalt.space6),
                    Text(
                      selected == null
                          ? l10n.t('versions.empty')
                          : l10n.t('versions.stackEyebrow', {
                              'n': position,
                              'total': commits.length,
                            }),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall,
                    ),
                    const SizedBox(height: Cobalt.space3),
                    if (commits.length > 3) ...[
                      BlockSelect<String>(
                        dense: true,
                        value: selected?.id,
                        options: [
                          for (final c in commits)
                            (
                              value: c.id,
                              label:
                                  '${c.name} · ${l10n.t('prd.revisionN', {'n': c.revision})}',
                            ),
                        ],
                        onChanged: (id) {
                          if (id != null) onSelect(id);
                        },
                      ),
                      const SizedBox(height: Cobalt.space3),
                    ],
                    if (selected case final front?) _cards(front, behind),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The front card gives the stack its height.
  Widget _cards(PrdCommit front, List<PrdCommit> behind) => Stack(
    children: [
      for (final (i, commit) in behind.indexed)
        Positioned(
          top: i * 36.0,
          left: Cobalt.space8 + (behind.length - 1 - i) * Cobalt.space2,
          right: Cobalt.space8 + (behind.length - 1 - i) * Cobalt.space2,
          child: _PeekCard(name: commit.name, onTap: () => onSelect(commit.id)),
        ),
      Padding(
        padding: EdgeInsets.only(top: behind.length * Cobalt.controlHeight),
        child: VersionFrontCard(
          key: ValueKey(front.id),
          prdId: prdId,
          commit: front,
        ),
      ),
    ],
  );
}

/// A commit peeking out from behind the front card — its cobalt tab is the
/// handle that brings it forward.
class _PeekCard extends StatelessWidget {
  const _PeekCard({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return PressableBlock(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: Cobalt.space3,
              vertical: Cobalt.space2,
            ),
            color: palette.brand,
            child: Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: palette.btnFg),
            ),
          ),
          FieldCard(
            color: palette.surfaceSunken,
            padding: const EdgeInsets.symmetric(vertical: Cobalt.space4),
            child: const SizedBox(
              height: Cobalt.space2,
              width: double.infinity,
            ),
          ),
        ],
      ),
    );
  }
}
