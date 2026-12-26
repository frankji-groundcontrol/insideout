import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';

/// One suggested change in words: what it does, what it sets, why, and what
/// that rests on.
class PlanChangeRow extends StatelessWidget {
  const PlanChangeRow({
    super.key,
    required this.list,
    required this.change,
    required this.node,
    required this.ticked,
    required this.onTick,
    this.problem,
  });

  final ChangeList list;
  final PlanChange change;

  /// The task as it is now, where the page has loaded it.
  final RoadmapNode? node;
  final bool ticked;
  final ValueChanged<bool>? onTick;

  /// The code of what stands against it.
  final String? problem;

  String _name(TFn t, String id) => list.nameOf(id) ?? t('plan.hiddenTask');

  String _what(TFn t) {
    final task = change.action == 'add'
        ? change.title ?? ''
        : _name(t, change.taskId);
    final top = change.parentId.isEmpty;
    final other = switch (change.action) {
      'wait' || 'unwait' => _name(t, change.onId),
      _ => top ? '' : _name(t, change.parentId),
    };
    return t(
      switch (change.action) {
        'add' => top ? 'plan.addTop' : 'plan.add',
        'move' => top ? 'plan.moveTop' : 'plan.move',
        'wait' => 'plan.wait',
        'unwait' => 'plan.unwait',
        'remove' => 'plan.remove',
        _ => 'plan.edit',
      },
      {'task': task, 'other': other},
    );
  }

  /// The fields it sets, each with what stands there now.
  List<({String field, String to, String now})> _fields(TFn t) {
    final now = node;
    String date(String? d) => d == null || d.isEmpty ? '' : isoDate(d);
    String status(String? s) => s == null ? '' : t('roadmap.status.$s');
    ({String field, String to, String now})? line(
      String key,
      String? to,
      String? from,
    ) => to == null || to == from
        ? null
        : (
            field: t(key),
            to: to.isEmpty ? t('plan.nothing') : to,
            now: from ?? '',
          );

    final owner = change.ownerId;
    final section = change.prdSection;
    return [
      ?line(
        'plan.title',
        change.action == 'edit' ? change.title : null,
        now?.title,
      ),
      ?line('plan.status', _or(change.status, status), status(now?.status)),
      ?line('plan.date', _or(change.deadline, date), date(now?.deadline)),
      ?line(
        'plan.person',
        owner == null || owner.isEmpty
            ? owner
            : list.people[owner] ?? t('plan.someone'),
        now?.ownerName,
      ),
      ?line('plan.acceptance', change.acceptance, now?.acceptance),
      ?line('plan.description', change.description, now?.description),
      // An edit that names the task's own section says it fits the new text.
      ?line(
        'plan.section',
        section == null || section.isEmpty ? null : t('prd.sections.$section'),
        now?.prd == null ? null : t('prd.sections.${now!.prd!.section}'),
      ),
    ];
  }

  static String? _or(String? value, String Function(String?) show) =>
      value == null ? null : show(value);

  String _source(TFn t) {
    final s = change.source;
    final quote = s['quote'] as String? ?? '';
    return switch (s['kind']) {
      'prd' => t('plan.fromPrd', {
        'section': t('prd.sections.${s['section']}'),
        'quote': quote,
      }),
      'task' => t('plan.fromTask', {
        'task': _name(t, s['taskId'] as String? ?? ''),
      }),
      // Only the coach's chat is on record to look the words up in.
      _ => t(s['checked'] == true ? 'plan.youSaid' : 'plan.agentSays', {
        'quote': quote,
      }),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: Cobalt.of(context).fgMuted);
    final wrong = problem;
    return MergeSemantics(
      child: Semantics(
        checked: ticked,
        child: InkWell(
          onTap: onTick == null ? null : () => onTick!(!ticked),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                ticked ? Icons.check_box : Icons.check_box_outline_blank,
                color: ticked
                    ? Cobalt.of(context).brand
                    : Cobalt.of(context).fgMuted,
              ),
              const SizedBox(width: Cobalt.space2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Cobalt.space1,
                  children: [
                    Text(_what(t), style: text.titleSmall),
                    Text(change.reason, style: text.bodyMedium),
                    Text(_source(t), style: muted),
                    for (final f in _fields(t)) ...[
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${f.field}: ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(text: f.to),
                          ],
                        ),
                        style: text.bodyMedium,
                      ),
                      if (f.now.isNotEmpty)
                        Text(t('plan.now', {'now': f.now}), style: muted),
                    ],
                    if (wrong != null)
                      Text(
                        localizedError(
                          ApiException('', status: 409, code: wrong),
                          t,
                        ),
                        style: text.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
