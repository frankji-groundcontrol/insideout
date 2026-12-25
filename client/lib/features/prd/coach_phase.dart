import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import 'coach_chat.dart';

/// Where the browser's coach stands.
enum CoachPhase { loading, broken, idle, working }

/// The line above the composer that says so.
class CoachPhaseLine extends StatelessWidget {
  const CoachPhaseLine({
    super.key,
    required this.phase,
    required this.doing,
    required this.onReload,
    this.onStop,
  });

  final CoachPhase phase;

  /// What it is doing while it works.
  final String doing;
  final VoidCallback onReload;

  /// Null while there is nothing to stop.
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return switch (phase) {
      CoachPhase.loading => CoachLine(t('coach.loading')),
      CoachPhase.broken => CoachLine(
        t('coach.loadFailed'),
        label: t('coach.loadAgain'),
        onTap: onReload,
      ),
      CoachPhase.working => CoachLine(
        doing,
        label: onStop == null ? null : t('coach.stop'),
        onTap: onStop,
      ),
      CoachPhase.idle => const SizedBox.shrink(),
    };
  }
}
