import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/preferences/app_preferences.dart';
import '../domain/auth/auth_repository.dart';
import '../features/coach/coach.dart';
import '../features/messages/messages.dart';
import '../features/student/coach/student_coach_detail.dart';
import '../features/student/coach/student_plan_detail.dart';
import '../features/student/discovery/discovery_page.dart';
import '../features/student/favorites/student_favorites_page.dart';
import '../features/student/profile/student_consent.dart';
import '../features/student/profile/student_profile_form.dart';
import '../features/student/profile/student_profile_page.dart';
import '../features/student/student_actions.dart';
import '../features/student/student_match_page.dart';
import '../ui/ui.dart';
import 'app_routes.dart';
import 'auth/auth_pages.dart';
import 'auth/auth_callback_page.dart';
import 'auth/legal_page.dart';
import 'auth/splash_page.dart';
import 'coach_shell.dart';
import 'session_controller.dart';
import 'public_coaches_page.dart';
import 'student_shell.dart';

const _splash = '/inicio';
const _welcome = '/bienvenida';
const _login = '/iniciar-sesion';
const _publicCoaches = '/explorar';
const _register = '/crear-cuenta';
const _reset = '/recuperar-contrasena';
const _terms = '/terminos';
const _privacy = '/privacidad';
const _chat = '/chat';
const _callback = '/auth/callback';
const _newPassword = '/auth/nueva-contrasena';
const _studentOnboarding = '/incorporacion/estudiante';
const _coachOnboarding = '/incorporacion/coach';
const _studentRoot = '/estudiante';
const _coachRoot = '/coach';
const _studentHome = '$_studentRoot/descubrir';
const _coachHome = '$_coachRoot/panel';
const _publicPaths = {_welcome, _login, _register, _reset, _publicCoaches};

