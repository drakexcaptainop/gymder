import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/auth/auth_repository.dart';

/// Autenticación de demo en memoria con restauración opcional de la sesión.
class MockAuthRepository implements AuthRepository {
  MockAuthRepository({
    this.latency = const Duration(milliseconds: 250),
    SharedPreferencesAsync? preferences,
  }) : _preferences = preferences;

  /// Usa el almacenamiento del dispositivo si el plugin está disponible.
  factory MockAuthRepository.persistent() {
    SharedPreferencesAsync? preferences;
    try {
      preferences = SharedPreferencesAsync();
    } on StateError {
      // Algunos anfitriones de pruebas no registran el plugin nativo.
    }
    return MockAuthRepository(preferences: preferences);
  }

  static const _sessionKey = 'itsgymtastic.mock.session';
  static const _invalidCredentials = AuthFailure(
    AuthFailureCode.credencialesInvalidas,
  );
  static const _invalidCode = AuthFailure(AuthFailureCode.codigoInvalido);
  static const _unknown = AuthFailure(AuthFailureCode.desconocido);
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  final Duration latency;
  final SharedPreferencesAsync? _preferences;
  final _changes = StreamController<AppUser?>.broadcast();
  final _accounts = <String, _MockAccount>{};
  final _deletedDemoEmails = <String>{};
  Future<void> _writes = Future<void>.value();
  late final Future<void> _ready = _restore();
  AppUser? _user;
  int _nextId = 0;
  bool _disposed = false;

  @override
  Future<AppUser?> get currentUser async {
    await _ready;
    return _user;
  }

  @override
  Stream<AppUser?> get authStateChanges => _changes.stream;

  Future<void> _wait() async {
    await _ready;
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (_disposed) throw _unknown;
  }

