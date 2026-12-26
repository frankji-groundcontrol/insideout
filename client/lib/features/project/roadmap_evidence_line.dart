import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../theme/cobalt.dart';
import '../../widgets/rich_markdown.dart';

/// One piece of evidence: [text], then its day (seen, or committed) and where
/// it comes from, a web address as a link.
class RoadmapEvidenceLine extends StatelessWidget {
  const RoadmapEvidenceLine(
    this.evidence, {
    super.key,
    required this.text,
    required this.style,
  });

  final NodeEvidence evidence;
  final String text;
  final TextStyle? style;

  static final _web = RegExp(r'^https?://[^\s<>]+$');

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall!;
    final source = evidence.sourceUrl;
    final seen = evidence.observedAt ?? '${evidence.committedAt ?? ''}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: style),
        if (seen.isNotEmpty || source.isNotEmpty)
          Wrap(
            spacing: Cobalt.space2,
            children: [
              if (seen.isNotEmpty) Text(isoDate(seen), style: small),
              if (_web.hasMatch(source))
                RichMarkdown('<$source>', style: small)
              else if (source.isNotEmpty)
                Text(source, style: small),
            ],
          ),
      ],
    );
  }
}
