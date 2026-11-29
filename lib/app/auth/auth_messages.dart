import '../../domain/auth/auth_repository.dart';

const showMockAuthHints = bool.fromEnvironment('SHOW_MOCK_AUTH_HINTS');

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

AuthFailure authFailure(Object error) => switch (error) {
  AuthFailure() => error,
  _ when isConnectionFailure(error) => const AuthFailure(
    AuthFailureCode.sinConexion,
  ),
  _ => const AuthFailure(AuthFailureCode.desconocido),
};

/// Mensajes de autenticación para presentar al usuario en español.
String authMessage(AuthFailure failure) => switch (failure.code) {
  AuthFailureCode.credencialesInvalidas =>
    'Correo o contraseña incorrectos. Inténtalo de nuevo.',
  AuthFailureCode.correoEnUso => 'Ya existe una cuenta con este correo.',
  AuthFailureCode.codigoInvalido =>
    'El código no es válido. Inténtalo de nuevo.',
  AuthFailureCode.sinConexion =>
    'Sin conexión. Revisa tu internet y vuelve a intentarlo.',
  AuthFailureCode.desconocido =>
    'Algo salió mal. Vuelve a intentarlo en un momento.',
};

/// Validación compartida por formularios de correo.
String? emailError(String value) => _emailPattern.hasMatch(value.trim())
    ? null
    : 'Escribe un correo con formato válido';
