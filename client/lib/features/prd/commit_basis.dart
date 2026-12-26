import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';

/// The topics every PRD should settle (client/coach_agent/src/guide.js), in the
/// order they are shown.
const coachTopics = [
  'who',
  'problem',
  'today',
  'goal',
  'risk',
  'limit',
  'notNow',
  'whyNow',
];

/// The marks of client/coach_agent/src/checks.js.
final _gap = RegExp('OPEN QUESTION|ASSUMPTION|待确认|假设|待定', caseSensitive: false);

/// What the version about to be committed rests on: what is still open, and
/// folded below it what the person told the coach. It informs and never blocks.
class CommitBasis extends StatefulWidget {
  const CommitBasis({super.key, required this.prdId});

  final String prdId;

  @override
  State<CommitBasis> createState() => _CommitBasisState();
}

class _CommitBasisState extends State<CommitBasis> {
  PrdCoaching coaching = const PrdCoaching();
  int gaps = 0;
  bool shown = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    try {
      final (told, prd) = await (
        api.prdCoaching(widget.prdId),
        api.getPrd(widget.prdId),
      ).wait;
      if (!mounted) return;
      setState(() {
        coaching = told;
        gaps = prd.sections.values
            .expand((text) => text.split('\n'))
            .where(_gap.hasMatch)
            .length;
      });
    } catch (_) {
      // The form works without it.
    }
  }

  /// What is still open, one line each.
  List<String> _open(TFn t, Set<String> settled) {
    final topics = coachTopics.where((x) => !settled.contains(x));
    final unknown = {
      for (final f in coaching.facts)
        if (f.kind == 'unknown' &&
            !settled.contains(f.topic) &&
            !coachTopics.contains(f.topic))
          f.topic,
    };
    return [
      if (settled.isNotEmpty && topics.isNotEmpty)
        t('versions.basisOpen', {
          'topics': topics.map((x) => t('coach.topic.$x')).join(', '),
        }),
      if (unknown.isNotEmpty) t('versions.basisUnknown', {'n': unknown.length}),
      if (gaps > 0) t('versions.basisGaps', {'n': gaps}),
      if (coaching.findings.isNotEmpty)
        t('versions.basisFindings', {'n': coaching.findings.length}),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final said = coaching.facts.where((f) => f.kind == 'said').toList();
    final t = context.watch<Appearance>().t;
    final open = _open(t, {for (final f in said) f.topic});
    if (said.isEmpty && open.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (open.isNotEmpty)
            BlockBanner(tone: BlockTone.info, message: open.join('\n')),
          if (said.isNotEmpty) ...[
            const SizedBox(height: Cobalt.space2),
            MergeSemantics(
              child: Semantics(
                expanded: shown,
                child: BlockButton(
                  label: t('versions.basis'),
                  variant: BlockButtonVariant.ghost,
                  size: BlockButtonSize.sm,
                  trailingIcon: shown ? Icons.expand_less : Icons.expand_more,
                  onPressed: () => setState(() => shown = !shown),
                ),
              ),
            ),
          ],
          if (shown)
            for (final f in _inOrder(said))
              Padding(
                padding: const EdgeInsets.only(top: Cobalt.space2),
                child: Text(
                  coachTopics.contains(f.topic)
                      ? '${t('coach.topic.${f.topic}')}: ${f.text}'
                      : f.text,
                ),
              ),
        ],
      ),
    );
  }

  /// The common topics first, then what this kind of product adds.
  static List<PrdFact> _inOrder(List<PrdFact> said) => [
    for (final topic in coachTopics) ...said.where((f) => f.topic == topic),
    ...said.where((f) => !coachTopics.contains(f.topic)),
  ];
}
