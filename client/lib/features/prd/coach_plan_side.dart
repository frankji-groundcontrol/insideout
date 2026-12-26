import 'package:flutter/material.dart';

import 'coach_chat.dart';

/// What differs when the coach works on a project's plan.
class PlanSide {
  const PlanSide({
    required this.card,
    required this.onProposed,
    this.rootId,
    this.mine,
    this.ask,
  });

  /// Stands above the composer. It is told how tall a text may be, and how to
  /// send the coach one; null while the coach is busy.
  final Widget Function(double maxText, ValueChanged<String>? send) card;

  /// The coach handed in a list of changes.
  final VoidCallback onProposed;

  /// The task open on the page; null for the whole plan.
  final String? rootId;

  /// On My Work: the tasks of this project the person is in charge of.
  final List<String>? mine;

  CoachAbout get about => rootId == null ? CoachAbout.plan : CoachAbout.task;

  /// Sent as soon as the coach is ready, once.
  final String? ask;
}
