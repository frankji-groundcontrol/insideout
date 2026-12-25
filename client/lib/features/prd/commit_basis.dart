import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';

/// The topics every PRD should settle (client/coach_agent/src/guide.js), in the
/// order they are shown.
const coachTopics = [
  'who',
  'problem',
  'today',
  'whyNow',
  'goal',
  'notNow',
  'risk',
  'limit',
];

final _gap = RegExp('OPEN QUESTION|ASSUMPTION', caseSensitive: false);

/// What the version about to be committed rests on: what the person told the
/// coach, what they never settled, and the gaps marked in the text. It informs
/// and never blocks; without coach facts there is nothing to show.
class CommitBasis extends StatefulWidget {
  const CommitBasis({super.key, required this.prdId});

  final String prdId;

  @override
  State<CommitBasis> createState() => _CommitBasisState();
}

class _CommitBasisState extends State<CommitBasis> {
  List<PrdFact> facts = const [];
  int gaps = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    try {
      final (coaching, prd) = await (
        api.prdCoaching(widget.prdId),
        api.getPrd(widget.prdId),
      ).wait;
      if (!mounted) return;
      setState(() {
        facts = coaching.facts;
        gaps = prd.sections.values
            .expand((text) => text.split('\n'))
            .where(_gap.hasMatch)
            .length;
      });
    } catch (_) {
      // The form works without it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final said = facts.where((f) => f.kind == 'said').toList();
    if (said.isEmpty) return const SizedBox.shrink();
    final t = context.watch<Appearance>().t;
    final settled = {for (final f in said) f.topic};
    final open = coachTopics.where((x) => !settled.contains(x));
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('versions.basis'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final topic in coachTopics)
            for (final f in said.where((f) => f.topic == topic))
              Padding(
                padding: const EdgeInsets.only(top: Cobalt.space2),
                child: Text('${t('coach.topic.$topic')}: ${f.text}'),
              ),
          if (open.isNotEmpty || gaps > 0) ...[
            const SizedBox(height: Cobalt.space3),
            BlockBanner(
              tone: BlockTone.info,
              message: [
                if (open.isNotEmpty)
                  t('versions.basisOpen', {
                    'topics': open.map((x) => t('coach.topic.$x')).join(', '),
                  }),
                if (gaps > 0) t('versions.basisGaps', {'n': gaps}),
              ].join('\n'),
            ),
          ],
        ],
      ),
    );
  }
}
