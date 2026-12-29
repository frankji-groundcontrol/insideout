import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/product_dock.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';
import 'roadmap_band_scaffold.dart';
import 'roadmap_glance_lines.dart';
import 'roadmap_prd_link.dart';
import 'roadmap_window_layer.dart';

/// FEAT-05 — PRODUCT.md's default Progress view, rendered from
/// GET /roadmap/progress (server truth): Now holds only deadlined
/// in-progress work with its pressure state, at most three justified
/// Next, needsDeadline holds deadline-less in-progress work, and Done is
/// counted. The Bands/Canvas views stay for structure planning.
class RoadmapProgressView extends StatelessWidget {
  const RoadmapProgressView({
    super.key,
    required this.progress,
    required this.emptyLabel,
    this.docked = true,
    this.more = 0,
    this.onMore,
    this.ownerOf,
    this.isBranch,
  });

  /// How many tasks no list here shows, and the way to all of them.
  final int more;
  final VoidCallback? onMore;

  /// The owner line of an item with no owner of its own (the one above it).
  final String? Function(String nodeId)? ownerOf;

  /// Whether [nodeId] has sub-tasks; branches drill straight into their tree.
  final bool Function(String nodeId)? isBranch;

  final RoadmapProgress progress;
  final String emptyLabel;

  /// Under the page's dock the list ends a dock's height lower; a node's
  /// window has no dock.
  final bool docked;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final empty =
        progress.now.isEmpty &&
        progress.next.isEmpty &&
        progress.needsDeadline.isEmpty &&
        progress.doneCount == 0;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        docked ? ProductDock.clearance : 16,
      ),
      children: [
        if (empty)
          BlockEmpty(icon: Icons.account_tree_outlined, body: emptyLabel)
        else ...[
          RoadmapBandScaffold.capped(
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Cobalt.space3,
                  vertical: Cobalt.space2,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceRaised,
                  border: Border.all(
                    color: palette.strokeSubtle,
                    width: Cobalt.borderContainer,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 16,
                      color: palette.fgBrand,
                    ),
                    const SizedBox(width: Cobalt.space2),
                    Text(
                      l10n.t('roadmap.doneCount', {'n': progress.doneCount}),
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          _ProgressBand(
            label: l10n.t('roadmap.bandNow'),
            now: true,
            items: progress.now,
            ownerOf: ownerOf,
            isBranch: isBranch,
          ),
          if (progress.needsDeadline.isNotEmpty) ...[
            const SizedBox(height: 16),
            _ProgressBand(
              label: l10n.t('roadmap.needsDeadline'),
              items: progress.needsDeadline,
              ownerOf: ownerOf,
              isBranch: isBranch,
            ),
          ],
          const SizedBox(height: 16),
          _ProgressBand(
            label: l10n.t('roadmap.bandNext'),
            items: progress.next,
            ownerOf: ownerOf,
            isBranch: isBranch,
          ),
          if (more > 0) ...[
            const SizedBox(height: Cobalt.space2),
            RoadmapBandScaffold.capped(
              Align(
                alignment: Alignment.centerLeft,
                child: BlockButton(
                  label: l10n.t('roadmap.moreInBands', {'n': more}),
                  variant: BlockButtonVariant.secondary,
                  size: BlockButtonSize.sm,
                  onPressed: onMore,
                ),
              ),
            ),
          ],
          if (progress.doneItems.isNotEmpty) ...[
            const SizedBox(height: 16),
            _ProgressBand(
              label: l10n.t('roadmap.bandDone'),
              items: progress.doneItems,
              ownerOf: ownerOf,
              isBranch: isBranch,
            ),
          ],
        ],
      ],
    );
  }
}

class _ProgressBand extends StatelessWidget {
  const _ProgressBand({
    required this.label,
    required this.items,
    required this.ownerOf,
    required this.isBranch,
    this.now = false,
  });

  final String label;
  final bool now;
  final List<ProgressItem> items;
  final String? Function(String nodeId)? ownerOf;
  final bool Function(String nodeId)? isBranch;

  @override
  Widget build(BuildContext context) {
    return RoadmapBandScaffold(
      label: label,
      now: now,
      itemCards: [
        for (final item in items) _ProgressCard(item, ownerOf, isBranch),
      ],
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard(this.item, this.ownerOf, this.isBranch);

  final ProgressItem item;
  final String? Function(String nodeId)? ownerOf;
  final bool Function(String nodeId)? isBranch;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final pressure = item.pressure;
    final owner = item.ownerName.isEmpty
        ? ownerOf?.call(item.id)
        : item.ownerName;
    final branch = isBranch?.call(item.id) ?? false;
    return FieldCard(
      onTap: () => RoadmapWindowScope.maybeOf(context)?.tap(item.id),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.title,
                  style: theme.textTheme.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (branch)
                Semantics(
                  container: true,
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: l10n.t('roadmap.openTree'),
                    icon: Icon(
                      Icons.chevron_right,
                      color: Cobalt.of(context).fgBrand,
                    ),
                    onPressed: () =>
                        RoadmapWindowScope.maybeOf(context)?.drill(item.id),
                  ),
                ),
            ],
          ),
          if (owner != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${l10n.t('roadmap.owner')}: $owner',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (item.acceptance.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${l10n.t('roadmap.acceptance')}: ${item.acceptance}',
                style: theme.textTheme.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (item.waitsOn.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                l10n.t('roadmap.waitsOn', {
                  'titles': roadmapLinkNames(l10n.t, item.waitsOn),
                }),
                style: theme.textTheme.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (item.prd case final prd?) PrdLinkMark(prd),
              if (item.deadline != null)
                Text(isoDate(item.deadline!), style: theme.textTheme.bodySmall),
              // "normal" is the quiet default; the Bands cards hide it too.
              if (pressure != null &&
                  pressure.isNotEmpty &&
                  pressure != 'normal')
                ShadeChip(
                  label: l10n.t('roadmap.pressure.$pressure'),
                  tone: pressure == 'overdue' || pressure == 'high_risk'
                      ? ShadeTone.danger
                      : ShadeTone.neutral,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
