import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../widgets/pressable_block.dart';

/// What is left of the coach's window while it is closed; a dot marks a reply
/// that came meanwhile.
class CoachBubble extends StatelessWidget {
  const CoachBubble({
    super.key,
    required this.unread,
    required this.onTap,
    this.nudge = false,
  });

  final bool unread;

  /// Something else waits inside.
  final bool nudge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final t = context.watch<Appearance>().t;
    final label = t(
      unread
          ? 'coach.openCoachUnread'
          : nudge
          ? 'coach.openCoachWaiting'
          : 'coach.openCoach',
    );
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: PressableBlock(
        onTap: onTap,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: palette.brand,
            border: Border.all(
              color: Cobalt.lightInk,
              width: Cobalt.borderContainer,
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.chat_bubble,
                semanticLabel: label,
                color: palette.btnFg,
                size: 24,
              ),
              if (unread || nudge)
                const Positioned(
                  top: Cobalt.space1,
                  right: Cobalt.space1,
                  child: SizedBox.square(
                    dimension: Cobalt.space2,
                    child: ColoredBox(color: Cobalt.warnAmber),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
