import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';

class RoadmapPeek extends StatelessWidget {
  const RoadmapPeek({super.key, required this.palette});

  final Cobalt palette;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.t('landing.peekRoadGoal'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: Cobalt.space3),
        _RoadRow(
          dot: palette.statusSuccessFg,
          title: l10n.t('landing.peekRoadTask1'),
          meta: l10n.t('landing.peekRoadMeta1'),
          chip: ShadeChip(
            label: l10n.t('roadmap.status.done'),
            tone: ShadeTone.done,
          ),
        ),
        _RoadRow(
          dot: palette.brand,
          title: l10n.t('landing.peekRoadTask2'),
          meta: l10n.t('landing.peekRoadMeta2'),
          indent: true,
          chip: ShadeChip(
            label: l10n.t('roadmap.status.in_progress'),
            tone: ShadeTone.progress,
          ),
        ),
        _RoadRow(
          dot: palette.statusNeutralFg,
          title: l10n.t('landing.peekRoadTask3'),
          meta: l10n.t('landing.peekRoadMeta3'),
          indent: true,
          chip: ShadeChip(
            label: l10n.t('roadmap.status.locked'),
            tone: ShadeTone.locked,
          ),
        ),
      ],
    );
  }
}

class _RoadRow extends StatelessWidget {
  const _RoadRow({
    required this.dot,
    required this.title,
    required this.meta,
    required this.chip,
    this.indent = false,
  });

  final Color dot;
  final String title;
  final String meta;
  final Widget chip;
  final bool indent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: indent ? Cobalt.space4 : 0,
        bottom: Cobalt.space3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(width: 10, height: 10, color: dot),
          ),
          const SizedBox(width: Cobalt.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.bodyMedium),
                Text(
                  meta,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.fgMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Cobalt.space2),
          chip,
        ],
      ),
    );
  }
}

class ShippedPeek extends StatelessWidget {
  const ShippedPeek({super.key, required this.palette});

  final Cobalt palette;

  static const _rows = [
    (
      hash: 'a1b2c3d',
      titleKey: 'landing.peekShip1',
      tagKey: 'landing.peekShipTag1',
    ),
    (
      hash: 'e4f5a6b',
      titleKey: 'landing.peekShip2',
      tagKey: 'landing.peekShipTag2',
    ),
    (
      hash: 'c7d8e9f',
      titleKey: 'landing.peekShip3',
      tagKey: 'landing.peekShipTag3',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final row in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: Cobalt.space3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Container(width: 12, height: 12, color: palette.brand),
                ),
                const SizedBox(width: Cobalt.space2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.t(row.titleKey),
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: Cobalt.space2,
                        runSpacing: Cobalt.space1,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          BlockTag(label: l10n.t(row.tagKey)),
                          Text(
                            row.hash,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              color: palette.fgMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        Text(
          l10n.t('github.synced', {'count': 12}),
          style: theme.textTheme.bodySmall?.copyWith(color: palette.fgMuted),
        ),
      ],
    );
  }
}
