import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../widgets/pressable_block.dart';
import '../prd/coach_chat.dart';
import '../prd/coach_column.dart';
import 'roadmap_window_layer.dart';

/// Above the coach's composer: the changes that wait for the person's answer,
/// or what the check found. It stands outside the transcript, where a reader who
/// has not scrolled down would miss it.
class PlanCard extends StatefulWidget {
  const PlanCard({
    super.key,
    required this.open,
    required this.made,
    required this.findings,
    required this.maxText,
    required this.onReview,
    required this.onUndo,
    this.onAsk,
    this.project,
    this.onSwitch,
  });

  /// The lists still to decide, newest first.
  final List<ChangeList> open;

  /// The list accepted last, while it can be undone.
  final ChangeList? made;
  final List<PlanFinding> findings;
  final double maxText;
  final void Function(ChangeList list) onReview;
  final void Function(ChangeList list) onUndo;

  /// Sends the coach a text; null while it is busy.
  final ValueChanged<String>? onAsk;

  /// On My Work: the project this is about, and the way to another one.
  final String? project;
  final VoidCallback? onSwitch;

  @override
  State<PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<PlanCard> {
  /// These need someone today; a task without a date or a person can wait.
  static const _pressing = {'late', 'blocked', 'prd_changed'};

  /// Older lists stay folded until the person asks to see them.
  static const _named = 3;

  bool shown = false;
  bool _older = false;

  Widget _suggestion(TFn t, ChangeList list) => CoachLine(
    list.summary.isEmpty
        ? t('plan.suggested', {'n': list.changes.length})
        : t('plan.suggestedFor', {
            'n': list.changes.length,
            'summary': list.summary,
          }),
    label: t('plan.review'),
    onTap: () => widget.onReview(list),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final project = widget.project;
    final more = widget.open.length - _named;
    final made = widget.made;
    final pressing = [
      ...widget.findings.where((f) => _pressing.contains(f.kind)),
    ];
    final lines = [
      if (project != null)
        CoachLine(
          t('coach.planAbout', {'project': project}),
          label: t('coach.otherProject'),
          onTap: widget.onSwitch,
        ),
      for (final list in widget.open.take(_named)) _suggestion(t, list),
      if (more > 0)
        CoachLine(
          t('plan.more', {'n': more}),
          label: t(_older ? 'coach.review.hide' : 'coach.review.show'),
          onTap: () => setState(() => _older = !_older),
        ),
      if (_older)
        for (final list in widget.open.skip(_named)) _suggestion(t, list),
      if (made != null)
        CoachLine(
          t('plan.made', {'n': made.made}),
          label: t('plan.undo'),
          onTap: () => widget.onUndo(made),
        ),
      if (pressing.isNotEmpty)
        CoachLine(
          t('plan.attention', {'n': pressing.length}),
          label: t(shown ? 'coach.review.hide' : 'coach.review.show'),
          onTap: () => setState(() => shown = !shown),
        ),
      if (shown && pressing.isNotEmpty) _list(t, pressing),
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    // Let long suggestion summaries and findings share one scrolling area
    // so the composer stays reachable on phones.
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxText + Cobalt.space10),
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.only(bottom: Cobalt.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Cobalt.space2,
          children: lines,
        ),
      ),
    );
  }

  Widget _list(TFn t, List<PlanFinding> pressing) {
    int count(String kind) =>
        widget.findings.where((f) => f.kind == kind).length;
    final undated = count('undated');
    final nobody = count('no_owner');
    final ask = widget.onAsk;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Cobalt.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Cobalt.space2,
        children: [
          for (final f in pressing) _Finding(f),
          if (undated + nobody > 0)
            Text(
              t('plan.unset', {'undated': undated, 'nobody': nobody}),
              style: cobaltSerif(
                Cobalt.of(context),
                size: 14,
                color: coachInk(context),
              ),
            ),
          if (pressing.any((f) => f.kind == 'prd_changed') && ask != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CoachPrompt(
                label: t('plan.askChanged'),
                onTap: () => ask(t('plan.askCommit')),
              ),
            ),
        ],
      ),
    );
  }
}

/// One thing that needs attention; a tap opens its task.
class _Finding extends StatelessWidget {
  const _Finding(this.finding);

  final PlanFinding finding;

  String _why(TFn t) {
    final days = -(finding.daysLeft ?? 0);
    return switch (finding.kind) {
      'late' => days == 1 ? t('myWork.lateOne') : t('myWork.late', {'n': days}),
      'prd_changed' => t('plan.prdChanged'),
      _ => t('roadmap.waitsOn', {
        'titles': [
          for (final w in finding.waitsOn)
            w.title.isNotEmpty
                ? w.title
                : w.askName.isEmpty
                ? t('plan.hiddenTask')
                : t('plan.askPerson', {'name': w.askName}),
        ].join(', '),
      }),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final palette = Cobalt.of(context);
    return PressableBlock(
      onTap: () => RoadmapWindowScope.maybeOf(context)?.open(finding.id),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Cobalt.space3,
          vertical: Cobalt.space2,
        ),
        decoration: BoxDecoration(
          color: palette.surfaceRaised,
          border: Border.all(
            color: palette.strokeSubtle,
            width: Cobalt.borderContainer,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              finding.title,
              style: cobaltSerif(palette, size: 14, weight: FontWeight.w600),
            ),
            Text(
              [
                _why(t),
                if (finding.inCharge.isNotEmpty) finding.inCharge,
              ].join(' · '),
              style: cobaltSerif(palette, size: 12, color: palette.fgMuted),
            ),
          ],
        ),
      ),
    );
  }
}
