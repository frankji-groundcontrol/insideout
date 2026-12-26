import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../theme/block_field.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../../widgets/pressable_block.dart';
import 'audience_selector.dart';
import 'versions_commit_dialog.dart' show versionAudiences;
import 'versions_front_card.dart';

/// Lock C — centered fanned commit stack, not a 300px list + detail row.
class VersionsStack extends StatelessWidget {
  const VersionsStack({
    super.key,
    required this.prdId,
    required this.commits,
    required this.selected,
    required this.readiness,
    required this.audience,
    required this.onSelect,
    required this.onAudience,
    required this.onCommit,
  });

  final String prdId;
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
    final behind = commits.where((c) => c.id != selected?.id).take(2).toList();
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
            AppScaffold.utilityHeight + Cobalt.space2,
            narrow ? Cobalt.space4 : Cobalt.space6,
            ProductDock.clearance,
          ),
          children: [
            if (readiness != null)
              AudienceSelector(
                audiences: versionAudiences,
                selected: audience,
                onSelected: onAudience,
                labels: (a) => l10n.t('versions.audience.$a'),
              ),
            const SizedBox(height: Cobalt.space4),
            Text(
              l10n.t('versions.stackEyebrow', {
                'n': position,
                'total': commits.length,
              }),
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall,
            ),
            const SizedBox(height: Cobalt.space6),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  children: [
                    if (commits.length > 3) ...[
                      BlockSelect<String>(
                        dense: true,
                        value: selected?.id,
                        options: [
                          for (final c in commits)
                            (value: c.id, label: '${c.revision} · ${c.name}'),
                        ],
                        onChanged: (id) {
                          if (id != null) onSelect(id);
                        },
                      ),
                      const SizedBox(height: Cobalt.space3),
                    ],
                    _cards(behind),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cards(List<PrdCommit> behind) => SizedBox(
    height: 580,
    child: Stack(
      alignment: Alignment.topCenter,
      children: [
        for (var i = 0; i < behind.length; i++)
          Positioned(
            top: i * 36.0,
            left: Cobalt.space8 + i * Cobalt.space2,
            right: Cobalt.space8 + i * Cobalt.space2,
            child: _PeekCard(
              name: behind[i].name,
              onTap: () => onSelect(behind[i].id),
            ),
          ),
        Positioned(
          top: behind.length * Cobalt.controlHeight,
          left: 0,
          right: 0,
          bottom: 0,
          child: VersionFrontCard(
            key: ValueKey(selected?.id),
            prdId: prdId,
            commit: selected,
            readiness: readiness,
            audience: audience,
            onCommit: onCommit,
          ),
        ),
      ],
    ),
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
