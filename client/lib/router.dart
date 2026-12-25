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
  '/workspace/:id': (c, s) => WorkspacePage(id: s.pathParameters['id']!),
  '/workspace/:id/ideas': (c, s) =>
      IdeasPage(workspaceId: s.pathParameters['id']!),
  '/workspace/:id/settings': (c, s) =>
      SettingsPage(workspaceId: s.pathParameters['id']!),
  '/projects/:id': (c, s) => ProjectPage(id: s.pathParameters['id']!),
  '/projects/:id/roadmap': (c, s) => RoadmapPage(
    projectId: s.pathParameters['id']!,
    view: s.uri.queryParameters['view'],
    ask: s.uri.queryParameters['ask'],
  ),
  // go_router keys a page by route pattern; key by node id so moving
  // between opened nodes builds a fresh page instead of keeping the old tree.
  '/projects/:id/roadmap/:nodeId': (c, s) => RoadmapPage(
    key: ValueKey(s.pathParameters['nodeId']),
    projectId: s.pathParameters['id']!,
    rootId: s.pathParameters['nodeId']!,
    view: s.uri.queryParameters['view'],
  ),
  // Keyed by PRD: the coach links one PRD to another, and an unkeyed page would
  // keep showing the first.
  '/prd/:id': (c, s) => PrdPage(
    key: ValueKey(s.pathParameters['id']),
    id: s.pathParameters['id']!,
    section: s.uri.queryParameters['section'],
  ),
  '/prd/:id/revisions': (c, s) => RevisionsPage(prdId: s.pathParameters['id']!),
  '/prd/:id/versions': (c, s) => VersionsPage(prdId: s.pathParameters['id']!),
  '/prd/:id/view': (c, s) => AudienceViewPage(prdId: s.pathParameters['id']!),
  '/prd/:id/export': (c, s) => ExportPage(prdId: s.pathParameters['id']!),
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
