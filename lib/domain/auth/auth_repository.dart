import 'app_user.dart';

export 'app_user.dart';
export 'auth_failure.dart';

enum AuthCallbackResult { signedIn, passwordRecovery }

/// Puerto de autenticación. Las operaciones pueden lanzar [AuthFailure].
///
/// Correspondencia con Supabase Auth: currentUser → currentSession/currentUser
/// con lectura de profiles, authStateChanges → onAuthStateChange,
/// signInWithEmail → signInWithPassword, signUp → signUp,
/// verifyEmailCode → verifyOTP (signup), resendVerificationCode → resend (signup),
/// signInWithGoogle/Apple → signInWithOAuth con callback o signInWithIdToken,
/// sendPasswordReset → resetPasswordForEmail, signOut → signOut,
/// deleteAccount → endpoint seguro del servidor que use admin.deleteUser,
/// markOnboardingCompleted → guardar el progreso del perfil autenticado.
abstract interface class AuthRepository {
  /// Restaura la sesión al iniciar la aplicación.
  Future<AppUser?> get currentUser;

  /// Vuelve a leer el perfil actual tras cambios remotos de sesión o de datos.
  Future<AppUser?> refreshCurrentUser();

  /// Emite cambios de identidad o perfil, incluido null al cerrar la sesión.
  Stream<AppUser?> get authStateChanges;

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  /// Crea una cuenta pendiente de confirmar.
  Future<void> signUp({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  });

  /// Reemplaza los datos de una cuenta que aún espera verificación.
  Future<void> updatePendingRegistration({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  });

  /// Confirma la cuenta y abre la sesión si el código es válido.
  Future<void> verifyEmailCode({required String email, required String code});

  Future<void> resendVerificationCode({required String email});

  Future<void> signInWithGoogle();

  Future<void> signInWithApple();

  Future<void> sendPasswordReset({required String email});

  /// Intercambia y valida el enlace, conservando sus parámetros y fragmento.
  Future<AuthCallbackResult> handleAuthCallback(Uri uri);

  /// Cambia la contraseña dentro de una sesión de recuperación validada.
  Future<void> completePasswordRecovery(String password);

  /// Actualiza el correo con reautenticación o solicita su verificación.
  /// Los proveedores federados pueden reautenticar sin contraseña local.
  Future<void> changeEmail({required String email, String? currentPassword});

  Future<void> changePassword({
    required String password,
    String? currentPassword,
  });

  Future<void> signOut();

  Future<void> deleteAccount();

  /// Marca el onboarding y publica la versión actualizada del perfil.
  Future<void> markOnboardingCompleted();
}
