import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/cobalt_theme.dart';
import '../../theme/field_card.dart';
import '../project/project_update_text.dart';
import 'dashboard_data.dart';

/// Unified ledger card merging project updates, PRDs, and ideas newest-first,
/// separated by 1px hairlines inside a bounded pane with a visible scrollbar.
class HomeHistorySection extends StatefulWidget {
  const HomeHistorySection({
    super.key,
    required this.summary,
    required this.showWorkspace,
    required this.onOpenProject,
    required this.onOpenPrd,
    required this.onOpenIdeas,
  });

  final DashboardSummary summary;
  final bool showWorkspace;
  final void Function(String projectId) onOpenProject;
  final void Function(String prdId) onOpenPrd;
  final void Function(String workspaceId) onOpenIdeas;

  @override
  State<HomeHistorySection> createState() => _HomeHistorySectionState();
}

class _HomeHistorySectionState extends State<HomeHistorySection> {
  final _scroll = ScrollController();

  static const _maxLedgerHeight = 340.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final palette = Cobalt.of(context);
    final summary = widget.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.t('home.historyTitle').toUpperCase(),
          style: eyebrow(context),
        ),
        const SizedBox(height: Cobalt.space3),
        if (!summary.loaded)
          const BlockLoading()
        else if (summary.history.isEmpty && summary.failed.isNotEmpty)
          Text(l10n.t('home.partialEmpty'))
        else if (summary.history.isEmpty)
          BlockEmpty(
            icon: Icons.history,
            title: l10n.t('home.historyEmptyTitle'),
            body: l10n.t('home.historyEmptyBody'),
          )
        else
          FieldCard(
            padding: EdgeInsets.zero,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _maxLedgerHeight),
              child: Scrollbar(
                controller: _scroll,
                thumbVisibility: true,
                child: ListView.separated(
                  controller: _scroll,
                  // Else it keeps room for the bottom bar, as a page does.
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  primary: false,
                  itemCount: summary.history.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    thickness: Cobalt.borderDivider,
                    color: palette.strokeSubtle.withValues(alpha: 0.45),
                  ),
                  itemBuilder: (_, i) {
                    final item = summary.history[i];
                    return _HistoryRow(
                      item: item,
                      showWorkspace: widget.showWorkspace,
                      onTap: () => switch (item.kind) {
                        HistoryKind.update => widget.onOpenProject(item.id),
                        HistoryKind.prd => widget.onOpenPrd(item.id),
                        HistoryKind.idea => widget.onOpenIdeas(
                          item.workspaceId,
                        ),
                      },
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.item,
    required this.showWorkspace,
    required this.onTap,
  });

  final DashboardHistoryItem item;
  final bool showWorkspace;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final tagKey = switch (item.kind) {
      HistoryKind.update => 'home.kindProject',
      HistoryKind.prd => 'home.kindPrd',
      HistoryKind.idea => 'home.kindIdea',
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Cobalt.space4,
          vertical: Cobalt.space3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                BlockTag(label: l10n.t(tagKey)),
                const SizedBox(width: Cobalt.space2),
                Expanded(
                  child: Text(
                    item.title,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: Cobalt.space2),
                _statusChip(l10n),
              ],
            ),
            const SizedBox(height: Cobalt.space1),
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (showWorkspace) item.workspaceTitle,
                      if (item.author.isNotEmpty) item.author,
                      if (item.detail.isNotEmpty)
                        item.kind == HistoryKind.update
                            ? updateText(item.detail, l10n.t)
                            : item.detail,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.fgMuted,
                    ),
                  ),
                ),
                const SizedBox(width: Cobalt.space3),
                Text(
                  timeAgo(item.timestamp, l10n.t),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.fgMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(Appearance l10n) {
    return switch (item.kind) {
      HistoryKind.update =>
        item.status == 'quiet'
            ? ShadeChip(label: l10n.t('project.quiet'), tone: ShadeTone.danger)
            : ShadeChip(
                label: l10n.t('project.status.${item.status}'),
                tone: item.status == 'done'
                    ? ShadeTone.done
                    : item.status == 'active'
                    ? ShadeTone.progress
                    : ShadeTone.pending,
              ),
      HistoryKind.prd => ShadeChip(
        label: l10n.t('prd.status.${item.status}'),
        tone: item.status == 'approved'
            ? ShadeTone.done
            : item.status == 'reviewing'
            ? ShadeTone.progress
            : item.status == 'rejected'
            ? ShadeTone.danger
            : ShadeTone.pending,
      ),
      HistoryKind.idea => ShadeChip(
        label: l10n.t('idea.status.${item.status}'),
        tone: ShadeTone.neutral,
      ),
    };
  }
}
