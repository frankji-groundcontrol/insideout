part of 'roadmap_page.dart';

/// The chosen view as a part of the page's address.
extension _RoadmapAddress on _RoadmapPageState {
  /// Puts the view in the address, so a reload or a copied link keeps it. It
  /// takes the place of the last one: Back leaves the page.
  void _address() {
    final router = mounted ? GoRouter.maybeOf(context) : null;
    if (router == null || widget.embedded) return;
    final at = GoRouterState.of(context).uri;
    final to = at.replace(
      queryParameters: {...at.queryParametersAll, 'view': _view.name},
    );
    Router.neglect(context, () => router.replace<void>('$to'));
  }
}
