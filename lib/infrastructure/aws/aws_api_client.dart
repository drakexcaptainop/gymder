import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

typedef AwsJson = Map<String, Object?>;
typedef AwsIdentity = ({String userId, String idToken});

abstract interface class AwsTokenSource {
  Future<AwsIdentity?> get identity;

  /// Refresca solo la sesión que originó la solicitud.
  Future<AwsIdentity?> refreshIdentity(AwsIdentity rejected);

  /// Descarta la sesión cuando el servidor vuelve a rechazarla.
  Future<void> expireIdentity(AwsIdentity rejected);
}

class AwsApiException implements Exception {
  const AwsApiException(this.code, this.message, {this.detail, this.status});

  final String code;
  final String message;
  final Object? detail;
  final int? status;

  @override
  String toString() => message;
}

class AwsApiClient {
  AwsApiClient({
    required String apiUrl,
    http.Client? httpClient,
    AwsTokenSource? tokens,
    Duration timeout = const Duration(seconds: 20),
  }) : _base = Uri.parse(apiUrl),
       _http = httpClient ?? http.Client(),
       _tokens = tokens,
       _timeout = timeout;

  final Uri _base;
  final http.Client _http;
  final AwsTokenSource? _tokens;
  final Duration _timeout;

  Future<String?> get currentUserId async => (await _tokens?.identity)?.userId;

  Future<Object?> call(
    String port,
    String method, [
    AwsJson arguments = const {},
  ]) async {
    final identity = await _tokens?.identity;
    try {
      return await _post(port, method, arguments, identity?.idToken);
    } on AwsApiException catch (error) {
      if (error.code != 'unauthenticated' || identity == null) rethrow;
      final refreshed = await _tokens!.refreshIdentity(identity);
      if (refreshed == null || refreshed.userId != identity.userId) rethrow;
      try {
        return await _post(port, method, arguments, refreshed.idToken);
      } on AwsApiException catch (retryError) {
        if (retryError.code == 'unauthenticated') {
          await _tokens.expireIdentity(refreshed);
        }
        rethrow;
      }
    }
  }

  Future<Object?> _post(
    String port,
    String method,
    AwsJson arguments,
    String? token,
  ) async {
    final path = _base.path.replaceFirst(RegExp(r'/+$'), '');
    final endpoint = _base.replace(path: '$path/v1/$port/$method');
    final abort = Completer<void>();
    final request =
        http.AbortableRequest('POST', endpoint, abortTrigger: abort.future)
          ..headers['Content-Type'] = 'application/json'
          ..bodyBytes = utf8.encode(jsonEncode(arguments));
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    final http.Response response;
    try {
      response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            _timeout,
            onTimeout: () {
              abort.complete();
              throw const AwsApiException(
                'network',
                'El servidor tardó demasiado en responder.',
              );
            },
          );
    } on http.ClientException {
      throw const AwsApiException(
        'network',
        'No se pudo conectar al servidor.',
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      // API Gateway puede rechazar una solicitud antes de ejecutar Lambda.
    }
    final envelope = decoded is Map<String, Object?> ? decoded : const {};
    final error = envelope['error'];
    if (error is Map<String, Object?>) {
      final code = error['code'] as String? ?? 'internal';
      final message = error['message'] as String? ?? 'Error del servidor.';
      switch (code) {
        case 'state_error':
          throw StateError(message);
        case 'argument_error':
          throw ArgumentError(message);
        default:
          throw AwsApiException(
            code,
            message,
            detail: error['detail'],
            status: response.statusCode,
          );
      }
    }
    if (response.statusCode == 200 && envelope.containsKey('data')) {
      return envelope['data'];
    }
    final (code, message) = switch (response.statusCode) {
      401 => ('unauthenticated', 'La sesión ha expirado.'),
      403 => ('forbidden', 'No tienes permiso para realizar esta operación.'),
      404 => ('not_found', 'El recurso no se encontró.'),
      _ => ('internal', 'El servidor devolvió una respuesta inesperada.'),
    };
    throw AwsApiException(
      code,
      envelope['message'] as String? ?? message,
      status: response.statusCode,
    );
  }
}
