import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_menu_item.dart';
import '../../theme/block_button.dart';
import '../../theme/block_focus.dart';
import '../../theme/cobalt.dart';

class DeskActions extends StatelessWidget {
  const DeskActions({
    super.key,
    required this.prdId,
    required this.status,
    required this.onSnapshot,
    required this.onBuild,
    this.mayBuild = true,
    this.drafting = false,
    this.isAuthor = true,
    this.onAccess,
    this.onMove,
    this.onDelete,
  });

  final String prdId;
  final String? status;

  /// False for someone the server would not let write the roadmap.
  final bool mayBuild;

  /// The coach is drafting the roadmap.
  final bool drafting;
  final bool isAuthor;
  final VoidCallback? onAccess;

  /// Null for someone who is neither its author nor a workspace admin.
  final VoidCallback? onMove;
  final VoidCallback? onDelete;
  final VoidCallback onSnapshot;
  final VoidCallback onBuild;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final palette = Cobalt.of(context);
    final menuStyle = TextStyle(
      fontFamily: Cobalt.sans,
      fontFamilyFallback: Cobalt.sansFallback,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: palette.fgPrimary,
    );
    return Wrap(
      spacing: Cobalt.space2,
      runSpacing: Cobalt.space2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (mayBuild)
          BlockButton(
            label: l10n.t(drafting ? 'prd.drafting' : 'prd.buildMVP'),
            variant: BlockButtonVariant.secondary,
            icon: Icons.map_outlined,
            busy: drafting,
            onPressed: status == 'approved' ? onBuild : null,
          ),
        BlockButton(
          label: l10n.t('view.entry'),
          variant: BlockButtonVariant.secondary,
          icon: Icons.groups_outlined,
          onPressed: () => context.go('/prd/$prdId/view'),
        ),
        // The menu surface (square, 2px border, no elevation, no ripple) comes
        // from the theme's popupMenuTheme; only the trigger face is local.
        PopupMenuButton<String>(
          tooltip: l10n.t('common.moreActions'),
          child: MenuFocusRing(
            child: Container(
              padding: const EdgeInsets.all(Cobalt.space2),
              decoration: BoxDecoration(
                color: palette.surfaceRaised,
                border: Border.all(
                  color: palette.strokeSubtle,
                  width: Cobalt.borderContainer,
                ),
              ),
              child: Icon(
                Icons.more_vert,
                size: 16,
                color: palette.fgSecondary,
              ),
            ),
          ),
          onSelected: (value) {
            switch (value) {
              case 'revisions':
                context.go('/prd/$prdId/revisions');
              case 'versions':
                context.go('/prd/$prdId/versions');
              case 'export':
                context.go('/prd/$prdId/export');
              case 'access':
                onAccess?.call();
              case 'snapshot':
                onSnapshot();
              case 'move':
                onMove?.call();
              case 'delete':
                onDelete?.call();
            }
          },
          itemBuilder: (_) => [
            _menuItem('revisions', l10n.t('prd.revisionHistory'), menuStyle),
            _menuItem('versions', l10n.t('versions.entry'), menuStyle),
            _menuItem('export', l10n.t('prd.exportTitle'), menuStyle),
            if (isAuthor)
              _menuItem('snapshot', l10n.t('prd.snapshotRevision'), menuStyle),
            if (onAccess != null)
              _menuItem('access', l10n.t('access.title'), menuStyle),
            if (onMove != null)
              _menuItem('move', l10n.t('prd.moveTo'), menuStyle),
            if (onDelete != null)
              _menuItem(
                'delete',
                l10n.t('prd.delete'),
                menuStyle.copyWith(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ],
    );
  }
}

BlockMenuItem<String> _menuItem(String value, String label, TextStyle style) =>
    BlockMenuItem<String>(
      value: value,
      child: Text(label, style: style),
    );
