import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Código y mensaje de un error de PostgREST.
///
/// En consultas con `single`/`maybeSingle` el SDK entrega el estado HTTP como
/// código y el JSON completo como mensaje; aquí se recupera el código real.
({String? code, String message}) postgrestError(PostgrestException error) {
  if (error.message.startsWith('{')) {
    try {
      final body = jsonDecode(error.message);
      if (body is Map && body['code'] is String) {
        return (
          code: body['code'] as String,
          message: '${body['message'] ?? ''} ${body['details'] ?? ''}',
        );
      }
    } on FormatException {
      // No es un cuerpo de PostgREST; se conserva tal cual.
    }
  }
  return (code: error.code, message: '${error.message} ${error.details ?? ''}');
}
