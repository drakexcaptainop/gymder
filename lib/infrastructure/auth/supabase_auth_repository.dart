import 'dart:async';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/auth/auth_repository.dart';

typedef _Registration = ({
  String email,
  String password,
  String name,
  UserRole role,
});

/// Autenticación real con Supabase Auth.
///
/// Auth guarda credenciales y sesión; la identidad de la app (nombre y rol) sale
/// de la tabla `profiles`, que se crea la primera vez que la persona entra.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, {this.redirectUri}) {
    // Solo interesa el cierre de sesión que no inicia la app (token revocado o
    // vencido). El resto de cambios lo emite cada método al terminar.
    _subscription = _client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedOut) _emit(null);
    }, onError: (Object _) {});
  }

  final SupabaseClient _client;

  /// A dónde vuelven los enlaces de correo (recuperación de contraseña).
  final String? redirectUri;

  final _changes = StreamController<AppUser?>.broadcast();
  late final StreamSubscription<AuthState> _subscription;
  AppUser? _user;
  _Registration? _correctedRegistration;

  GoTrueClient get _auth => _client.auth;

  @override
  Stream<AppUser?> get authStateChanges => _changes.stream;

  @override
  Future<AppUser?> get currentUser async {
    final authUser = _auth.currentUser;
    if (authUser == null) return _user = null;
    if (_user?.id == authUser.id) return _user;
    return _guard(() => _load(authUser));
  }

  @override
  Future<AppUser?> refreshCurrentUser() async {
    final authUser = _auth.currentUser;
    if (authUser == null) return _user = null;
    return _guard(() => _load(authUser));
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) => _guard(() async {
    final response = await _auth.signInWithPassword(
      email: _normalize(email),
      password: password,
    );
    await _loadAndEmit(response.user);
  });

  @override
  Future<void> signUp({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  }) => _guard(() async {
    final response = await _auth.signUp(
      email: _normalize(email),
      password: password,
      data: {'full_name': name.trim(), 'role': role.name},
    );
    // Con un correo ya registrado, Supabase responde un usuario sin identidades
    // para no revelar cuentas con un error.
    if (response.session == null &&
        (response.user?.identities?.isEmpty ?? false)) {
      throw const AuthFailure(AuthFailureCode.correoEnUso);
    }
    // Hay sesión inmediata cuando el proyecto no exige confirmar el correo.
    if (response.session != null) await _loadAndEmit(response.user);
  });

  @override
  Future<void> updatePendingRegistration({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  }) async {
    // Sin sesión no se puede editar la cuenta: se reenvía el código y los datos
    // corregidos se aplican al verificarlo.
    await signUp(role: role, name: name, email: email, password: password);
    _correctedRegistration = (
      email: _normalize(email),
      password: password,
      name: name.trim(),
      role: role,
    );
  }

  @override
  Future<void> verifyEmailCode({
    required String email,
    required String code,
  }) => _guard(() async {
    final normalized = _normalize(email);
    final response = await _auth.verifyOTP(
      email: normalized,
      token: code,
      type: OtpType.signup,
    );
    var authUser = response.user;
    final corrected = _correctedRegistration;
    if (corrected != null && corrected.email == normalized) {
      final data = {'full_name': corrected.name, 'role': corrected.role.name};
      try {
        authUser = (await _auth.updateUser(
          UserAttributes(password: corrected.password, data: data),
        )).user;
      } on AuthException catch (error) {
        if (error.code != 'same_password') rethrow;
        authUser = (await _auth.updateUser(UserAttributes(data: data))).user;
      }
      _correctedRegistration = null;
    }
    await _loadAndEmit(authUser);
  });

  @override
  Future<void> resendVerificationCode({required String email}) => _guard(
    () => _auth.resend(type: OtpType.signup, email: _normalize(email)),
  );

  // Google y Apple necesitan configurarse en sus consolas y en Supabase.
  // Hasta entonces fallan en lugar de simular una sesión.
  @override
  Future<void> signInWithGoogle() async =>
      throw const AuthFailure(AuthFailureCode.desconocido);

  @override
  Future<void> signInWithApple() async =>
      throw const AuthFailure(AuthFailureCode.desconocido);

  @override
  Future<void> sendPasswordReset({required String email}) => _guard(
    () =>
        _auth.resetPasswordForEmail(_normalize(email), redirectTo: redirectUri),
  );

  @override
  Future<AuthCallbackResult> handleAuthCallback(Uri uri) => _guard(() async {
    final AuthSessionUrlResponse response;
    try {
      response = await _auth.getSessionFromUrl(uri);
    } on AuthRetryableFetchException {
      rethrow;
    } on AuthException {
      throw const AuthFailure(AuthFailureCode.codigoInvalido);
    }
    // PKCE informa el nombre del evento; el flujo implícito, `type=recovery`.
    if (response.redirectType == AuthChangeEvent.passwordRecovery.name ||
        response.redirectType == 'recovery') {
      return AuthCallbackResult.passwordRecovery;
    }
    await _loadAndEmit(response.session.user);
    return AuthCallbackResult.signedIn;
  });

  @override
  Future<void> completePasswordRecovery(String password) => _guard(() async {
    final response = await _auth.updateUser(UserAttributes(password: password));
    await _loadAndEmit(response.user);
  });

  @override
  Future<void> changeEmail({required String email, String? currentPassword}) =>
      _guard(() async {
        await _reauthenticate(currentPassword);
        // Supabase aplica el cambio cuando se confirma desde el correo.
        final response = await _auth.updateUser(
          UserAttributes(email: _normalize(email)),
        );
        await _loadAndEmit(response.user);
      });

  @override
  Future<void> changePassword({
    required String password,
    String? currentPassword,
  }) => _guard(() async {
    await _reauthenticate(currentPassword);
    final response = await _auth.updateUser(UserAttributes(password: password));
    await _loadAndEmit(response.user);
  });

  @override
  Future<void> signOut() => _guard(() async {
    await _auth.signOut();
    _emit(null);
  });

  @override
  Future<void> deleteAccount() => _guard(() async {
    if (_auth.currentUser == null) {
      throw const AuthFailure(AuthFailureCode.credencialesInvalidas);
    }
    final response = await _client.functions.invoke(
      'delete-account',
      method: HttpMethod.post,
    );
    if (response.status != 204) {
      throw const AuthFailure(AuthFailureCode.desconocido);
    }
    await _auth.signOut(scope: SignOutScope.local);
    _emit(null);
  });

  @override
  Future<void> markOnboardingCompleted() => _guard(() async {
    final authUser = _auth.currentUser;
    if (authUser == null)
      throw const AuthFailure(AuthFailureCode.credencialesInvalidas);
    final current = await _load(authUser);
    final response = await _auth.updateUser(
      UserAttributes(data: {'onboarding_completed_${current.role.name}': true}),
    );
    await _loadAndEmit(response.user);
  });

  /// Libera la suscripción y el stream.
  Future<void> dispose() async {
    await _subscription.cancel();
    await _changes.close();
  }

  Future<void> _reauthenticate(String? currentPassword) async {
    final authUser = _auth.currentUser;
    if (authUser == null) {
      throw const AuthFailure(AuthFailureCode.credencialesInvalidas);
    }
    if (!_hasPassword(authUser)) return;
    if (currentPassword == null || currentPassword.isEmpty) {
      throw const AuthFailure(AuthFailureCode.credencialesInvalidas);
    }
    await _auth.signInWithPassword(
      email: authUser.email,
      password: currentPassword,
    );
  }

  Future<void> _loadAndEmit(User? authUser) async {
    if (authUser == null) {
      throw const AuthFailure(AuthFailureCode.desconocido);
    }
    _emit(await _load(authUser));
  }

  Future<AppUser> _load(User authUser) async {
    const columns = 'full_name, role';
    final profiles = _client.from('profiles');
    var row = await profiles
        .select(columns)
        .eq('id', authUser.id)
        .maybeSingle();
    if (row == null) {
      final metadata = authUser.userMetadata ?? const <String, dynamic>{};
      final name = (metadata['full_name'] as String?)?.trim();
      final fallback = authUser.email?.split('@').first ?? 'Sin nombre';
      await _client
          .from('profiles')
          .upsert(
            {
              'id': authUser.id,
              'full_name': name == null || name.isEmpty ? fallback : name,
              'role': metadata['role'] == 'coach' ? 'coach' : 'student',
            },
            onConflict: 'id',
            ignoreDuplicates: true,
          );
      row = await _client
          .from('profiles')
          .select(columns)
          .eq('id', authUser.id)
          .single();
    }
    return _user = AppUser(
      id: authUser.id,
      role: row['role'] == 'coach' ? UserRole.coach : UserRole.student,
      name: row['full_name'] as String,
      email: authUser.email ?? '',
      createdAt: DateTime.parse(authUser.createdAt),
      onboardingCompleted: () {
        final metadata = authUser.userMetadata ?? const <String, dynamic>{};
        final role = row!['role'] == 'coach' ? 'coach' : 'student';
        final explicit = metadata['onboarding_completed_$role'];
        if (explicit is bool) return explicit;
        final origin =
            metadata['onboarding_origin_role'] ?? metadata['role'] ?? role;
        return metadata['onboarding_completed'] == true && origin == role;
      }(),
      hasPassword: _hasPassword(authUser),
    );
  }

  bool _hasPassword(User user) =>
      user.identities?.any((identity) => identity.provider == 'email') ?? true;

  void _emit(AppUser? user) {
    _user = user;
    if (!_changes.isClosed) _changes.add(user);
  }

  String _normalize(String email) => email.trim().toLowerCase();

  /// Traduce los errores del proveedor a los del dominio.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthFailure {
      rethrow;
    } on AuthRetryableFetchException {
      throw const AuthFailure(AuthFailureCode.sinConexion);
    } on AuthException catch (error) {
      throw AuthFailure(switch (error.code) {
        'invalid_credentials' ||
        'email_not_confirmed' => AuthFailureCode.credencialesInvalidas,
        'user_already_exists' || 'email_exists' => AuthFailureCode.correoEnUso,
        'otp_expired' => AuthFailureCode.codigoInvalido,
        _ => AuthFailureCode.desconocido,
      });
    } on FunctionException catch (error) {
      throw AuthFailure(
        error.status == 401
            ? AuthFailureCode.credencialesInvalidas
            : AuthFailureCode.desconocido,
      );
    } on ClientException {
      throw const AuthFailure(AuthFailureCode.sinConexion);
    } catch (error) {
      throw AuthFailure(
        isConnectionFailure(error)
            ? AuthFailureCode.sinConexion
            : AuthFailureCode.desconocido,
      );
    }
  }
}
