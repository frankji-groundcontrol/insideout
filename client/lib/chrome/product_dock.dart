import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../session/appearance.dart';
import '../theme/cobalt.dart';
import '../theme/cobalt_theme.dart';
import '../widgets/pressable_block.dart';
import 'loop_focus.dart';

part 'product_dock_button.dart';

enum DockItem { capture, ideas, version, commit, roadmap, evidence }

/// Where a dock tap can go right now. A null path means the item lacks the
/// id it needs and renders disabled instead of bouncing to the dashboard;
/// `pulse` means the destination is already on screen and the tap asks the
/// page for a scroll-highlight.
typedef _DockTarget = ({String? path, bool pulse});

/// Lock chrome E — floating block dock. No left rail at any breakpoint.
///
/// Items that lack the id they need (cold focus) render disabled rather
/// than silently re-routing to the dashboard. Below [_labeledMinWidth]
/// items collapse to icons so all six stay visible and tappable; labels
/// live on in tooltips and semantics.
class ProductDock extends StatelessWidget {
  const ProductDock({super.key});

  static const height = 88.0;

  /// Room a scrolling body leaves below its content so the last row clears
  /// the floating dock. Pages pad with this instead of guessing the sum.
  static const clearance = height + Cobalt.space10 + Cobalt.space4;

  /// The labeled dock needs about this much width; below it items show icons
  /// only so the body can never blow out a narrow surface (W3-N1).
  static const _labeledMinWidth = 560.0;

  /// Room for the longer "Unfinished: Commit" too; below it the amber square
  /// alone says so.
  static const _wideMinWidth = 840.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final current = _current(GoRouterState.of(context).uri.path);
    final focus = context.watch<LoopFocus>();
    if (focus.nothingYet) return const SizedBox.shrink();
    final unfinished = _firstUnfinished(focus);
    final palette = Cobalt.of(context);
    final brightness = Theme.of(context).brightness;

    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(
        Cobalt.space4,
        0,
        Cobalt.space4,
        Cobalt.space4,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1.0,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < _labeledMinWidth;
            // Narrow cap: a long unfinished label cannot stretch the pill
            // to the viewport edge. Phones get icons only.
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: narrow ? 360 : double.infinity,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: palette.brand,
                  borderRadius: BorderRadius.circular(Cobalt.radiusPill),
                  border: Border.all(
                    color: castShadowColor(brightness),
                    width: Cobalt.borderContainer,
                  ),
                  boxShadow: cast(brightness),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Cobalt.space3,
                    vertical: Cobalt.space2,
                  ),
                  // Six icons are 12px too wide for a 360px phone.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final item in DockItem.values)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Cobalt.space1,
                            ),
                            child: Builder(
                              builder: (context) {
                                final target = _target(context, item);
                                final enabled =
                                    target.path != null || target.pulse;
                                return _DockButton(
                                  item: item,
                                  selected: item == current,
                                  unfinished:
                                      item == unfinished && item != current,
                                  enabled: enabled,
                                  iconOnly: narrow,
                                  label: l10n.t(_labelKey(item)),
                                  spellUnfinished:
                                      constraints.maxWidth >= _wideMinWidth,
                                  unfinishedLabel: l10n.t('dock.unfinished', {
                                    'step': l10n.t(_labelKey(item)),
                                  }),
                                  onTap: enabled
                                      ? () => _activate(context, item)
                                      : null,
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static String _labelKey(DockItem item) => switch (item) {
    DockItem.capture => 'dock.capture',
    DockItem.ideas => 'dock.ideas',
    DockItem.version => 'dock.version',
    DockItem.commit => 'dock.commit',
    DockItem.roadmap => 'dock.roadmap',
    DockItem.evidence => 'dock.evidence',
  };

  static DockItem? _current(String path) {
    if (path.contains('/ideas')) return DockItem.ideas;
    if (path.contains('/versions')) return DockItem.commit;
    if (path.contains('/roadmap')) return DockItem.roadmap;
    if (path.startsWith('/prd/')) return DockItem.version;
    if (path.startsWith('/projects/')) return DockItem.evidence;
    return null;
  }

  /// First earlier step the loop has not finished. A working version with no
  /// human commit leaves Commit unfinished, ahead of the roadmap and evidence.
  static DockItem? _firstUnfinished(LoopFocus focus) {
    if (focus.prdCommitted == false) return DockItem.commit;
    return null;
  }

  /// The project the current route is already on, so a step with no remembered
  /// id stays here instead of dropping to the dashboard.
  static String? _projectOnRoute(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    final match = RegExp(r'^/projects/([^/]+)').firstMatch(path);
    return match?.group(1);
  }

  /// The workspace the current route is already on, so Capture/Ideas target
  /// the workspace being viewed rather than a stale remembered one.
  static String? _workspaceOnRoute(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    final match = RegExp(r'^/workspace/([^/]+)').firstMatch(path);
    return match?.group(1);
  }

  /// The PRD the current route is already on (desk, versions, revisions,
  /// view, export), so a deep link or refresh works before any page has
  /// seeded LoopFocus with the id.
  static String? _prdOnRoute(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    final match = RegExp(r'^/prd/([^/]+)').firstMatch(path);
    return match?.group(1);
  }

  static _DockTarget _target(BuildContext context, DockItem item) {
    final focus = context.read<LoopFocus>();
    final location = GoRouterState.of(context).uri.path;
    final workspace = _workspaceOnRoute(context) ?? focus.workspaceId;
    final project =
        _projectOnRoute(context) ??
        (workspace != null ? focus.projectFor(workspace) : null) ??
        focus.projectId;
    final prd = _prdOnRoute(context) ?? focus.prdId;
    return switch (item) {
      // On the wall itself neither item can navigate anywhere: the tap
      // pulses the wall's capture bar instead of dead-tapping.
      DockItem.capture || DockItem.ideas => (
        path: workspace != null && location != '/workspace/$workspace/ideas'
            ? '/workspace/$workspace/ideas'
            : null,
        pulse: workspace != null && location == '/workspace/$workspace/ideas',
      ),
      // Both ride to the versions route; from there Version leads back to the
      // working text, and Commit is where the person already is.
      DockItem.version || DockItem.commit => (
        path: switch (prd) {
          null => null,
          final id when location != '/prd/$id/versions' => '/prd/$id/versions',
          final id when item == DockItem.version => '/prd/$id',
          _ => null,
        },
        pulse: false,
      ),
      DockItem.roadmap => (
        path: project != null ? '/projects/$project/roadmap' : null,
        pulse: false,
      ),
      DockItem.evidence => (
        path: project != null && location != '/projects/$project'
            ? '/projects/$project'
            : null,
        pulse: project != null && location == '/projects/$project',
      ),
    };
  }

  static void _activate(BuildContext context, DockItem item) {
    final (:path, :pulse) = _target(context, item);
    if (pulse) {
      // Already on the destination: no re-push, ask the page to
      // scroll-highlight instead — the evidence section, or the capture
      // bar when the ideas wall is the destination on screen.
      final focus = context.read<LoopFocus>();
      if (item == DockItem.capture || item == DockItem.ideas) {
        focus.pulseIdeas();
      } else {
        focus.pulseEvidence();
      }
      return;
    }
    if (path == null) return; // disabled items never fire
    if (GoRouterState.of(context).uri.path == path) return; // already there
    context.go(path);
  }
}
