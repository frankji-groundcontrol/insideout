import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_form.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';

/// Where a date stands between its two sides, and what the reader may answer:
/// agree, accept or keep, or suggest another date.
class DeadlineAnswer extends StatelessWidget {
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

  Future<void> _answer(
    BuildContext context,
    String action,
    String date, [
    String note = '',
  ]) async {
    final api = context.read<Session>().api;
    late RoadmapNode node;
    final done = await guardWrite(context, () async {
      node = await api.answerDeadline(nodeId, action, date, note);
    });
    if (done && context.mounted) await onAnswered(node);
  }

  Future<void> _suggest(BuildContext context) async {
    final (date, why) = await pickDeadline(context) ?? (null, '');
    if (date != null && context.mounted) {
      await _answer(context, 'suggest', date, why);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final style = Theme.of(context).textTheme.bodySmall;
    final now = deadline == null ? null : isoDate(deadline!);
    final a = agreement;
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
        onPressed: onPressed,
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
        if (canWrite)
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space2,
            children: [
              if (a.answer == 'agree')
                button(
                  t('deadline.agree', {'date': now}),
                  () => _answer(context, 'agree', now!),
                  primary: true,
                ),
              if (a.answer == 'decide')
                button(
                  t('deadline.accept', {'date': a.suggested}),
                  () => _answer(context, 'accept', a.suggested!),
                  primary: true,
                ),
              if (a.suggested != null && (a.answer == 'decide' || mine))
                button(
                  a.answer != 'decide'
                      ? t('deadline.takeBack')
                      : now == null
                      ? t('deadline.decline')
                      : t('deadline.keep', {'date': now}),
                  () => _answer(context, 'decline', a.suggested!),
                ),
              if (!a.maySet && a.suggested == null)
                button(t('deadline.suggest'), () => _suggest(context)),
            ],
          ),
      ],
    );
  }
}

/// A day and why, for a date that is not the reader's alone to move; null
/// when dismissed.
Future<(String, String)?> pickDeadline(BuildContext context) async {
  final t = context.read<Appearance>().t;
  final today = DateTime.now();
  final day = await showDatePicker(
    context: context,
    initialDate: today.add(const Duration(days: 7)),
    firstDate: today.subtract(const Duration(days: 1)),
    lastDate: today.add(const Duration(days: 365 * 3)),
  );
  if (day == null || !context.mounted) return null;
  final date = isoDate(day.toIso8601String());
  final values = await showBlockForm(
    context: context,
    title: t('deadline.suggestTitle', {'date': date}),
    confirmLabel: t('deadline.send'),
    fields: [
      BlockFormField(label: t('deadline.why'), multiline: true, required: true),
    ],
  );
  return values == null ? null : (date, values.first.trim());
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
        Text(isoDate(date), style: Theme.of(context).textTheme.bodyMedium),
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
