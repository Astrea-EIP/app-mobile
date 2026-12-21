import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:astrea/core/router/app_routes.dart';
import 'package:astrea/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:astrea/features/auth/presentation/bloc/auth_state.dart';
import 'package:astrea/features/auth/presentation/screens/auth_screen.dart';
import 'package:astrea/features/auth/presentation/screens/splash_screen.dart';
import 'package:astrea/features/map/data/repositories/location_repository.dart';
import 'package:astrea/features/map/presentation/screens/map_screen.dart';
import 'package:astrea/features/onboarding/presentation/bloc/profile_bloc.dart';
import 'package:astrea/features/onboarding/presentation/bloc/profile_state.dart';
import 'package:astrea/features/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:astrea/features/settings/presentation/screens/settings_screen.dart';

/// Central navigation of the app.
///
/// Its guard ([redirectFor]) derives the screen to show from the session
/// ([AuthBloc]) and the accessibility profile ([ProfileBloc]), and runs again
/// each time one of them changes: logout or an expired session therefore
/// always lands back on the auth screen without stale routes on the stack.
class AppRouter {
  AppRouter({
    required AuthBloc authBloc,
    required ProfileBloc profileBloc,
    this.minSplashDuration = defaultMinSplashDuration,
  }) : _authBloc = authBloc,
       _profileBloc = profileBloc {
    _splashElapsed.value = minSplashDuration == Duration.zero;
    if (!_splashElapsed.value) {
      _splashTimer = Timer(
        minSplashDuration,
        () => _splashElapsed.value = true,
      );
    }
    _blocsRefresh = _StreamsListenable(<Stream<Object?>>[
      authBloc.stream,
      profileBloc.stream,
    ]);
    config = GoRouter(
      initialLocation: AppRoute.splash.path,
      refreshListenable: Listenable.merge(<Listenable>[
        _blocsRefresh,
        _splashElapsed,
      ]),
      redirect: _redirect,
      routes: <RouteBase>[
        GoRoute(
          path: AppRoute.splash.path,
          name: AppRoute.splash.name,
          builder: (BuildContext context, GoRouterState state) =>
              const SplashScreen(),
        ),
        GoRoute(
          path: AppRoute.auth.path,
          name: AppRoute.auth.name,
          builder: (BuildContext context, GoRouterState state) =>
              const AuthScreen(),
        ),
        GoRoute(
          path: AppRoute.onboarding.path,
          name: AppRoute.onboarding.name,
          builder: (BuildContext context, GoRouterState state) =>
              const OnboardingScreen(),
        ),
        GoRoute(
          path: AppRoute.map.path,
          name: AppRoute.map.name,
          builder: (BuildContext context, GoRouterState state) =>
              MapScreen(locationRepository: context.read<LocationRepository>()),
        ),
        GoRoute(
          path: AppRoute.settings.path,
          name: AppRoute.settings.name,
          builder: (BuildContext context, GoRouterState state) =>
              const SettingsScreen(),
        ),
      ],
    );
  }

  /// Minimum time the splash stays on screen at startup. The token check is
  /// near-instant, so without it the branded splash would only flash.
  static const Duration defaultMinSplashDuration = Duration(milliseconds: 800);

  final Duration minSplashDuration;

  final AuthBloc _authBloc;
  final ProfileBloc _profileBloc;
  final ValueNotifier<bool> _splashElapsed = ValueNotifier<bool>(false);
  Timer? _splashTimer;
  late final _StreamsListenable _blocsRefresh;

  late final GoRouter config;

  String? _redirect(BuildContext context, GoRouterState state) {
    final AppRoute? target = redirectFor(
      current: _routeAt(state.matchedLocation),
      authStatus: _authBloc.state.status,
      profileLookupStatus: _profileBloc.state.lookupStatus,
      splashElapsed: _splashElapsed.value,
    );
    return target?.path;
  }

  static AppRoute? _routeAt(String location) {
    for (final AppRoute route in AppRoute.values) {
      if (route.path == location) {
        return route;
      }
    }
    return null;
  }

  /// The route to send the user to from [current], or null to stay there.
  @visibleForTesting
  static AppRoute? redirectFor({
    required AppRoute? current,
    required AuthStatus authStatus,
    required ProfileLookupStatus profileLookupStatus,
    required bool splashElapsed,
  }) {
    final AppRoute target = _targetFor(
      current: current,
      authStatus: authStatus,
      profileLookupStatus: profileLookupStatus,
      splashElapsed: splashElapsed,
    );
    return target == current ? null : target;
  }

  static AppRoute _targetFor({
    required AppRoute? current,
    required AuthStatus authStatus,
    required ProfileLookupStatus profileLookupStatus,
    required bool splashElapsed,
  }) {
    if (!splashElapsed) {
      return AppRoute.splash;
    }
    switch (authStatus) {
      case AuthStatus.checking:
        return AppRoute.splash;
      case AuthStatus.unauthenticated:
      case AuthStatus.submitting:
      case AuthStatus.failure:
        return AppRoute.auth;
      case AuthStatus.authenticated:
        break;
    }
    switch (profileLookupStatus) {
      case ProfileLookupStatus.unknown:
      case ProfileLookupStatus.loading:
        return AppRoute.splash;
      case ProfileLookupStatus.missing:
        return AppRoute.onboarding;
      case ProfileLookupStatus.found:
        // The onboarding stays reachable once the profile exists, so its
        // success screen can follow a fresh submission.
        const Set<AppRoute> signedInRoutes = <AppRoute>{
          AppRoute.onboarding,
          AppRoute.map,
          AppRoute.settings,
        };
        return signedInRoutes.contains(current) ? current! : AppRoute.map;
    }
  }

  void dispose() {
    _splashTimer?.cancel();
    _blocsRefresh.dispose();
    _splashElapsed.dispose();
    config.dispose();
  }
}

/// Notifies its listeners on every event of the given streams.
class _StreamsListenable extends ChangeNotifier {
  _StreamsListenable(List<Stream<Object?>> streams) {
    _subscriptions = streams
        .map(
          (Stream<Object?> stream) => stream.listen((_) => notifyListeners()),
        )
        .toList();
  }

  late final List<StreamSubscription<Object?>> _subscriptions;

  @override
  void dispose() {
    for (final StreamSubscription<Object?> subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
