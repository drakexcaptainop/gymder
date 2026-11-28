import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../domain/auth/auth_repository.dart';
import '../features/student/coach/student_coach_detail.dart';
import '../features/student/coach/student_plan_detail.dart';
import '../features/student/discovery/discovery_page.dart';
import '../features/student/favorites/student_favorites_page.dart';
import '../features/student/profile/student_consent.dart';
import '../features/student/profile/student_profile_form.dart';
import '../features/student/profile/student_profile_page.dart';
import '../features/student/student_actions.dart';
import '../features/student/student_chat_placeholder.dart';
import '../features/student/student_match_page.dart';
import '../ui/ui.dart';
import 'app_routes.dart';
import 'auth/auth_messages.dart';
import 'auth/auth_pages.dart';
import 'auth/legal_page.dart';
import 'auth/onboarding_placeholder_page.dart';
import 'auth/splash_page.dart';
import 'coach_shell.dart';
import 'session_controller.dart';
import 'student_shell.dart';

const _splash = '/inicio';
const _welcome = '/bienvenida';
const _login = '/iniciar-sesion';
const _register = '/crear-cuenta';
const _reset = '/recuperar-contrasena';
const _terms = '/terminos';
const _privacy = '/privacidad';
const _chat = '/chat';
const _callback = '/auth/callback';
const _studentOnboarding = '/incorporacion/estudiante';
const _coachOnboarding = '/incorporacion/coach';
const _studentRoot = '/estudiante';
const _coachRoot = '/coach';
const _studentHome = '$_studentRoot/descubrir';
const _coachHome = '$_coachRoot/panel';
const _publicPaths = {_welcome, _login, _register, _reset};

/// Router reactivo a la sesión, con una pila independiente por pestaña.
GoRouter buildAppRouter(SessionController session) => GoRouter(
  initialLocation: _splash,
  refreshListenable: session,
  redirect: (context, state) => _redirect(session, state.uri),
  routes: [
    _page(_splash, AppRoutes.splash, const SplashPage()),
    _page(_welcome, AppRoutes.welcome, const WelcomePage()),
    _page(_login, AppRoutes.login, const LoginPage()),
    _page(_register, AppRoutes.register, const RegisterPage()),
    _page(_reset, AppRoutes.passwordReset, const PasswordResetPage()),
    _page(_terms, AppRoutes.terms, const LegalPage(LegalDocument.terms)),
    _page(_privacy, AppRoutes.privacy, const LegalPage(LegalDocument.privacy)),
    _page(_callback, AppRoutes.oauthCallback, const SplashPage()),
    _page(
      _studentOnboarding,
      AppRoutes.studentOnboarding,
      const StudentProfileForm(onboarding: true),
    ),
    _page(
      _coachOnboarding,
      AppRoutes.coachOnboarding,
      const OnboardingPlaceholderPage(role: UserRole.coach),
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
        // TODO(integracion): conectar la bandeja del estudiante.
        _branch(
          '$_studentRoot/mensajes',
          AppRoutes.studentMessages,
          const _TabPlaceholder(title: 'Mensajes'),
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
    // TODO(integracion): conectar la pantalla de chat en AppRoutes.chat.
    _dynamicPage(
      '$_chat/:conversationId',
      AppRoutes.chat,
      (state) => StudentChatPlaceholderPage(
        conversationId: state.pathParameters['conversationId']!,
        intent: state.extra is StudentChatIntent
            ? state.extra as StudentChatIntent
            : null,
      ),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => CoachShell(navigationShell: shell),
      branches: [
        // TODO(fase2): reemplazar con Panel.
        _branch(
          _coachHome,
          AppRoutes.coachDashboard,
          const _TabPlaceholder(title: 'Panel'),
        ),
        // TODO(fase2): reemplazar con Interesados.
        _branch(
          '$_coachRoot/interesados',
          AppRoutes.coachInterested,
          const _TabPlaceholder(title: 'Interesados'),
        ),
        // TODO(fase2): reemplazar con Mensajes.
        _branch(
          '$_coachRoot/mensajes',
          AppRoutes.coachMessages,
          const _TabPlaceholder(title: 'Mensajes'),
        ),
        // TODO(fase2): reemplazar con Mi perfil.
        _branch(
          '$_coachRoot/mi-perfil',
          AppRoutes.coachProfile,
          const _TabPlaceholder(title: 'Mi perfil', showSignOut: true),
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
  final callback =
      uri.path == _callback ||
      (uri.scheme == 'itsgymtastic' &&
          uri.host == 'auth' &&
          uri.path == '/callback');
  final path = uri.path;
  if (session.status == SessionStatus.cargando) {
    if (path == _splash) return null;
    if (callback || uri.hasScheme || path == '/') return _splash;
    return Uri(
      path: _splash,
      queryParameters: {'destino': uri.toString()},
    ).toString();
  }

  // El adaptador OAuth procesará la URI entrante y publicará la sesión.
  if (callback) return _destination(session);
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

class _TabPlaceholder extends StatelessWidget {
  const _TabPlaceholder({required this.title, this.showSignOut = false});
  final String title;
  final bool showSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 120, height: 72, child: Placeholder()),
              if (showSignOut)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: _SignOutButton(),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SignOutButton extends StatefulWidget {
  const _SignOutButton();

  @override
  State<_SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends State<_SignOutButton> {
  bool _isLoading = false;

  Future<void> _signOut() async {
    setState(() => _isLoading = true);
    try {
      await context.read<AuthRepository>().signOut();
    } on AuthFailure catch (error) {
      if (mounted) AppSnack.show(context, authMessage(error), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) => SecondaryButton(
    label: 'Cerrar sesión',
    icon: LucideIcons.logOut,
    onPressed: _signOut,
    isLoading: _isLoading,
    expand: false,
  );
}
