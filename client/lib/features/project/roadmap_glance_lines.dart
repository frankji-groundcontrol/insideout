import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../access/ask_access.dart';
import 'roadmap_window_layer.dart';

/// A first glance at a node, as My work and the opened node's banner show
/// it: its Now items with their pressure, then what it waits on and what it
/// blocks, each line hidden when empty. [onOpen], when set, opens a Now item.
class RoadmapGlanceLines extends StatelessWidget {
  const RoadmapGlanceLines({
    super.key,
    required this.now,
    required this.waitsOn,
    required this.blocking,
    this.onOpen,
    this.full = false,
  });

  /// A node's window shows every waits-on and blocking title; the banner and
  /// My work keep each to two lines.
  final bool full;
  final List<ProgressItem> now;
  final List<RoadmapLink> waitsOn;
  final List<RoadmapLink> blocking;
  final void Function(ProgressItem item)? onOpen;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in now)
          _NowRow(item, onTap: onOpen == null ? null : () => onOpen!(item)),
        if (waitsOn.isNotEmpty)
          _LinkLine(
            label: t(
              'roadmap.waitsOn',
              {'titles': ''},
            ).replaceAll(RegExp(r'[:：]\s*$'), ''),
            links: waitsOn,
            full: full,
          ),
        if (blocking.isNotEmpty)
          _LinkLine(
            label: t(
              'home.myWork.blocking',
              {'titles': ''},
            ).replaceAll(RegExp(r'[:：]\s*$'), ''),
            links: blocking,
            full: full,
          ),
        AskAccessToLinks([...waitsOn, ...blocking]),
      ],
    );
  }
}

/// A task across a dependency, with who is in charge of it; one the caller
/// cannot open reads as "Restricted task", with its date too.
String roadmapLinkName(TFn t, RoadmapLink link) {
  final title = link.restricted ? t('roadmap.restrictedTask') : link.title;
  final facts = [
    if (link.ownerName.isNotEmpty) link.ownerName,
    if (link.restricted && link.deadline != null)
      t('myWork.due', {'date': isoDate(link.deadline!)}),
  ];
  return facts.isEmpty ? title : '$title (${facts.join(', ')})';
}

String roadmapLinkNames(TFn t, List<RoadmapLink> links) =>
    [for (final l in links) roadmapLinkName(t, l)].join(t('roadmap.listSep'));

class _NowRow extends StatelessWidget {
  const _NowRow(this.item, {this.onTap});

  final ProgressItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final pressure = item.pressure;
    final row = Padding(
      padding: const EdgeInsets.only(top: Cobalt.space2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.title,
              style: Theme.of(context).textTheme.bodyMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // "normal" is the quiet default; Progress hides it too.
          if (pressure != null && pressure.isNotEmpty && pressure != 'normal')
            ShadeChip(
              label: l10n.t('roadmap.pressure.$pressure'),
              tone: pressure == 'overdue' || pressure == 'high_risk'
                  ? ShadeTone.danger
                  : ShadeTone.neutral,
            ),
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

class _LinkLine extends StatelessWidget {
  const _LinkLine({
    required this.label,
    required this.links,
    required this.full,
  });

  final String label;
  final List<RoadmapLink> links;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final scope = RoadmapWindowScope.maybeOf(context);
    final palette = Cobalt.of(context);
    final small = Theme.of(context).textTheme.bodySmall;
    if (scope == null) {
      return Padding(
        padding: const EdgeInsets.only(top: Cobalt.space1),
        child: Text(
          '$label: ${roadmapLinkNames(t, links)}',
          style: small,
          maxLines: full ? null : 2,
          overflow: full ? null : TextOverflow.ellipsis,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: Cobalt.space1),
      child: Wrap(
        spacing: Cobalt.space1,
        runSpacing: Cobalt.space1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('$label:', style: small),
          for (final l in links)
            l.restricted
                ? Text(roadmapLinkName(t, l), style: small)
                : InkWell(
                    onTap: () => scope.open(l.id),
                    child: Text(
                      roadmapLinkName(t, l),
                      style: small?.copyWith(
                        color: palette.fgBrand,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
        ],
      ),
    );
  }
}
