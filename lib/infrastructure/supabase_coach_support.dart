import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_errors.dart';

Future<T> coachGuard<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on PostgrestException catch (e) {
    final (:code, :message) = postgrestError(e);
    const state = [
      'plan_limit_reached',
      'coach_not_owned',
      'plan_not_found',
      'authentication_required',
      'profile_not_found',
    ];
    const argument = [
      'verification_documents_required',
      'invalid_document_path',
      'invalid_dashboard_range',
      'invalid_gallery',
      'invalid_public_name',
    ];
    if (code == '42501' ||
        code == 'PGRST116' ||
        code == '23503' ||
        (code == 'P0001' && state.any(message.contains)) ||
        (code == '23505' && message.contains('duplicate'))) {
      throw StateError(message);
    }
    if ((code == 'P0001' && message.contains('gallery_limit_reached')) ||
        (code == '22023' && argument.any(message.contains)) ||
        ['22P02', '22003', '23502'].contains(code) ||
        (code == '23514' &&
            (message.contains('ck_') ||
                message.contains('plans_title_check') ||
                message.contains('plans_price_check')))) {
      throw ArgumentError(message);
    }
    rethrow;
  }
}

String coachActor(SupabaseClient client, [String? supplied]) {
  final id = client.auth.currentUser?.id;
  if (id == null || (supplied != null && supplied != id))
    throw StateError('Identidad no válida');
  return id;
}

String coachSnake(String value) =>
    value.replaceAllMapped(RegExp(r'[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');
