import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

String catalogActor(SupabaseClient client, String supplied) {
  final id = client.auth.currentUser?.id;
  if (id == null || id != supplied) throw StateError('Identidad inválida');
  return id;
}

Future<T> catalogErrors<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } on PostgrestException catch (e) {
    // Some SDK versions wrap maybeSingle errors in an HTTP status exception.
    var code = e.code;
    var message = '${e.message} ${e.details ?? ''}';
    if (code == '400' || code == '403' || code == '404') {
      try {
        final body = jsonDecode(e.message);
        if (body is Map && body['code'] is String) {
          code = body['code'] as String;
          message = '${body['message'] ?? ''} ${body['details'] ?? ''}';
        }
      } on FormatException {
        // Preserve non-PostgREST errors unchanged.
      }
    }
    const stateMessages = [
      'accepted_request_required',
      'review_not_found',
      'coach_not_owned',
      'authentication_required',
      'blocked_pair',
      'profile_not_found',
      'coach_unavailable',
    ];
    const argumentMessages = ['invalid_review_reply', 'invalid_inquired_plan'];
    if (code == '42501' ||
        code == '23503' ||
        (code == 'P0001' && stateMessages.any(message.contains)) ||
        (code == '23505' &&
            (message.contains('uq_reviews_student_coach') ||
                message.contains('favorites_pkey')))) {
      throw StateError(e.message);
    }
    if (['22P02', '22003', '23502'].contains(code) ||
        (code == '23514' &&
            (message.contains('check') ||
                message.contains('rating') ||
                message.contains('ck_'))) ||
        (code == '22023' && argumentMessages.any(message.contains))) {
      throw ArgumentError(e.message);
    }
    rethrow;
  }
}

Future<List<Map<String, dynamic>>> catalogPages(
  Future<List<Map<String, dynamic>>> Function(int from, int to) fetch,
) async {
  const size = 500;
  final result = <Map<String, dynamic>>[];
  for (var offset = 0; ; offset += size) {
    final page = await fetch(offset, offset + size - 1);
    result.addAll(page);
    if (page.length < size) return result;
  }
}
