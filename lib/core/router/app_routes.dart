/// Every screen reachable through the router.
///
/// The single source of truth for route paths and names: navigate with
/// `context.goNamed(AppRoute.map.name)`, never with a raw string.
enum AppRoute {
  /// Shown while the session and the profile are being resolved.
  splash('/splash'),
  auth('/auth'),
  onboarding('/onboarding'),
  map('/map'),
  settings('/settings');

  const AppRoute(this.path);

  final String path;
}
