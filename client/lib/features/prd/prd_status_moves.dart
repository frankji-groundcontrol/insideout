import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';

typedef PrdMove = ({String to, String label, IconData icon});

/// The main button of a PRD without a word in it: a review has nothing to read.
const _coach = (
  to: 'coach',
  label: 'prd.startWithCoach',
  icon: Icons.chat_bubble_outline,
);

const _back = (to: 'draft', label: 'prd.backToDraft', icon: Icons.undo);

/// Mirrors server/internal/store/prds.go prdTransitions: the only legal moves,
/// the likeliest first.
const _moves = <String, List<PrdMove>>{
  'draft': [
    (
      to: 'reviewing',
      label: 'prd.next.requestReview',
      icon: Icons.arrow_forward,
    ),
  ],
  'reviewing': [
    (to: 'approved', label: 'prd.approve', icon: Icons.check),
    (to: 'rejected', label: 'prd.reject', icon: Icons.close),
    _back,
  ],
  'rejected': [_back],
  'approved': [
    (to: 'reviewing', label: 'prd.requestReview', icon: Icons.arrow_forward),
  ],
};

/// Only a workspace admin approves or rejects (store/prds.go UpdatePrdStatus);
/// draft and reviewing are the author's moves.
const _adminOnly = {'approved', 'rejected'};

/// A button for each status the viewer may take the PRD to; null for no move.
class PrdStatusMoves extends StatelessWidget {
  const PrdStatusMoves._(
    this.moves,
    this.moving,
    this.onStatus,
    this.texts,
    this.onCoach,
  );

  static PrdStatusMoves? of(
    String? status, {
    required bool canDecide,
    required bool isAuthor,
    required String? moving,
    required ValueChanged<String> onStatus,
    Iterable<TextEditingController> texts = const [],
    VoidCallback? onCoach,
  }) {
    final moves = [
      for (final m in _moves[status] ?? const <PrdMove>[])
        if (_adminOnly.contains(m.to) ? canDecide : isAuthor) m,
    ];
    return moves.isEmpty
        ? null
        : PrdStatusMoves._(moves, moving, onStatus, [...texts], onCoach);
  }

  final List<PrdMove> moves;

  /// The move on its way to the server: no other starts before it is back.
  final String? moving;
  final ValueChanged<String> onStatus;

  /// The sections as typed: the first word brings Request review back.
  final List<TextEditingController> texts;

  /// Opens the coach; null where it cannot be used.
  final VoidCallback? onCoach;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(texts),
    builder: (context, _) => _buttons(context),
  );

  Widget _buttons(BuildContext context) {
    final empty =
        onCoach != null && texts.every((box) => box.text.trim().isEmpty);
    final shown = [
      for (final m in moves)
        empty && m.label == 'prd.next.requestReview' ? _coach : m,
    ];
    final t = context.watch<Appearance>().t;
    return Wrap(
      spacing: Cobalt.space2,
      runSpacing: Cobalt.space2,
      children: [
        for (final m in shown)
          BlockButton(
            label: t(m.label),
            icon: m.icon,
            variant:
                const {
                  'prd.next.requestReview',
                  'prd.startWithCoach',
                  'prd.approve',
                }.contains(m.label)
                ? BlockButtonVariant.primary
                : BlockButtonVariant.secondary,
            busy: moving == m.to,
            onPressed: m == _coach
                ? onCoach
                : moving == null
                ? () => onStatus(m.to)
                : null,
          ),
      ],
    );
  }
}
