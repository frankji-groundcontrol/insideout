import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt_chip.dart';

/// When a task is due, seen from today where its workspace is.
enum DueGroup {
  late,
  soon,
  week,
  later,
  none;

  /// [daysLeft] as the server counts it.
  static DueGroup of(int? daysLeft) => switch (daysLeft) {
    null => none,
    < 0 => late,
    <= 1 => soon,
    <= 7 => week,
    _ => later,
  };
}

/// How close a due day is: "2 days late", "Due today", or its date.
class DueChip extends StatelessWidget {
  const DueChip({super.key, required this.daysLeft, required this.date});

  final int daysLeft;
  final String date;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final group = DueGroup.of(daysLeft);
    return ShadeChip(
      label: switch (daysLeft) {
        -1 => t('myWork.lateOne'),
        < 0 => t('myWork.late', {'n': -daysLeft}),
        0 => t('myWork.dueToday'),
        1 => t('myWork.dueTomorrow'),
        _ => t('myWork.due', {'date': isoDate(date)}),
      },
      tone: group == DueGroup.late || group == DueGroup.soon
          ? ShadeTone.danger
          : ShadeTone.neutral,
    );
  }
}
