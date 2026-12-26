import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import 'prd_editors.dart';

/// At the top, wherever the page is scrolled to: whether the text is saved, with
/// Save beside it while it is not. Absent until something was typed. The foot of
/// the page is taken: a message above the dock would lie over Save.
class PrdSaveBar extends StatelessWidget {
  const PrdSaveBar({
    super.key,
    required this.editors,
    required this.saving,
    required this.savedOnce,
    required this.onSave,
    this.approved = false,
  });

  final PrdEditors editors;
  final bool saving;
  final bool savedOnce;
  final VoidCallback onSave;

  /// A save sets the PRD back to draft, and the bar says so beforehand.
  final bool approved;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Align(
      alignment: Alignment.topCenter,
      child: Padding(
        // Between the page's corner buttons, or below them where they meet.
        padding: EdgeInsets.only(
          top: MediaQuery.sizeOf(context).width < Cobalt.bpWide
              ? AppScaffold.utilityHeight
              : Cobalt.space2,
        ),
        child: ListenableBuilder(
          listenable: editors.changes,
          builder: (context, _) {
            final open = saving || editors.holdsEdits();
            if (!open && !savedOnce) return const SizedBox.shrink();
            return _bar(context, open: open);
          },
        ),
      ),
    ),
  );

  Widget _bar(BuildContext context, {required bool open}) {
    final t = context.watch<Appearance>().t;
    final palette = Cobalt.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space3,
        vertical: Cobalt.space1,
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
            open ? Icons.edit_outlined : Icons.check,
            size: 16,
            color: palette.fgSecondary,
          ),
          const SizedBox(width: Cobalt.space2),
          Flexible(
            child: Semantics(
              liveRegion: true,
              child: Text(
                t(
                  !open
                      ? 'prd.saved'
                      : approved
                      ? 'prd.unsavedApproved'
                      : 'prd.unsaved',
                ),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.fgPrimary),
              ),
            ),
          ),
          if (open) ...[
            const SizedBox(width: Cobalt.space3),
            BlockButton(
              label: t(saving ? 'prd.saving' : 'common.save'),
              icon: Icons.save_outlined,
              size: BlockButtonSize.sm,
              busy: saving,
              onPressed: onSave,
            ),
          ],
        ],
      ),
    );
  }
}
