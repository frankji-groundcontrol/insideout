import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/forgot_password_page.dart';
import 'features/auth/login_page.dart';
import 'features/auth/magic_link_page.dart';
import 'features/auth/register_page.dart';
import 'features/auth/reset_password_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/alerts/alerts_page.dart';
import 'features/deadlines/deadlines_page.dart';
import 'features/landing/landing_page.dart';
import 'features/my_work/my_work_page.dart';
import 'features/prd/export_page.dart';
import 'features/prd/prd_page.dart';
import 'features/prd/revisions_page.dart';
import 'features/prd/unsaved_edits.dart';
import 'features/prd/audience_view_page.dart';
import 'features/prd/versions_page.dart';
import 'features/profile/profile_page.dart';
import 'features/project/project_page.dart';
import 'features/project/roadmap_page.dart';
import 'features/workspace/ideas_page.dart';
import 'features/workspace/settings_page.dart';
import 'features/workspace/workspace_page.dart';
import 'session/auth_redirect.dart';
import 'session/session.dart';

/// Current product surfaces. [buildRouter] registers each path from this map.
final productRouteBuilders = <String, GoRouterWidgetBuilder>{
  '/': (c, s) => const LandingPage(),
  '/login': (c, s) => const LoginPage(),
  '/register': (c, s) =>
      RegisterPage(invite: s.uri.queryParameters['invite'] ?? ''),
  '/forgot-password': (c, s) => const ForgotPasswordPage(),
  '/reset-password': (c, s) =>
      ResetPasswordPage(token: s.uri.queryParameters['token'] ?? ''),
  '/magic-link': (c, s) =>
      MagicLinkPage(token: s.uri.queryParameters['token'] ?? ''),
  '/dashboard': (c, s) => const DashboardPage(),
  '/my-work': (c, s) => MyWorkPage(
    view: s.uri.queryParameters['view'],
    taskId: s.uri.queryParameters['task'],
  ),
  '/alerts': (c, s) => const AlertsPage(),
  '/deadlines': (c, s) => DeadlinesPage(
    by: s.uri.queryParameters['by'],
    due: s.uri.queryParameters['due'],
  ),
  '/profile': (c, s) => const ProfilePage(),
  '/workspace/:id': (c, s) => WorkspacePage(
    key: ValueKey(s.pathParameters['id']),
    id: s.pathParameters['id']!,
  ),
  '/workspace/:id/ideas': (c, s) => IdeasPage(
    key: ValueKey(s.pathParameters['id']),
    workspaceId: s.pathParameters['id']!,
  ),
  '/workspace/:id/settings': (c, s) => SettingsPage(
    key: ValueKey(s.pathParameters['id']),
    workspaceId: s.pathParameters['id']!,
  ),
  // Keep the page across filter changes but reset its controller when
  // navigating to another project, subtree or document.
  '/projects/:id': (c, s) =>
      ProjectPage(key: ValueKey(s.uri.path), id: s.pathParameters['id']!),
  '/projects/:id/roadmap': (c, s) => RoadmapPage(
    key: ValueKey(s.uri.path),
    projectId: s.pathParameters['id']!,
    view: s.uri.queryParameters['view'],
    ask: s.uri.queryParameters['ask'],
  ),
  '/projects/:id/roadmap/:nodeId': (c, s) => RoadmapPage(
    key: ValueKey(s.uri.path),
    projectId: s.pathParameters['id']!,
    rootId: s.pathParameters['nodeId']!,
    view: s.uri.queryParameters['view'],
    ask: s.uri.queryParameters['ask'],
  ),
  // Keyed by PRD: the coach links one PRD to another, and an unkeyed page would
  // keep showing the first.
  '/prd/:id': (c, s) => PrdPage(
    key: ValueKey(s.pathParameters['id']),
    id: s.pathParameters['id']!,
    section: s.uri.queryParameters['section'],
  ),
  '/prd/:id/revisions': (c, s) => RevisionsPage(
    key: ValueKey(s.uri.path),
    prdId: s.pathParameters['id']!,
    revision: int.tryParse(s.uri.queryParameters['revision'] ?? ''),
  ),
  '/prd/:id/versions': (c, s) =>
      VersionsPage(key: ValueKey(s.uri.path), prdId: s.pathParameters['id']!),
  '/prd/:id/view': (c, s) => AudienceViewPage(
    key: ValueKey(s.uri.path),
    prdId: s.pathParameters['id']!,
  ),
  '/prd/:id/export': (c, s) =>
      ExportPage(key: ValueKey(s.uri.path), prdId: s.pathParameters['id']!),
};

Iterable<String> get productRoutePaths => productRouteBuilders.keys;

GoRouter buildRouter(Session session) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: session,
    redirect: (context, state) => authRedirect(
      ready: session.ready,
      signedIn: session.isSignedIn,
      location: state.matchedLocation,
    ),
    routes: [
      for (final e in productRouteBuilders.entries)
        GoRoute(
          path: e.key,
          builder: e.value,
          onExit: e.key == '/prd/:id' ? (c, _) => mayLeaveEdits(c) : null,
        ),
    ],
  );
}
