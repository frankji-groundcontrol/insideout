import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import 'dashboard_data.dart';
import 'home_history_section.dart';
import 'home_start_card.dart';
import 'home_summary_strip.dart';
import 'home_workspace_column.dart';

/// Clears the top-right utility block on the field.
const double _topInset = 72;

/// Action-first Dashboard: header + live summary strip + balanced 2-column
/// row, Start here over the scrollable Recent history | Workspaces, so neither
/// column leaves dead space.
class HomeField extends StatelessWidget {
  const HomeField({
    super.key,
    required this.workspaces,
    required this.summary,
    required this.onCreate,
    required this.onJoin,
    required this.onOpen,
    required this.onOpenIdeas,
    required this.onOpenPrd,
    required this.onOpenProject,
    required this.onCapture,
    this.onRetry,
    this.bookmarks,
    this.myWork,
  });

  final Widget? bookmarks;
  final Widget? myWork;
  final List<Workspace> workspaces;
  final DashboardSummary summary;
  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final void Function(Workspace w) onOpen;
  final void Function(String workspaceId) onOpenIdeas;
  final void Function(String prdId) onOpenPrd;
  final void Function(String projectId) onOpenProject;
  final VoidCallback onCapture;

  /// Reads everything again, offered when a part could not be read.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= Cobalt.bpWide;
    final stacked = width < Cobalt.bpNarrow;
    final hPad = width >= Cobalt.bpDesk
        ? Cobalt.space8
        : wide
        ? Cobalt.space6
        : Cobalt.space4;
    final firstWs = workspaces.isEmpty ? null : workspaces.first;

    final heading = Text(
      l10n.t('nav.dashboard'),
      style: theme.textTheme.headlineLarge,
    );
    final capture = BlockButton(
      label: l10n.t('home.captureIdea'),
      icon: Icons.arrow_forward,
      size: BlockButtonSize.lg,
      expand: stacked,
      onPressed: onCapture,
    );
    // With a read failed, "Capture your first idea" may be plain wrong.
    final startCard = summary.failed.isNotEmpty && !summary.hasNext
        ? null
        : HomeStartCard(
            workspaces: workspaces,
            summary: summary,
            onCreateWorkspace: onCreate,
            onCapture: onCapture,
            onOpenWorkspace: onOpen,
            onOpenIdeas: onOpenIdeas,
            onOpenPrd: onOpenPrd,
            onOpenProject: onOpenProject,
          );
    final history = HomeHistorySection(
      summary: summary,
      showWorkspace: workspaces.length > 1,
      onOpenProject: onOpenProject,
      onOpenPrd: onOpenPrd,
      onOpenIdeas: onOpenIdeas,
    );
    final wsColumn = HomeWorkspaceColumn(
      workspaces: workspaces,
      summary: summary,
      onOpen: onOpen,
      onOpenIdeas: onOpenIdeas,
      onJoin: onJoin,
      onCreate: onCreate,
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            hPad,
            _topInset,
            hPad,
            ProductDock.clearance,
          ),
          children: [
            if (stacked)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  heading,
                  const SizedBox(height: Cobalt.space4),
                  capture,
                ],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: Cobalt.space4),
                  capture,
                ],
              ),
            const SizedBox(height: Cobalt.space6),
            if (summary.partial) ...[
              Row(
                children: [
                  Expanded(child: BlockBanner(message: l10n.t('home.partial'))),
                  const SizedBox(width: Cobalt.space3),
                  BlockButton(
                    label: l10n.t('common.retry'),
                    icon: Icons.refresh,
                    size: BlockButtonSize.sm,
                    variant: BlockButtonVariant.secondary,
                    onPressed: onRetry,
                  ),
                ],
              ),
              const SizedBox(height: Cobalt.space4),
            ],
            HomeSummaryStrip(
              summary: summary,
              onTapIdeas: firstWs == null
                  ? onCreate
                  : () => onOpenIdeas(firstWs.id),
              onTapPrds: summary.latestPrd != null
                  ? () => onOpenPrd(summary.latestPrd!.id)
                  : firstWs == null
                  ? onCreate
                  : () => onOpen(firstWs),
              onTapProjects: firstWs == null ? onCreate : () => onOpen(firstWs),
              onTapAttention: summary.quietProject != null
                  ? () => onOpenProject(summary.quietProject!.id)
                  : summary.attentionCount > 0
                  ? () => context.go('/my-work?view=date')
                  : firstWs == null
                  ? onCreate
                  : () => onOpen(firstWs),
            ),
            const SizedBox(height: Cobalt.space6),
            if (wide) ...[
              ?bookmarks,
              ?myWork,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The history fills the left side, however long the list of
                  // workspaces on the right grows.
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ?startCard,
                        if (startCard != null)
                          const SizedBox(height: Cobalt.space6),
                        history,
                      ],
                    ),
                  ),
                  const SizedBox(width: Cobalt.space6),
                  Expanded(flex: 2, child: wsColumn),
                ],
              ),
            ] else ...[
              ?bookmarks,
              ?myWork,
              if (startCard != null) ...[
                startCard,
                const SizedBox(height: Cobalt.space6),
              ],
              wsColumn,
              const SizedBox(height: Cobalt.space6),
              history,
            ],
          ],
        ),
      ),
    );
  }
}
