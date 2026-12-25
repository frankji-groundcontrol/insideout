import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import 'coach_column.dart';

/// The title bar of the coach's window. Only the title drags it, so a press on
/// a button that slips a little stays a press.
class CoachHeader extends StatelessWidget {
  const CoachHeader({
    super.key,
    required this.title,
    required this.actions,
    required this.onClose,
    this.onDrag,
  });

  final String title;

  /// The buttons before Close.
  final List<BlockIconButton> actions;
  final VoidCallback onClose;

  /// Null where the window does not move.
  final GestureDragUpdateCallback? onDrag;

  static const height = 52.0;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final close = BlockIconButton(
      icon: Icons.close,
      tooltip: t('coach.closeCoach'),
      onPressed: onClose,
    );
    return SizedBox(
      height: height,
      child: Row(
        children: [
          Expanded(
            child: onDrag == null
                ? _title(context)
                : MouseRegion(
                    cursor: SystemMouseCursors.move,
                    child: GestureDetector(
                      key: const Key('coach-window-bar'),
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: onDrag,
                      child: _title(context),
                    ),
                  ),
          ),
          for (final button in [...actions, close])
            Padding(
              padding: const EdgeInsets.only(right: Cobalt.space2),
              child: button,
            ),
        ],
      ),
    );
  }

  Widget _title(BuildContext context) => Container(
    height: height,
    alignment: AlignmentDirectional.centerStart,
    padding: const EdgeInsets.symmetric(horizontal: Cobalt.space4),
    child: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: cobaltSerif(
        Cobalt.of(context),
        size: 17.5,
        color: coachInk(context),
        weight: FontWeight.w700,
      ),
    ),
  );
}
