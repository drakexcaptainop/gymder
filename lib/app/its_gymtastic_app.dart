import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/dependencies.dart';
import '../core/preferences/app_preferences.dart';
import '../core/theme/app_theme.dart';
import '../domain/auth/auth_repository.dart';
import '../domain/services/consent_service.dart';
import '../domain/services/push_notification_service.dart';
import '../features/student/student_support.dart';
import '../infrastructure/auth/mock_auth_repository.dart';
import 'app_router.dart';
import 'session_controller.dart';
import 'tracking_transparency.dart';

/// Raíz de composición de la UI. Admite otro adaptador de autenticación.
class ItsGymtasticApp extends StatelessWidget {
  const ItsGymtasticApp({
    super.key,
    this.authRepository,
    this.preferences,
    this.dependencies,
    this.trackingTransparency = const IosTrackingTransparency(),
    this.pushTokenSource,
  }) : assert(preferences == null || dependencies == null);

  /// Si se inyecta un puerto, su propietario conserva el ciclo de vida.
  final AuthRepository? authRepository;
  final AppPreferences? preferences;
  final AppDependencies? dependencies;
  final TrackingTransparencyService trackingTransparency;
  final DevicePushTokenSource? pushTokenSource;

  @override
  Widget build(BuildContext context) {
    final suppliedAuth = authRepository;
    return MultiProvider(
      providers: [
        Provider<AppDependencies>(
          create: (_) =>
              dependencies ??
              (preferences == null
                  ? AppDependencies()
                  : AppDependencies.withPreferences(preferences!)),
        ),
        Provider<AppPreferences>(
          create: (context) => context.read<AppDependencies>().preferences,
        ),
        Provider<TrackingTransparencyService>.value(
          value: trackingTransparency,
        ),
        if (pushTokenSource case final source?)
          Provider<DevicePushTokenSource>.value(value: source),
        if (suppliedAuth != null)
          Provider<AuthRepository>.value(value: suppliedAuth)
        else
          Provider<AuthRepository>(
            create: (_) => MockAuthRepository.persistent(),
            dispose: (_, auth) => (auth as MockAuthRepository).dispose(),
          ),
        ChangeNotifierProvider<SessionController>(
          create: (context) =>
              SessionController(context.read<AuthRepository>()),
        ),
        ChangeNotifierProxyProvider<SessionController, StudentActivity>(
          create: (_) => StudentActivity(),
          update: (_, session, activity) => activity!..bind(session),
        ),
        Provider<GoRouter>(
          create: (context) =>
              buildAppRouter(context.read<SessionController>()),
          dispose: (_, router) => router.dispose(),
        ),
      ],
      child: const _AppView(),
    );
  }
}

class _AppView extends StatelessWidget {
  const _AppView();

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Its Gymtastic',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    locale: const Locale('es'),
    supportedLocales: const [Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    routerConfig: context.read<GoRouter>(),
  );
}
