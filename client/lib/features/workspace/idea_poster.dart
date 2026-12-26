import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_menu_item.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';

/// One idea on the wall: raised-to-sunken block card (cobalt-950 is reserved
/// for status chips, so no slab is tinted with it). Always shows status and
/// creation time alongside a clear action (`Convert to PRD` or `Open PRD`).
class IdeaPoster extends StatelessWidget {
  const IdeaPoster({
    super.key,
    required this.idea,
    required this.onEdit,
    required this.onDrop,
    required this.onConvert,
    required this.onOpenPrd,
  });

  final Idea idea;
  final VoidCallback onEdit;
  final VoidCallback onDrop;
  final VoidCallback onConvert;
  final VoidCallback onOpenPrd;

  static String _statusKey(Idea idea) {
    if (idea.prdId != null || idea.status == 'converted') return 'converted';
    if (idea.status == 'refining' || idea.status == 'dropped') {
      return idea.status;
    }
    return 'inbox';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final isConverted = idea.prdId != null;
    final statusKey = _statusKey(idea);
    // A tap on the card only opens: the PRD, or the idea to read and edit.
    // Converting shows it to the workspace for good, so only the button does.
    return FieldCard(
      onTap: isConverted ? onOpenPrd : onEdit,
      padding: EdgeInsets.zero,
      child: Container(
        constraints: const BoxConstraints(minHeight: 200),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [palette.surfaceRaised, palette.surfaceSunken],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Cobalt.space4,
            Cobalt.space4,
            Cobalt.space3,
            Cobalt.space4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          idea.title.toUpperCase(),
                          style: theme.textTheme.headlineSmall,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert, color: palette.fgSecondary),
                        tooltip: l10n.t('common.moreActions'),
                        onSelected: (value) {
                          if (value == 'edit') onEdit();
                          if (value == 'drop') onDrop();
                        },
                        itemBuilder: (_) => [
                          BlockMenuItem(
                            value: 'edit',
                            child: Text(l10n.t('common.edit')),
                          ),
                          BlockMenuItem(
                            value: 'drop',
                            child: Text(l10n.t('idea.drop')),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (idea.content.trim().isNotEmpty) ...[
                    const SizedBox(height: Cobalt.space2),
                    Text(
                      idea.content,
                      style: theme.textTheme.bodyLarge,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: Cobalt.space4),
                  Wrap(
                    spacing: Cobalt.space2,
                    runSpacing: Cobalt.space2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ShadeChip(
                        label: l10n.t('idea.status.$statusKey'),
                        tone: statusKey == 'converted'
                            ? ShadeTone.progress
                            : ShadeTone.neutral,
                      ),
                      ShadeChip(
                        label: l10n.t('idea.created', {
                          'when': timeAgo(idea.createdAt, l10n.t),
                        }),
                        tone: ShadeTone.neutral,
                      ),
                    ],
                  ),
                  const SizedBox(height: Cobalt.space4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BlockButton(
                      label: isConverted
                          ? l10n.t('idea.openPrd')
                          : l10n.t('idea.convert'),
                      size: BlockButtonSize.sm,
                      variant: isConverted
                          ? BlockButtonVariant.secondary
                          : BlockButtonVariant.primary,
                      trailingIcon: Icons.arrow_forward,
                      onPressed: isConverted ? onOpenPrd : onConvert,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
