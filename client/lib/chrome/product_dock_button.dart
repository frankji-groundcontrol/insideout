part of 'product_dock.dart';

/// One dock item: its icon, its label or tooltip, and the unfinished mark.
class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.item,
    required this.selected,
    required this.unfinished,
    required this.enabled,
    required this.iconOnly,
    required this.spellUnfinished,
    required this.label,
    required this.unfinishedLabel,
    required this.onTap,
  });

  final DockItem item;
  final bool selected;
  final bool unfinished;
  final bool enabled;

  /// Narrow dock: icon + warn square only; the label moves to the tooltip
  /// and semantics so six items always fit.
  final bool iconOnly;

  /// Whether the painted label has room for the unfinished wording.
  final bool spellUnfinished;
  final String label;
  final String unfinishedLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final name = unfinished ? unfinishedLabel : label;
    return Tooltip(
      message: name,
      excludeFromSemantics: true,
      child: Opacity(
        opacity: enabled || selected ? 1 : 0.5,
        child: PressableBlock(
          key: unfinished ? ValueKey('dock-unfinished-${item.name}') : null,
          onTap: onTap,
          // The dock is brand-filled: a brand ring would vanish on it.
          ringColor: palette.btnFg,
          selected: selected,
          child: AnimatedContainer(
            duration: Cobalt.pressDuration,
            // 44 px for a thumb where there is no label to make it taller.
            padding: EdgeInsets.symmetric(
              horizontal: Cobalt.space3,
              vertical: iconOnly ? Cobalt.space3 : Cobalt.space2,
            ),
            // The 16% wash below is only ~1.4:1 against its neighbours, so
            // the current item also gets a 2px btnFg edge. It is painted over
            // the item, not laid out as a border, which would widen all six
            // and overflow the icon-only dock at 390px.
            foregroundDecoration: selected
                ? BoxDecoration(
                    border: Border.all(
                      color: palette.btnFg,
                      width: Cobalt.borderContainer,
                    ),
                  )
                : null,
            decoration: BoxDecoration(
              color: selected
                  ? Color.alphaBlend(
                      palette.btnFg.withValues(alpha: 0.16),
                      palette.brandHover,
                    )
                  : palette.brandHover,
              borderRadius: BorderRadius.circular(Cobalt.radiusPill),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _icon(item),
                      size: 20,
                      color: palette.btnFg,
                      semanticLabel: iconOnly ? name : null,
                    ),
                    if (!iconOnly) ...[
                      const SizedBox(height: Cobalt.space1),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(
                          spellUnfinished ? name : label,
                          semanticsLabel: name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: palette.btnFg),
                        ),
                      ),
                    ],
                  ],
                ),
                // Amber warn square for unfinished steps — the warning
                // channel, 3.53:1 on the cobalt dock (DESIGN.md).
                if (unfinished)
                  const Positioned(
                    top: 0,
                    right: 0,
                    child: SizedBox(
                      width: Cobalt.space2,
                      height: Cobalt.space2,
                      child: ColoredBox(color: Cobalt.warnAmber),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static IconData _icon(DockItem item) => switch (item) {
    DockItem.capture => Icons.add,
    DockItem.ideas => Icons.auto_awesome_outlined,
    DockItem.version => Icons.description_outlined,
    DockItem.commit => Icons.verified_outlined,
    DockItem.roadmap => Icons.map_outlined,
    DockItem.evidence => Icons.fact_check_outlined,
  };
}
