import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../features/prd/unsaved_edits.dart';
import '../session/appearance.dart';
import '../theme/block_chrome.dart';
import '../theme/cobalt.dart';
import '../theme/cobalt_theme.dart';
import 'loop_focus.dart';

/// Resolves the logical parent route for [path] when `go_router` has no
/// history to pop (most internal links use `context.go`).
String parentRouteFor(String path, {String? workspaceId}) {
  final prdChild = RegExp(
    r'^/prd/([^/]+)/(?:revisions|versions|view|export)$',
  ).firstMatch(path);
  if (prdChild != null) return '/prd/${prdChild.group(1)}';
  if (RegExp(r'^/prd/[^/]+$').hasMatch(path)) {
    return workspaceId != null ? '/workspace/$workspaceId' : '/dashboard';
  }
  final roadmapNode = RegExp(
    r'^/projects/([^/]+)/roadmap/[^/]+$',
  ).firstMatch(path);
  if (roadmapNode != null) return '/projects/${roadmapNode.group(1)}/roadmap';
  final roadmap = RegExp(r'^/projects/([^/]+)/roadmap$').firstMatch(path);
  if (roadmap != null) return '/projects/${roadmap.group(1)}';
  if (RegExp(r'^/projects/[^/]+$').hasMatch(path)) {
    return workspaceId != null ? '/workspace/$workspaceId' : '/dashboard';
  }
  final wsChild = RegExp(
    r'^/workspace/([^/]+)/(?:ideas|settings)$',
  ).firstMatch(path);
  if (wsChild != null) return '/workspace/${wsChild.group(1)}';
  return '/dashboard';
}

/// Top-left Back + Dashboard block mirroring the top-right utility dock.
/// Hidden on `/dashboard`, `/`, and when no [GoRouter] is present.
class AppNavBlock extends StatelessWidget {
  const AppNavBlock({super.key});

  /// True when the current signed-in route should show Back + Dashboard.
  static bool visibleFor(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return false;
    final path = GoRouterState.of(context).uri.path;
    return path != '/' && path != '/dashboard';
  }

  Future<void> _goBack(BuildContext context, GoRouter router) async {
    if (!await mayLeaveEdits(context)) return;
    if (!context.mounted) return;
    if (router.canPop()) {
      router.pop();
      return;
    }
    final path = GoRouterState.of(context).uri.path;
    final focus = context.read<LoopFocus>();
    router.go(parentRouteFor(path, workspaceId: focus.workspaceId));
  }

  Future<void> _goDashboard(BuildContext context, GoRouter router) async {
    if (!await mayLeaveEdits(context)) return;
    if (!context.mounted) return;
    router.go('/dashboard');
  }

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return const SizedBox.shrink();
    final path = GoRouterState.of(context).uri.path;
    if (path == '/' || path == '/dashboard') return const SizedBox.shrink();
    final appearance = context.watch<Appearance>();
    final palette = Cobalt.of(context);
    final phone = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow;
    final gap = phone ? Cobalt.space1 : Cobalt.space2;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(Cobalt.space3, gap, 0, gap),
        child: Container(
          padding: const EdgeInsets.all(Cobalt.space1),
          decoration: BoxDecoration(
            color: palette.surfaceRaised.withValues(alpha: 0.95),
            border: Border.all(
              color: palette.strokeSubtle,
              width: Cobalt.borderContainer,
            ),
            boxShadow: cast(Theme.of(context).brightness),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BlockIconButton(
                roomy: phone,
                tooltip: appearance.t('nav.back'),
                onPressed: () => _goBack(context, router),
                icon: Icons.arrow_back,
              ),
              const SizedBox(width: Cobalt.space1),
              BlockIconButton(
                roomy: phone,
                tooltip: appearance.t('nav.dashboard'),
                onPressed: () => _goDashboard(context, router),
                icon: Icons.home_outlined,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
