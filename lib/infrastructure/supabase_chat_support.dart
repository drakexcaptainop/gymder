import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_errors.dart';

String chatActor(SupabaseClient client, [String? supplied]) {
  final id = client.auth.currentUser?.id;
  if (id == null || (supplied != null && supplied != id)) {
    throw StateError('Sesión inválida o identidad incorrecta');
  }
  return id;
}

Future<T> chatRequest<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on PostgrestException catch (e) {
    final (:code, :message) = postgrestError(e);
    if (code == '42501' ||
        code == 'PGRST116' ||
        code == '23503' ||
        (code == '23505' &&
            (message.contains('duplicate') || message.contains('unique'))) ||
        (code == 'P0001' &&
            RegExp(
              r'plan_limit_reached|super_interest_limit|undo_limit|coach_unavailable|direct_chat_unavailable|accepted_request_required|blocked_pair|coach_not_owned|plan_not_found|review_not_found|authentication_required|profile_not_found|invalid_contact_participants',
            ).hasMatch(message))) {
      throw StateError(message);
    }
    if (['22P02', '22003', '23502'].contains(code) ||
        (code == '23514' &&
            (message.contains('ck_') ||
                message.contains('_check') ||
                message.contains('invalid_inquired_plan'))) ||
        (code == '22023' &&
            RegExp(
              r'invalid_report_target|invalid_session|invalid_swipe|invalid_review_reply|verification_documents_required|invalid_document_path|invalid_dashboard_range|invalid_gallery|invalid_public_name',
            ).hasMatch(message))) {
      throw ArgumentError(message);
    }
    rethrow;
  }
}

String chatSnake(String name) =>
    name.replaceAllMapped(RegExp(r'[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');
DateTime chatDate(Object? value) => DateTime.parse(value as String).toUtc();
DateTime? chatOptionalDate(Object? value) =>
    value == null ? null : chatDate(value);
