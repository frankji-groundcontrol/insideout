import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import 'versions_gap_text.dart';

/// One readiness gap: a square mark (never a dot), the section and the reason.
/// The raw priority never reaches the page.
class GapLine extends StatelessWidget {
  const GapLine({super.key, required this.gap, required this.audience});

  final ReadinessGap gap;
  final String audience;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final palette = Cobalt.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: Cobalt.space2,
            height: Cobalt.space2,
            margin: const EdgeInsets.only(
              top: Cobalt.space2,
              right: Cobalt.space2,
            ),
            color: gap.priority == 'must_clarify_now'
                ? palette.brand
                : palette.strokeStrong,
          ),
          Expanded(
            child: Text(
              '${l10n.t('prd.sections.${gap.section}')} — ${gapReason(l10n, audience, gap)}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
