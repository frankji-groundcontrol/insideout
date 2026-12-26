import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import 'deadlines_page.dart' show DeadlineRow;

/// The dates that wait for the reader's word: the first few, the rest behind
/// "Show all", and one button for all the dates one person gave.
class DeadlineAnswers extends StatefulWidget {
  const DeadlineAnswers({
    super.key,
    required this.items,
    required this.onOpen,
    required this.onAnswered,
  });

  final List<DeadlineItem> items;
  final void Function(DeadlineItem item) onOpen;
  final Future<void> Function() onAnswered;

  static const _first = 2; // what stands below stays on the screen

  @override
  State<DeadlineAnswers> createState() => _DeadlineAnswersState();
}

class _DeadlineAnswersState extends State<DeadlineAnswers> {
  var _all = false;
  var _busy = false;

  /// The dates to agree to, by who gave them, where one tap spares some.
  Iterable<List<DeadlineItem>> get _groups {
    final by = <String, List<DeadlineItem>>{};
    for (final i in widget.items) {
      final giver = i.agreement?.byId;
      if (i.answer == 'agree' && giver != null) (by[giver] ??= []).add(i);
    }
    return by.values.where((g) => g.length > 1);
  }

  Future<void> _agree(List<DeadlineItem> items, String label) async {
    final t = context.read<Appearance>().t;
    final api = context.read<Session>().api;
    final alerts = context.read<AlertsController?>();
    final sure = await showBlockConfirm(
      context: context,
      title: label,
      message: t('deadline.agreeAllHint'),
      confirmText: t('deadline.agreeAllYes'),
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    await guardWrite(context, () async {
      for (final i in items) {
        await api.answerDeadline(i.id, 'agree', isoDate(i.deadline!));
      }
    }, failedKey: 'deadline.agreeAllStopped');
    // Also after a failure: some of them may be agreed.
    await widget.onAnswered();
    await alerts?.refresh();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final items = widget.items;
    Widget button(String label, VoidCallback? onPressed, {bool busy = false}) =>
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: IntrinsicWidth(
            child: BlockButton(
              label: label,
              expand: true,
              busy: busy,
              size: BlockButtonSize.sm,
              variant: BlockButtonVariant.secondary,
              onPressed: onPressed,
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in _groups)
          Padding(
            padding: const EdgeInsets.only(bottom: Cobalt.space2),
            child: Builder(
              builder: (_) {
                final by = g.first.agreement!.by;
                final label = t('deadline.agreeAll', {
                  'n': g.length,
                  'name': by.isEmpty ? t('roadmap.someone') : by,
                });
                return button(
                  label,
                  _busy ? null : () => _agree(g, label),
                  busy: _busy,
                );
              },
            ),
          ),
        for (final i in _all ? items : items.take(DeadlineAnswers._first))
          DeadlineRow(
            key: ValueKey(i.id),
            item: i,
            onOpen: () => widget.onOpen(i),
            onAnswered: (_) => widget.onAnswered(),
          ),
        if (items.length > DeadlineAnswers._first)
          button(
            _all
                ? t('home.myWork.showFewer')
                : t('home.myWork.showAll', {'n': items.length}),
            () => setState(() => _all = !_all),
          ),
      ],
    );
  }
}
