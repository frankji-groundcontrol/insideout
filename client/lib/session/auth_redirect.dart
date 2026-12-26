const publicAuthLocations = {
  '/',
  '/login',
  '/register',
  '/forgot-password',
  '/reset-password',
  '/magic-link',
};

/// Shipped auth gate used by [buildRouter]. Returns a new location or null.
/// [location] is the whole address inside the app; a page that needs a login
/// is remembered in `from`. [unreachable] means a stored login could not be
/// checked: the page then says so at its own address.
String? authRedirect({
  required bool ready,
  required bool signedIn,
  required String location,
  bool unreachable = false,
}) {
  if (!ready) return null;
  final path = Uri.parse(location).path;
  if (!signedIn && !publicAuthLocations.contains(path)) {
    if (unreachable) return null;
    return location == '/dashboard'
        ? '/login'
        : '/login?from=${Uri.encodeQueryComponent(location)}';
  }
  if (signedIn && (path == '/login' || path == '/register')) {
    return afterSignIn(Uri.parse(location));
  }
  return null;
}

/// Where signing in at [at] leads: the page of this app that `from` names, else
/// the dashboard. Anyone can write a link, so nothing but a path is taken.
String afterSignIn(Uri? at) => pageOfApp(at?.queryParameters['from']);

/// [from] when it is a page of this app behind the login, else the dashboard.
String pageOfApp(String? from) {
  from ??= '';
  final uri = Uri.tryParse(from);
  final inApp =
      uri != null &&
      !uri.hasScheme &&
      !uri.hasAuthority &&
      from.startsWith('/') &&
      !from.contains(r'\') &&
      !publicAuthLocations.contains(uri.path);
  return inApp ? from : '/dashboard';
}
