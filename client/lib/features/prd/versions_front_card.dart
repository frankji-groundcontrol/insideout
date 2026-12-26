import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import 'versions_commit_details.dart';

/// One committed version: its name, who committed it and when, what it
/// records, and the way to its text. As tall as what it says.
class VersionFrontCard extends StatelessWidget {
  const VersionFrontCard({
    super.key,
    required this.prdId,
    required this.commit,
  });

  final String prdId;
  final PrdCommit commit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final by = commit.committedByName ?? '';
    return FieldCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BlockIconWell(icon: Icons.verified, size: 40, iconSize: 20),
              const SizedBox(width: Cobalt.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(commit.name, style: theme.textTheme.headlineSmall),
                    Text(
                      [
                        l10n.t('prd.revisionN', {'n': commit.revision}),
                        if (by.isNotEmpty) by,
                        timeAgo(commit.createdAt, l10n.t),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          CommitDetails(commit: commit),
          const SizedBox(height: Cobalt.space4),
          BlockButton(
            key: const Key('commit-text'),
            label: l10n.t('versions.readText'),
            icon: Icons.article_outlined,
            variant: BlockButtonVariant.secondary,
            size: BlockButtonSize.sm,
            onPressed: () =>
                context.go('/prd/$prdId/revisions?revision=${commit.revision}'),
          ),
        ],
      ),
    );
  }
}
