import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/test_account.dart';
import '../../features/map/fake_location_repository.dart';
import 'package:astrea/core/router/app_router.dart';
import 'package:astrea/core/router/app_routes.dart';
import 'package:astrea/features/auth/data/models/auth_session.dart';
import 'package:astrea/features/auth/data/repositories/auth_repository.dart';
import 'package:astrea/features/auth/data/storage/token_storage.dart';
import 'package:astrea/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:astrea/features/auth/presentation/bloc/auth_event.dart';
import 'package:astrea/features/auth/presentation/bloc/auth_state.dart';
import 'package:astrea/features/auth/presentation/screens/auth_screen.dart';
import 'package:astrea/features/auth/presentation/screens/splash_screen.dart';
import 'package:astrea/features/map/data/models/location_exceptions.dart';
import 'package:astrea/features/map/presentation/screens/map_screen.dart';
import 'package:astrea/features/onboarding/data/models/accessibility_profile.dart';
import 'package:astrea/features/onboarding/data/repositories/profile_repository.dart';
import 'package:astrea/features/onboarding/presentation/bloc/profile_state.dart';
import 'package:astrea/features/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:astrea/features/settings/presentation/screens/settings_screen.dart';
import 'package:astrea/main.dart';

void main() {
  group('AppRoute', () {
    test('paths and names are unique', () {
      final Iterable<String> paths = AppRoute.values.map(
        (AppRoute route) => route.path,
      );
      final Iterable<String> names = AppRoute.values.map(
        (AppRoute route) => route.name,
      );

      expect(paths.toSet().length, AppRoute.values.length);
      expect(names.toSet().length, AppRoute.values.length);
      expect(paths.every((String path) => path.startsWith('/')), isTrue);
    });
  });

  group('AppRouter.redirectFor', () {
    AppRoute? redirect({
      AppRoute? current,
      AuthStatus authStatus = AuthStatus.authenticated,
      ProfileLookupStatus profileLookupStatus = ProfileLookupStatus.found,
      bool splashElapsed = true,
    }) {
      return AppRouter.redirectFor(
        current: current,
        authStatus: authStatus,
        profileLookupStatus: profileLookupStatus,
        splashElapsed: splashElapsed,
      );
    }

    test('keeps the splash until its minimum duration is over', () {
      expect(
        redirect(current: AppRoute.map, splashElapsed: false),
        AppRoute.splash,
      );
      expect(redirect(current: AppRoute.splash, splashElapsed: false), isNull);
    });

    test('keeps the splash while the stored session is checked', () {
      expect(
        redirect(current: AppRoute.auth, authStatus: AuthStatus.checking),
        AppRoute.splash,
      );
    });

    test('sends a signed-out user to the auth screen', () {
      for (final AuthStatus status in <AuthStatus>[
        AuthStatus.unauthenticated,
        AuthStatus.submitting,
        AuthStatus.failure,
      ]) {
        for (final AppRoute route in AppRoute.values) {
          expect(
            redirect(current: route, authStatus: status),
            route == AppRoute.auth ? isNull : AppRoute.auth,
            reason: '$status on ${route.path}',
          );
        }
      }
    });

    test('keeps the splash while the profile is looked up', () {
      for (final ProfileLookupStatus status in <ProfileLookupStatus>[
        ProfileLookupStatus.unknown,
        ProfileLookupStatus.loading,
      ]) {
        expect(
          redirect(current: AppRoute.map, profileLookupStatus: status),
          AppRoute.splash,
        );
      }
    });

    test('sends a user without profile to the onboarding', () {
      for (final AppRoute route in AppRoute.values) {
        expect(
          redirect(
            current: route,
            profileLookupStatus: ProfileLookupStatus.missing,
          ),
          route == AppRoute.onboarding ? isNull : AppRoute.onboarding,
          reason: route.path,
        );
      }
    });

    test('opens the map for a user with a profile', () {
      expect(redirect(current: AppRoute.splash), AppRoute.map);
      expect(redirect(current: AppRoute.auth), AppRoute.map);
      expect(redirect(), AppRoute.map);
    });

    test('lets a user with a profile move between signed-in routes', () {
      expect(redirect(current: AppRoute.map), isNull);
      expect(redirect(current: AppRoute.settings), isNull);
      // The onboarding success screen follows a fresh submission.
      expect(redirect(current: AppRoute.onboarding), isNull);
    });
  });

  group('MyApp navigation', () {
    late MockAuthRepository authRepository;
    late MockProfileRepository profileRepository;
    late InMemoryTokenStorage tokenStorage;

    setUp(() {
      authRepository = MockAuthRepository(simulatedDelay: Duration.zero);
      profileRepository = MockProfileRepository(simulatedDelay: Duration.zero);
      tokenStorage = InMemoryTokenStorage();
    });

    Future<void> signIn(WidgetTester tester) async {
      // Real async work: Future.delayed never fires inside the fake-async zone.
      final AuthSession session = (await tester.runAsync(
        () => authRepository.register(TestAccount.registration),
      ))!;
      await tokenStorage.write(session.token);
    }

    Future<void> saveProfile(WidgetTester tester) async {
      await tester.runAsync(
        () => profileRepository.saveProfile(
          const AccessibilityProfile(
            mobilityType: MobilityType.pedestrian,
            preferences: RoutePreferences(),
          ),
        ),
      );
    }

    Future<void> pumpApp(
      WidgetTester tester, {
      Duration minSplashDuration = Duration.zero,
    }) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MyApp(
          profileRepository: profileRepository,
          // A failing lookup keeps the native MapLibre view out of the tests.
          locationRepository: FakeLocationRepository(
            error: const LocationUnavailableException(),
          ),
          authRepository: authRepository,
          tokenStorage: tokenStorage,
          minSplashDuration: minSplashDuration,
        ),
      );
    }

    GoRouter routerOf(WidgetTester tester) =>
        GoRouter.of(tester.element(find.byType(Navigator).last));

    testWidgets('shows the splash for its minimum duration', (
      WidgetTester tester,
    ) async {
      await pumpApp(
        tester,
        minSplashDuration: AppRouter.defaultMinSplashDuration,
      );
      await tester.pump();

      expect(find.byType(SplashScreen), findsOneWidget);

      await tester.pump(AppRouter.defaultMinSplashDuration);
      await tester.pumpAndSettle();

      expect(find.byType(SplashScreen), findsNothing);
      expect(find.byType(AuthScreen), findsOneWidget);
    });

    testWidgets('opens the map for a signed-in user with a profile', (
      WidgetTester tester,
    ) async {
      await signIn(tester);
      await saveProfile(tester);

      await pumpApp(tester);
      await tester.pumpAndSettle();

      expect(find.byType(MapScreen), findsOneWidget);
    });

    testWidgets('navigates between the signed-in routes by name', (
      WidgetTester tester,
    ) async {
      await signIn(tester);
      await saveProfile(tester);
      await pumpApp(tester);
      await tester.pumpAndSettle();

      routerOf(tester).goNamed(AppRoute.settings.name);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Paramètres'), findsOneWidget);
      expect(tester.takeException(), isNull);

      routerOf(tester).goNamed(AppRoute.map.name);
      await tester.pumpAndSettle();

      expect(find.byType(MapScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
    });

    testWidgets('guards the signed-in routes from a signed-out user', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await tester.pumpAndSettle();

      routerOf(tester).goNamed(AppRoute.map.name);
      await tester.pumpAndSettle();

      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(MapScreen), findsNothing);
    });

    testWidgets('opens the map after the onboarding of a new profile', (
      WidgetTester tester,
    ) async {
      await signIn(tester);
      await pumpApp(tester);
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);

      await tester.tap(find.text('Piéton'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Valider mon profil'));
      await tester.pumpAndSettle();

      // The guard leaves the success screen on screen.
      expect(find.text('Profil créé avec succès !'), findsOneWidget);

      await tester.ensureVisible(find.text('Commencer l\'exploration'));
      await tester.tap(find.text('Commencer l\'exploration'));
      await tester.pumpAndSettle();

      expect(find.byType(MapScreen), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
    });

    testWidgets('returns to the auth screen on logout', (
      WidgetTester tester,
    ) async {
      await signIn(tester);
      await saveProfile(tester);
      await pumpApp(tester);
      await tester.pumpAndSettle();
      expect(find.byType(MapScreen), findsOneWidget);

      tester
          .element(find.byType(MapScreen))
          .read<AuthBloc>()
          .add(const AuthLogoutRequested());
      await tester.pumpAndSettle();

      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(MapScreen), findsNothing);
      expect(await tokenStorage.read(), isNull);
    });
  });
}
