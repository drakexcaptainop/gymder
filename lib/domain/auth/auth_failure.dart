import 'dart:async';

import 'socket_failure_stub.dart' if (dart.library.io) 'socket_failure_io.dart';

/// Motivo de fallo de autenticación independiente del proveedor.
enum AuthFailureCode {
  credencialesInvalidas,
  correoEnUso,
  codigoInvalido,
  sinConexion,
  desconocido,
}

/// Error del puerto de autenticación con un código apto para la UI.
class AuthFailure implements Exception {
  const AuthFailure(this.code);

  final AuthFailureCode code;

  @override
  String toString() => 'AuthFailure(${code.name})';
}

bool isConnectionFailure(Object error) =>
    error is TimeoutException || isSocketFailure(error);