  String _normalize(String email) => email.trim().toLowerCase();

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    await _wait();
    final normalized = _normalize(email);
    if (!_emailPattern.hasMatch(normalized) ||
        password.isEmpty ||
        password == 'error') {
      throw _invalidCredentials;
    }
    final account = _accounts[normalized];
    if (account != null) {
      if (!account.verified || password != account.password) {
        throw _invalidCredentials;
      }
      await _setUser(account.user);
      return;
    }
    if (_deletedDemoEmails.contains(normalized)) throw _invalidCredentials;
    await _setUser(_demoUser(normalized));
  }

  @override
  Future<void> signUp({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  }) async {
    await _wait();
    final normalized = _normalize(email);
    if (_accounts.containsKey(normalized)) {
      throw const AuthFailure(AuthFailureCode.correoEnUso);
    }
    if (!_emailPattern.hasMatch(normalized) ||
        name.trim().length < 3 ||
        password.length < 8) {
      throw _invalidCredentials;
    }
    final createdAt = DateTime.now().toUtc();
    _accounts[normalized] = _MockAccount(
      AppUser(
        id: 'local-${createdAt.microsecondsSinceEpoch}-${_nextId++}',
        role: role,
        name: name.trim(),
        email: normalized,
        createdAt: createdAt,
      ),
      password,
    );
  }

  @override
  Future<void> verifyEmailCode({
    required String email,
    required String code,
  }) async {
    await _wait();
    final account = _accounts[_normalize(email)];
    if (code != '123456' || account == null || account.verified) {
      throw _invalidCode;
    }
    account.verified = true;
    await _setUser(account.user);
  }

  @override
  Future<void> resendVerificationCode({required String email}) async {
    await _wait();
    final account = _accounts[_normalize(email)];
    if (account == null || account.verified) throw _invalidCode;
  }

  @override
  Future<void> signInWithGoogle() => _signInSocial('jorge.google@correo.com');

  @override
  Future<void> signInWithApple() => _signInSocial('jorge.apple@correo.com');

  Future<void> _signInSocial(String email) async {
    await _wait();
    _deletedDemoEmails.remove(email);
    await _setUser(_demoUser(email));
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    await _wait();
    if (!_emailPattern.hasMatch(_normalize(email))) throw _invalidCredentials;
  }

  @override
  Future<void> changeEmail({
    required String email,
    required String currentPassword,
  }) async {
    await _wait();
    final user = _reauthenticate(currentPassword);
    final normalized = _normalize(email);
    if (!_emailPattern.hasMatch(normalized)) throw _invalidCredentials;
    if (normalized == user.email) return;
    if (_accounts.containsKey(normalized)) {
      throw const AuthFailure(AuthFailureCode.correoEnUso);
    }
    final updated = user.withEmail(normalized);
    _accounts.remove(user.email);
    _deletedDemoEmails.add(user.email);
    _deletedDemoEmails.remove(normalized);
    _accounts[normalized] = _MockAccount(updated, currentPassword)
      ..verified = true;
    await _setUser(updated);
  }

  @override
  Future<void> changePassword({
    required String password,
    required String currentPassword,
  }) async {
    await _wait();
    final user = _reauthenticate(currentPassword);
    if (password.length < 8) throw _invalidCredentials;
    _accounts[user.email] = _MockAccount(user, password)..verified = true;
  }

  AppUser _reauthenticate(String password) {
    final user = _user;
    if (user == null || password.isEmpty || password == 'error') {
      throw _invalidCredentials;
    }
    final account = _accounts[user.email];
    if (account != null && password != account.password) {
      throw _invalidCredentials;
    }
    return user;
  }

  @override
  Future<void> signOut() async {
    await _wait();
    await _setUser(null);
  }

  @override
  Future<void> deleteAccount() async {
    await _wait();
    final user = _user;
    if (user == null) throw _unknown;
    _accounts.remove(user.email);
    _deletedDemoEmails.add(user.email);
    await _setUser(null);
  }

  @override
  Future<void> markOnboardingCompleted() async {
    await _wait();
    final user = _user;
    if (user == null) throw _unknown;
    if (user.onboardingCompleted) return;
    final updated = user.completeOnboarding();
    final account = _accounts[user.email];
    if (account != null) account.user = updated;
    await _setUser(updated);
  }

  AppUser _demoUser(String email) {
    final isCoach = email.startsWith('coach');
    return AppUser(
      id: isCoach
          ? '10000000-0000-4000-8000-000000000002'
          : '10000000-0000-4000-8000-000000000005',
      role: isCoach ? UserRole.coach : UserRole.student,
      name: isCoach ? 'Carlos Mendoza' : 'Jorge Barahona',
      email: email,
      city: isCoach ? 'La Paz' : null,
      onboardingCompleted: true,
      createdAt: DateTime.utc(2026, 10, isCoach ? 2 : 5, 12),
    );
  }

  Future<void> _restore() async {
    final preferences = _preferences;
    if (preferences == null) return;
    try {
      final raw = await preferences.getString(_sessionKey);
      if (raw == null || _disposed) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _user = AppUser(
        id: data['id'] as String,
        role: UserRole.values.byName(data['role'] as String),
        name: data['name'] as String,
        email: data['email'] as String,
        photoUrl: data['photoUrl'] as String?,
        city: data['city'] as String?,
        adFree: data['adFree'] as bool,
        onboardingCompleted: data['onboardingCompleted'] as bool,
        createdAt: DateTime.parse(data['createdAt'] as String),
      );
    } on Exception {
      // Un almacenamiento inaccesible permite usar la demo durante esta ejecución.
    } on TypeError {
      // Una sesión guardada con formato inválido se trata como sesión ausente.
    }
  }

  Future<void> _setUser(AppUser? user) {
    _user = user;
    _changes.add(user);
    final preferences = _preferences;
    if (preferences == null) return Future<void>.value();
    _writes = _writes.then((_) async {
      try {
        if (user == null) {
          await preferences.remove(_sessionKey);
        } else {
          await preferences.setString(
            _sessionKey,
            jsonEncode({
              'id': user.id,
              'role': user.role.name,
              'name': user.name,
              'email': user.email,
              'photoUrl': user.photoUrl,
              'city': user.city,
              'adFree': user.adFree,
              'onboardingCompleted': user.onboardingCompleted,
              'createdAt': user.createdAt.toIso8601String(),
            }),
          );
        }
      } on Exception {
        // Los cambios se mantienen disponibles en memoria.
      }
    });
    return _writes;
  }

  /// Libera el stream al desmontar la raíz de composición.
  void dispose() {
    _disposed = true;
    unawaited(_changes.close());
  }
}

class _MockAccount {
  _MockAccount(this.user, this.password);

  AppUser user;
  final String password;
  bool verified = false;
}