/// Router reactivo a la sesión, con una pila independiente por pestaña.
GoRouter buildAppRouter(SessionController session) => GoRouter(
  initialLocation: _splash,
  refreshListenable: session,
  redirect: (context, state) => _redirect(session, state.uri),
  routes: [
    _page(_splash, AppRoutes.splash, const SplashPage()),
    _page(_welcome, AppRoutes.welcome, const WelcomePage()),
    _page(_publicCoaches, AppRoutes.publicCoaches, const PublicCoachesPage()),
    _page(_login, AppRoutes.login, const LoginPage()),
    _page(_register, AppRoutes.register, const RegisterPage()),
    _page(_reset, AppRoutes.passwordReset, const PasswordResetPage()),
    _page(_terms, AppRoutes.terms, const LegalPage(LegalDocument.terms)),
    _page(_privacy, AppRoutes.privacy, const LegalPage(LegalDocument.privacy)),
    _dynamicPage(
      _callback,
      AppRoutes.oauthCallback,
      (state) => AuthCallbackPage(key: ValueKey(state.uri), uri: state.uri),
    ),
    _page(_newPassword, AppRoutes.newPassword, const NewPasswordPage()),
    _page(
      _studentOnboarding,
      AppRoutes.studentOnboarding,
      const StudentProfileForm(onboarding: true),
    ),
    _page(
      _coachOnboarding,
      AppRoutes.coachOnboarding,
      _asCoach(
        (context, user) => CoachOnboardingPage(
          profileId: user.id,
          displayName: user.name,
          preferences: context.read<AppPreferences>(),
        ),
      ),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => StudentShell(navigationShell: shell),
      branches: [
        _branch(_studentHome, AppRoutes.studentDiscover, const DiscoveryPage()),
        _branch(
          '$_studentRoot/favoritos',
          AppRoutes.studentFavorites,
          const StudentFavoritesPage(),
        ),
        _branch(
          '$_studentRoot/mensajes',
          AppRoutes.studentMessages,
          Builder(
            builder: (context) {
              final user = context.watch<SessionController>().user;
              if (user == null || user.role != UserRole.student) {
                return const SizedBox.shrink();
              }
              return MessagesTab(
                key: ValueKey(user.id),
                role: UserRole.student,
                profileId: user.id,
                preferences: context.read<AppPreferences>(),
              );
            },
          ),
        ),
        _branch(
          '$_studentRoot/perfil',
          AppRoutes.studentProfile,
          const StudentProfilePage(),
        ),
      ],
    ),
    _page(
      '$_studentRoot/perfil/editar',
      AppRoutes.studentProfileEdit,
      const StudentProfileForm(),
    ),
    _page(
      '$_studentRoot/perfil/consentimiento',
      AppRoutes.studentConsent,
      const StudentConsentPage(),
    ),
    _dynamicPage(
      '$_studentRoot/coaches/:coachId',
      AppRoutes.studentCoachDetail,
      (state) =>
          StudentCoachDetailPage(coachId: state.pathParameters['coachId']!),
    ),
    _dynamicPage(
      '$_studentRoot/planes/:planId',
      AppRoutes.studentPlanDetail,
      (state) => StudentPlanDetailPage(planId: state.pathParameters['planId']!),
    ),
    _dynamicPage(
      '$_studentRoot/match/:coachId',
      AppRoutes.studentMatch,
      (state) => StudentMatchPage(
        coachId: state.pathParameters['coachId']!,
        requestId: state.extra is String ? state.extra as String : null,
      ),
    ),
    _dynamicPage('$_chat/:conversationId', AppRoutes.chat, (state) {
      final id = state.pathParameters['conversationId']!;
      final intent = state.extra is StudentChatIntent
          ? state.extra as StudentChatIntent
          : null;
      return Builder(
        builder: (context) {
          final user = context.watch<SessionController>().user;
          if (user == null) return const SizedBox.shrink();
          if (user.role == UserRole.coach) {
            return ChatPage(
              key: ValueKey((user.id, id)),
              conversationId: id,
              role: UserRole.coach,
              profileId: user.id,
              preferences: context.read<AppPreferences>(),
              initialDraft: intent?.draft,
            );
          }
          return ChatPage(
            key: ValueKey((user.id, id)),
            conversationId: id,
            role: UserRole.student,
            profileId: user.id,
            preferences: context.read<AppPreferences>(),
            initialDraft: intent?.draft,
            inquiredPlanTitle: intent?.planTitle,
          );
        },
      );
    }),
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => CoachShell(navigationShell: shell),
      branches: [
        _branch(
          _coachHome,
          AppRoutes.coachDashboard,
          _asCoach(
            (context, user) => CoachDashboardTab(
              coachProfileId: user.id,
              displayName: user.name,
              preferences: context.read<AppPreferences>(),
              onViewAllInterested: () =>
                  context.goNamed(AppRoutes.coachInterested),
              onOpenProfileEditor: () =>
                  context.goNamed(AppRoutes.coachProfile),
            ),
          ),
        ),
        _branch(
          '$_coachRoot/interesados',
          AppRoutes.coachInterested,
          _asCoach(
            (context, user) => CoachInterestedTab(
              coachProfileId: user.id,
              displayName: user.name,
              preferences: context.read<AppPreferences>(),
            ),
          ),
        ),
        _branch(
          '$_coachRoot/mensajes',
          AppRoutes.coachMessages,
          _asCoach(
            (context, user) => MessagesTab(
              role: UserRole.coach,
              profileId: user.id,
              preferences: context.read<AppPreferences>(),
            ),
          ),
        ),
        _branch(
          '$_coachRoot/mi-perfil',
          AppRoutes.coachProfile,
          _asCoach(
            (context, user) => CoachProfileTab(
              coachProfileId: user.id,
              displayName: user.name,
              preferences: context.read<AppPreferences>(),
            ),
          ),
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: SafeArea(
      child: Center(
        child: EmptyState(
          title: 'Página no encontrada',
          actionLabel: 'Ir al inicio',
          onAction: () => context.goNamed(AppRoutes.welcome),
        ),
      ),
    ),
  ),
);

String? _redirect(SessionController session, Uri uri) {
  final path = uri.path;
  if (uri.scheme == 'itsgymtastic' &&
      uri.host == 'auth' &&
      path == '/callback') {
    return Uri(
      path: _callback,
      query: uri.hasQuery ? uri.query : null,
      fragment: uri.hasFragment ? uri.fragment : null,
    ).toString();
  }
  if (!uri.hasScheme && !uri.hasAuthority && path == _callback) return null;
  if (session.status == SessionStatus.cargando) {
    if (path == _splash) return null;
    if (uri.hasScheme || path == '/') return _splash;
    return Uri(
      path: _splash,
      queryParameters: {'destino': uri.toString()},
    ).toString();
  }

  if (path == _splash) {
    final target = Uri.tryParse(uri.queryParameters['destino'] ?? '');
    if (target != null &&
        !target.hasScheme &&
        !target.hasAuthority &&
        target.path != _splash &&
        target.path != _callback &&
        _allowed(session, target.path)) {
      return target.toString();
    }
    return _destination(session);
  }

  return _allowed(session, path) ? null : _destination(session);
}

bool _allowed(SessionController session, String path) {
  if (session.status != SessionStatus.cargando &&
      (path == _terms || path == _privacy)) {
    return true;
  }
  return switch (session.status) {
    SessionStatus.cargando => path == _splash,
    SessionStatus.sinSesion => _publicPaths.contains(path),
    SessionStatus.recuperandoContrasena => path == _newPassword,
    SessionStatus.enOnboarding => path == _destination(session),
    SessionStatus.autenticado =>
      path.startsWith('$_chat/') ||
          path.startsWith(
            session.role == UserRole.coach ? '$_coachRoot/' : '$_studentRoot/',
          ),
  };
}

String _destination(SessionController session) => switch (session.status) {
  SessionStatus.cargando => _splash,
  SessionStatus.sinSesion => _welcome,
  SessionStatus.recuperandoContrasena => _newPassword,
  SessionStatus.enOnboarding =>
    session.role == UserRole.coach ? _coachOnboarding : _studentOnboarding,
  SessionStatus.autenticado =>
    session.role == UserRole.coach ? _coachHome : _studentHome,
};

GoRoute _page(String path, String name, Widget child) =>
    _dynamicPage(path, name, (_) => child);

GoRoute _dynamicPage(
  String path,
  String name,
  Widget Function(GoRouterState) builder,
) => GoRoute(
  path: path,
  name: name,
  pageBuilder: (context, state) {
    final child = builder(state);
    return MediaQuery.disableAnimationsOf(context)
        ? NoTransitionPage(key: state.pageKey, child: child)
        : MaterialPage(key: state.pageKey, child: child);
  },
);

StatefulShellBranch _branch(String path, String name, Widget child) =>
    StatefulShellBranch(routes: [_page(path, name, child)]);

/// Construye una pestaña del coach con la identidad de la sesión, nunca la del
/// seed: cada coach registrado obtiene su propia ficha, planes y buzón.
Widget _asCoach(Widget Function(BuildContext context, AppUser user) build) =>
    Builder(
      builder: (context) {
        final user = context.watch<SessionController>().user;
        if (user == null || user.role != UserRole.coach) {
          return const SizedBox.shrink();
        }
        return KeyedSubtree(
          key: ValueKey(user.id),
          child: build(context, user),
        );
      },
    );
