import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:astrea/core/network/astrea_api_client.dart';
import 'package:astrea/core/router/app_router.dart';
import 'package:astrea/core/theme/app_theme.dart';
import 'package:astrea/features/auth/data/repositories/auth_repository.dart';
import 'package:astrea/features/auth/data/storage/token_storage.dart';
import 'package:astrea/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:astrea/features/auth/presentation/bloc/auth_event.dart';
import 'package:astrea/features/auth/presentation/bloc/auth_state.dart';
import 'package:astrea/features/map/data/repositories/geolocator_location_repository.dart';
import 'package:astrea/features/map/data/repositories/location_repository.dart';
import 'package:astrea/features/onboarding/data/repositories/http_profile_repository.dart';
import 'package:astrea/features/onboarding/data/repositories/profile_repository.dart';
import 'package:astrea/features/onboarding/presentation/bloc/profile_bloc.dart';
import 'package:astrea/features/onboarding/presentation/bloc/profile_event.dart';

void main() {
  final AstreaApiClient apiClient = AstreaApiClient();
  final ProfileRepository profileRepository = HttpProfileRepository(
    apiClient: apiClient,
  );
  runApp(
    MyApp(
      profileRepository: profileRepository,
      locationRepository: const GeolocatorLocationRepository(),
      // Mocked until the backend exposes the auth routes.
      authRepository: MockAuthRepository(),
      tokenStorage: SecureTokenStorage(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({
    required this.profileRepository,
    required this.locationRepository,
    required this.authRepository,
    required this.tokenStorage,
    this.minSplashDuration = AppRouter.defaultMinSplashDuration,
    super.key,
  });

  final ProfileRepository profileRepository;
  final LocationRepository locationRepository;
  final AuthRepository authRepository;
  final TokenStorage tokenStorage;

  /// Minimum time the splash stays on screen at startup.
  final Duration minSplashDuration;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: <RepositoryProvider<dynamic>>[
        RepositoryProvider<LocationRepository>.value(value: locationRepository),
        RepositoryProvider<ProfileRepository>.value(value: profileRepository),
      ],
      child: MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<AuthBloc>(
            create: (BuildContext context) => AuthBloc(
              authRepository: authRepository,
              tokenStorage: tokenStorage,
            )..add(const AuthStarted()),
          ),
          BlocProvider<ProfileBloc>(
            create: (BuildContext context) =>
                ProfileBloc(profileRepository: profileRepository),
          ),
        ],
        child: _AstreaApp(minSplashDuration: minSplashDuration),
      ),
    );
  }
}

/// Owns the [AppRouter] and keeps the profile in step with the session.
class _AstreaApp extends StatefulWidget {
  const _AstreaApp({required this.minSplashDuration});

  final Duration minSplashDuration;

  @override
  State<_AstreaApp> createState() => _AstreaAppState();
}

class _AstreaAppState extends State<_AstreaApp> {
  late final AppRouter _router = AppRouter(
    authBloc: context.read<AuthBloc>(),
    profileBloc: context.read<ProfileBloc>(),
    minSplashDuration: widget.minSplashDuration,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: <BlocListener<dynamic, dynamic>>[
        // Each new session looks up its own profile.
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (AuthState previous, AuthState current) =>
              previous.status != AuthStatus.authenticated &&
              current.status == AuthStatus.authenticated,
          listener: (BuildContext context, AuthState state) {
            context.read<ProfileBloc>().add(const ProfileLookupRequested());
          },
        ),
        // A signed-out user must not keep the previous user's profile.
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (AuthState previous, AuthState current) =>
              previous.status == AuthStatus.authenticated &&
              current.status != AuthStatus.authenticated,
          listener: (BuildContext context, AuthState state) {
            context.read<ProfileBloc>().add(const ProfileResetRequested());
          },
        ),
        BlocListener<AuthBloc, AuthState>(
          listenWhen: (AuthState previous, AuthState current) =>
              previous.status == AuthStatus.submitting &&
              current.status == AuthStatus.authenticated,
          listener: (BuildContext context, AuthState state) {
            SemanticsService.sendAnnouncement(
              View.of(context),
              'Connexion réussie.',
              TextDirection.ltr,
            );
          },
        ),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        title: 'Astrea',
        theme: AppTheme.lightTheme,
        locale: const Locale('fr', 'FR'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const <Locale>[Locale('fr', 'FR')],
        routerConfig: _router.config,
      ),
    );
  }
}
