import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/auth/auth_repository.dart';

/// Autenticación de demo en memoria o con persistencia en el dispositivo.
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
  String? _resetEmail;
  String? _recoveryEmail;
  int _nextId = 0;
  bool _disposed = false;

  @override
  Future<AppUser?> get currentUser async {
    await _ready;
    return _user;
  }

  @override
  Future<AppUser?> refreshCurrentUser() => currentUser;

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
      if (!account.verified || !account.matches(password)) {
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
  }) => _saveRegistration(role, name, email, password, update: false);

  @override
  Future<void> updatePendingRegistration({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  }) => _saveRegistration(role, name, email, password, update: true);

  Future<void> _saveRegistration(
    UserRole role,
    String name,
    String email,
    String password, {
    required bool update,
  }) async {
    await _wait();
    final normalized = _normalize(email);
    final previous = _accounts[normalized];
    if (!update &&
        previous != null &&
        !previous.verified &&
        previous.user.role == role &&
        previous.user.name == name.trim() &&
        previous.matches(password)) {
      return;
    }
    if ((!update && previous != null) || previous?.verified == true) {
      throw const AuthFailure(AuthFailureCode.correoEnUso);
    }
    if (update && previous == null) throw _invalidCode;
    if (!_emailPattern.hasMatch(normalized) ||
        name.trim().length < 3 ||
        password.length < 8) {
      throw _invalidCredentials;
    }
    final createdAt = previous?.user.createdAt ?? DateTime.now().toUtc();
    _accounts[normalized] = _MockAccount.withPassword(
      AppUser(
        id:
            previous?.user.id ??
            'local-${createdAt.microsecondsSinceEpoch}-${_nextId++}',
        role: role,
        name: name.trim(),
        email: normalized,
        createdAt: createdAt,
      ),
      password,
    );
    await _persist();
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
    await _openSocialSession(email);
  }

  Future<void> _openSocialSession(String providerEmail) async {
    final existing = _accounts.values
        .where((account) => account.providerEmail == providerEmail)
        .firstOrNull;
    if (existing != null) {
      await _setUser(existing.user);
      return;
    }
    if (_accounts.containsKey(providerEmail)) {
      throw const AuthFailure(AuthFailureCode.correoEnUso);
    }
    final user = _demoUser(providerEmail).withCredentials(hasPassword: false);
    _accounts[providerEmail] = _MockAccount(
      user,
      null,
      verified: true,
      providerEmail: providerEmail,
    );
    _deletedDemoEmails.remove(providerEmail);
    await _setUser(user);
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    await _wait();
    final normalized = _normalize(email);
    if (!_emailPattern.hasMatch(normalized)) throw _invalidCredentials;
    _resetEmail = normalized;
  }

  @override
  Future<AuthCallbackResult> handleAuthCallback(Uri uri) async {
    await _wait();
    final params = {
      ...Uri.splitQueryString(uri.fragment),
      ...uri.queryParameters,
    };
    if (params.containsKey('error')) throw _invalidCode;
    if (params['type'] == 'recovery') {
      final email = _resetEmail;
      if (params['code'] != 'mock-recovery' ||
          email == null ||
          _accounts[email]?.verified != true) {
        throw _invalidCode;
      }
      _resetEmail = null;
      _recoveryEmail = email;
      return AuthCallbackResult.passwordRecovery;
    }
    final email = switch (params['code']) {
      'mock-google' => 'jorge.google@correo.com',
      'mock-apple' => 'jorge.apple@correo.com',
      _ => throw _invalidCode,
    };
    await _openSocialSession(email);
    return AuthCallbackResult.signedIn;
  }

  @override
  Future<void> completePasswordRecovery(String password) async {
    await _wait();
    final account = _accounts[_recoveryEmail];
    if (account == null || password.length < 8) throw _invalidCredentials;
    _recoveryEmail = null;
    await _setPassword(account.user, password);
  }

  @override
  Future<void> changeEmail({
    required String email,
    String? currentPassword,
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
    final previous = _accounts.remove(user.email);
    _deletedDemoEmails.add(user.email);
    _deletedDemoEmails.remove(normalized);
    _accounts[normalized] = previous == null
        ? _MockAccount.withPassword(updated, currentPassword!, verified: true)
        : (previous..user = updated);
    await _setUser(updated);
  }

  @override
  Future<void> changePassword({
    required String password,
    String? currentPassword,
  }) async {
    await _wait();
    final user = _reauthenticate(currentPassword);
    if (password.length < 8) throw _invalidCredentials;
    await _setPassword(user, password);
  }

  Future<void> _setPassword(AppUser user, String password) {
    final updated = user.withCredentials(hasPassword: true);
    _accounts[user.email] = _MockAccount.withPassword(
      updated,
      password,
      verified: true,
      providerEmail: _accounts[user.email]?.providerEmail,
    );
    return _setUser(updated);
  }

  AppUser _reauthenticate(String? password) {
    final user = _user;
    if (user == null) throw _invalidCredentials;
    final account = _accounts[user.email];
    if (!user.hasPassword &&
        account?.providerEmail != null &&
        password == null) {
      return user;
    }
    if (password == null || password.isEmpty || password == 'error') {
      throw _invalidCredentials;
    }
    if (account != null
        ? !account.matches(password)
        : user.id.startsWith('local-')) {
      throw _invalidCredentials;
    }
    return user;
  }

  @override
  Future<void> signOut() async {
    await _wait();
    _recoveryEmail = null;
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
      if (data.containsKey('accounts')) {
        final accounts = (data['accounts'] as List).map((entry) {
          final user = _decodeUser(entry['user'] as Map<String, dynamic>);
          return MapEntry(
            user.email,
            _MockAccount(
              user,
              entry['hash'] as String?,
              verified: entry['verified'] as bool,
              providerEmail: entry['providerEmail'] as String?,
            ),
          );
        }).toList();
        final deleted = (data['deleted'] as List).cast<String>().toList();
        final active = data['active'] as Map<String, dynamic>?;
        _user = active == null ? null : _decodeUser(active);
        _accounts.addEntries(accounts);
        _deletedDemoEmails.addAll(deleted);
      } else {
        final user = _user = _decodeUser(data);
        // Las versiones anteriores no podían recuperar sus credenciales.
        if (user.id.startsWith('local-')) _deletedDemoEmails.add(user.email);
      }
    } catch (_) {
      // Una sesión guardada con formato inválido se trata como sesión ausente.
    }
  }

  AppUser _decodeUser(Map<String, dynamic> data) => AppUser(
    id: data['id'] as String,
    role: UserRole.values.byName(data['role'] as String),
    name: data['name'] as String,
    email: data['email'] as String,
    photoUrl: data['photoUrl'] as String?,
    city: data['city'] as String?,
    adFree: data['adFree'] as bool,
    onboardingCompleted: data['onboardingCompleted'] as bool,
    hasPassword: data['hasPassword'] as bool? ?? true,
    createdAt: DateTime.parse(data['createdAt'] as String),
  );

  Future<void> _setUser(AppUser? user) {
    _user = user;
    _changes.add(user);
    return _persist();
  }

  Map<String, Object?> _encodeUser(AppUser user) => {
    'id': user.id,
    'role': user.role.name,
    'name': user.name,
    'email': user.email,
    'photoUrl': user.photoUrl,
    'city': user.city,
    'adFree': user.adFree,
    'onboardingCompleted': user.onboardingCompleted,
    'hasPassword': user.hasPassword,
    'createdAt': user.createdAt.toIso8601String(),
  };

  Future<void> _persist() {
    final preferences = _preferences;
    if (preferences == null) return Future<void>.value();
    final user = _user;
    final snapshot =
        user == null && _accounts.isEmpty && _deletedDemoEmails.isEmpty
        ? null
        : jsonEncode({
            'active': user == null ? null : _encodeUser(user),
            'accounts': [
              for (final account in _accounts.values)
                {
                  'user': _encodeUser(account.user),
                  'hash': account.passwordHash,
                  'verified': account.verified,
                  'providerEmail': account.providerEmail,
                },
            ],
            'deleted': _deletedDemoEmails.toList(),
          });
    _writes = _writes.then((_) async {
      try {
        if (snapshot == null) {
          await preferences.remove(_sessionKey);
        } else {
          await preferences.setString(_sessionKey, snapshot);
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
  _MockAccount(
    this.user,
    this.passwordHash, {
    this.verified = false,
    this.providerEmail,
  });
  _MockAccount.withPassword(
    AppUser user,
    String password, {
    bool verified = false,
    String? providerEmail,
  }) : this(
         user,
         _hash(user, password),
         verified: verified,
         providerEmail: providerEmail,
       );

  AppUser user;
  final String? passwordHash;
  final String? providerEmail;
  bool verified;

  bool matches(String password) => passwordHash == _hash(user, password);

  static String _hash(AppUser user, String password) =>
      sha256.convert(utf8.encode('${user.id}:$password')).toString();
}
