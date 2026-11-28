/// Nombres estables para navegar mediante `goNamed` y `pushNamed`.
abstract final class AppRoutes {
  static const splash = 'splash';
  static const welcome = 'welcome';
  static const login = 'login';
  static const register = 'register';
  static const passwordReset = 'passwordReset';
  static const oauthCallback = 'oauthCallback';
  static const studentOnboarding = 'studentOnboarding';
  static const coachOnboarding = 'coachOnboarding';
  static const studentDiscover = 'studentDiscover';
  static const studentFavorites = 'studentFavorites';
  static const studentMessages = 'studentMessages';
  static const studentProfile = 'studentProfile';
  static const coachDashboard = 'coachDashboard';
  static const coachInterested = 'coachInterested';
  static const coachMessages = 'coachMessages';
  static const coachProfile = 'coachProfile';

  /// URI que el futuro adaptador OAuth deberá registrar como redirect.
  static const oauthCallbackUri = 'itsgymtastic://auth/callback';
}
