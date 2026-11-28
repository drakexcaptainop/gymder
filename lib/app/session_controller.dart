import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/auth/auth_repository.dart';

/// Estados del arranque y del guard de rutas.
enum SessionStatus { cargando, sinSesion, enOnboarding, autenticado }

/// Proyección reactiva del puerto de autenticación para el router y las vistas.
class SessionController extends ChangeNotifier {
  SessionController(this._auth) {
    _subscription = _auth.authStateChanges.listen(
      (user) {
        _revision++;
        _accept(user);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (_status == SessionStatus.cargando) _fail(error);
      },
    );
    unawaited(restore());
  }

  final AuthRepository _auth;
  late final StreamSubscription<AppUser?> _subscription;
  SessionStatus _status = SessionStatus.cargando;
  AppUser? _user;
  AuthFailure? _restoreFailure;
  int _revision = 0;
  bool _disposed = false;

  SessionStatus get status => _status;
  AppUser? get user => _user;
  UserRole? get role => _user?.role;
  AuthFailure? get restoreFailure => _restoreFailure;

  /// Restaura la sesión, sin sobreescribir eventos de autenticación recientes.
  Future<void> restore() async {
    final revision = ++_revision;
    _status = SessionStatus.cargando;
    _restoreFailure = null;
    notifyListeners();
    try {
      final user = await _auth.currentUser;
      if (!_disposed && _revision == revision) _accept(user);
    } catch (error) {
      if (!_disposed && _revision == revision) _fail(error);
    }
  }

  void _accept(AppUser? user) {
    _user = user;
    _restoreFailure = null;
    _status = switch (user) {
      null => SessionStatus.sinSesion,
      AppUser(onboardingCompleted: true) => SessionStatus.autenticado,
      AppUser() => SessionStatus.enOnboarding,
    };
    notifyListeners();
  }

  void _fail(Object error) {
    _revision++;
    _restoreFailure = error is AuthFailure
        ? error
        : const AuthFailure(AuthFailureCode.desconocido);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
