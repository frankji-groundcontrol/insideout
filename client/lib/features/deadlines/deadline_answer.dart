import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_form.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import 'due.dart';

/// Where a date stands between its two sides, and what the reader may answer:
/// agree, accept or keep, or suggest another date.
class DeadlineAnswer extends StatefulWidget {
  const DeadlineAnswer({
    super.key,
    required this.nodeId,
    required this.deadline,
    required this.agreement,
    required this.canWrite,
    required this.onAnswered,
  });

  final String nodeId;

  /// The date in force, null when only a suggestion stands.
  final String? deadline;
  final DeadlineAgreement agreement;
  final bool canWrite;

  /// Gets the task as the answer left it.
  final Future<void> Function(RoadmapNode node) onAnswered;

  @override
  State<DeadlineAnswer> createState() => _DeadlineAnswerState();
}

class _DeadlineAnswerState extends State<DeadlineAnswer> {
  /// An answer is on its way, or the page has yet to show it: a second click
  /// would answer a date that is no longer there.
  var _busy = false;

  Future<void> _answer(String action, String date) async {
    if (_busy) return;
    final api = context.read<Session>().api;
    setState(() => _busy = true);
    late RoadmapNode node;
    final done = await guardWrite(context, () async {
      node = await api.answerDeadline(widget.nodeId, action, date);
    });
    if (done) await _answered(node);
    if (mounted) setState(() => _busy = false);
  }

  /// Shows the answer on the page and in the bell.
  Future<void> _answered(RoadmapNode node) async {
    if (!mounted) return;
    final alerts = context.read<AlertsController?>();
    await widget.onAnswered(node);
    await alerts?.refresh();
  }

  /// A day and why, for a date that is not the reader's alone to move.
  Future<void> _suggest() async {
    final t = context.read<Appearance>().t;
    final api = context.read<Session>().api;
    final me = context.read<Session>().user?.id;
    final messenger = ScaffoldMessenger.of(context);
    final DeadlineAnswer(:nodeId, agreement: a) = widget;
    final today = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: today.add(const Duration(days: 7)),
      firstDate: today.subtract(const Duration(days: 1)),
      lastDate: today.add(const Duration(days: 365 * 3)),
    );
    if (day == null || !mounted) return;
    final date = isoDate(day.toIso8601String());
    late RoadmapNode node;
    final sent = await showBlockForm(
      context: context,
      title: t('deadline.suggestTitle', {'date': date}),
      confirmLabel: t('deadline.send'),
      fields: [
        BlockFormField(
          label: t('deadline.why'),
          multiline: true,
          required: true,
          maxLength: 500,
        ),
      ],
      onSubmit: (values) async {
        node = await api.answerDeadline(
          nodeId,
          'suggest',
          date,
          values.first.trim(),
        );
      },
    );
    if (sent == null) return;
    // Whoever gave the date in force answers; without one, whoever is above.
    final who = a.byId == me ? '' : a.by;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          who.isEmpty
              ? t('deadline.suggestedDone', {'date': date})
              : t('deadline.suggestedTo', {'date': date, 'name': who}),
        ),
      ),
    );
    await _answered(node);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final style = Theme.of(context).textTheme.bodySmall;
    final deadline = widget.deadline;
    final now = deadline == null ? null : isoDate(deadline);
    final a = widget.agreement;
    final someone = t('roadmap.someone');
    String name(String n) => n.isEmpty ? someone : n;
    final mine = a.suggestedById == context.read<Session>().user?.id;
    Widget button(
      String label,
      VoidCallback onPressed, {
      bool primary = false,
    }) => IntrinsicWidth(
      child: BlockButton(
        label: label,
        expand: true, // its own width, cut short on a phone
        size: BlockButtonSize.sm,
        variant: primary
            ? BlockButtonVariant.primary
            : BlockButtonVariant.secondary,
        onPressed: _busy ? null : onPressed,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Cobalt.space1,
      children: [
        if (now != null)
          Text(
            a.agreed
                ? t('deadline.agreed')
                : t(a.waits ? 'deadline.waits' : 'deadline.by', {
                    'name': name(a.by),
                  }),
            style: style,
          ),
        if (a.first != null && a.first != now)
          Text(t('deadline.first', {'date': a.first}), style: style),
        if (a.suggested case final date?)
          Text(
            t('deadline.suggested', {
              'name': name(a.suggestedBy),
              'date': date,
            }),
            style: style,
          ),
        if (a.note.isNotEmpty)
          Text(t('deadline.reason', {'note': a.note}), style: style),
        if (widget.canWrite)
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space2,
            children: [
              if (a.answer == 'agree')
                button(
                  t('deadline.agree', {'date': now}),
                  () => _answer('agree', now!),
                  primary: true,
                ),
              if (a.answer == 'decide')
                button(
                  t('deadline.accept', {'date': a.suggested}),
                  () => _answer('accept', a.suggested!),
                  primary: true,
                ),
              if (a.suggested != null && (a.answer == 'decide' || mine))
                button(
                  a.answer != 'decide'
                      ? t('deadline.takeBack')
                      : now == null
                      ? t('deadline.decline')
                      : t('deadline.keep', {'date': now}),
                  () => _answer('decline', a.suggested!),
                ),
              if (!a.maySet && a.suggested == null)
                button(t('deadline.suggest'), _suggest),
            ],
          ),
      ],
    );
  }
}

/// A task's date in its details: the day, how close it is and where it stands.
class DeadlineDetail extends StatefulWidget {
  const DeadlineDetail({super.key, required this.node, this.onReload});

  final RoadmapNode node;

  /// Reloads whatever opened the details, after an answer.
  final Future<void> Function()? onReload;

  @override
  State<DeadlineDetail> createState() => _DeadlineDetailState();
}

class _DeadlineDetailState extends State<DeadlineDetail> {
  late var _node = widget.node;

  @override
  void didUpdateWidget(DeadlineDetail old) {
    super.didUpdateWidget(old);
    if (old.node != widget.node) _node = widget.node;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Cobalt.space1,
    children: [
      if (_node.deadline case final date?)
        Wrap(
          spacing: Cobalt.space2,
          runSpacing: Cobalt.space1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(isoDate(date), style: Theme.of(context).textTheme.bodyMedium),
            if (_node.daysLeft case final days? when days <= 7)
              DueChip(daysLeft: days, date: date),
          ],
        ),
      if (_node.agreement case final agreement?)
        DeadlineAnswer(
          nodeId: _node.id,
          deadline: _node.deadline,
          agreement: agreement,
          canWrite: _node.canWrite,
          onAnswered: (node) async {
            if (mounted) setState(() => _node = node);
            await widget.onReload?.call();
          },
        ),
    ],
  );
}

/// On a task whose date waits for the reader's answer.
class DeadlineMark extends StatelessWidget {
  const DeadlineMark(this.agreement, {super.key});

  final DeadlineAgreement? agreement;

  @override
  Widget build(BuildContext context) {
    if ((agreement?.answer ?? '').isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: Cobalt.space2),
      child: Tooltip(
        message: context.watch<Appearance>().t('deadline.mark'),
        child: Icon(
          Icons.event_available_outlined,
          size: 16,
          color: Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }
}
