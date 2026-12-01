import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_errors.dart';
import '../domain/models/contact_request.dart';

String studentActor(SupabaseClient client, [String? expected]) {
  final id = client.auth.currentUser?.id;
  if (id == null || (expected != null && expected != id)) {
    throw StateError('Sesión inválida');
  }
  return id;
}

Future<T> studentGuard<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on PostgrestException catch (e) {
    final (:code, :message) = postgrestError(e);
    if ((code == 'P0001' &&
            RegExp(
              r'plan_limit_reached|super_interest_limit|undo_limit|coach_unavailable|direct_chat_unavailable|accepted_request_required|blocked_pair|coach_not_owned|plan_not_found|review_not_found|authentication_required|profile_not_found|invalid_contact_participants',
            ).hasMatch(message)) ||
        code == '42501' ||
        code == 'PGRST116' ||
        code == '23503' ||
        (code == '23505' && RegExp(r'uq_|_pkey|_key').hasMatch(message))) {
      throw StateError(message);
    }
    if ((code == '22023' &&
            RegExp(
              r'invalid_swipe|invalid_session|invalid_review_reply|verification_documents_required|invalid_document_path|invalid_dashboard_range|invalid_report_target|invalid_gallery|invalid_public_name|invalid_inquired_plan',
            ).hasMatch(message)) ||
        (code == 'P0001' && message.contains('invalid_inquired_plan')) ||
        (code == '23514' &&
            RegExp(
              r'ck_|plans_title_check|plans_price_check|rating|budget|invalid_inquired_plan|student_profiles_.*_check',
            ).hasMatch(message)) ||
        ['22P02', '22003', '23502'].contains(code)) {
      throw ArgumentError(message);
    }
    rethrow;
  }
}

Future<List<Map<String, dynamic>>> studentPages(
  Future<List<Map<String, dynamic>>> Function(int, int) page,
) async {
  const size = 1000;
  final rows = <Map<String, dynamic>>[];
  for (var start = 0; ; start += size) {
    final part = await page(start, start + size - 1);
    rows.addAll(part);
    if (part.length < size) return rows;
  }
}

Future<ContactRequest> studentMapRequest(
  SupabaseClient client,
  Map<String, dynamic> row,
) async {
  final student = await client
      .from('profiles')
      .select('full_name,avatar_path')
      .eq('id', row['student_id'])
      .maybeSingle();
  final coach = await client
      .from('coaches')
      .select(
        'profile_id,profiles!coaches_profile_id_fkey(full_name,avatar_path)',
      )
      .eq('id', row['coach_id'])
      .maybeSingle();
  final profile = coach?['profiles'] as Map<String, dynamic>?;
  final conversation = await client
      .from('conversations')
      .select('id')
      .eq('student_id', row['student_id'])
      .eq('coach_id', row['coach_id'])
      .maybeSingle();
  return _studentRequestFromRows(row, student, profile, conversation);
}

ContactRequest _studentRequestFromRows(
  Map<String, dynamic> row,
  Map<String, dynamic>? student,
  Map<String, dynamic>? profile,
  Map<String, dynamic>? conversation,
) {
  return ContactRequest(
    id: row['id'] as String,
    studentId: row['student_id'] as String,
    coachId: row['coach_id'] as String,
    studentName: student?['full_name'] as String?,
    studentAvatarPath: student?['avatar_path'] as String?,
    coachName: profile?['full_name'] as String?,
    coachAvatarPath: profile?['avatar_path'] as String?,
    message: row['message'] as String?,
    isSuperInterest: row['is_super_interest'] as bool,
    inquiredPlanId: row['inquired_plan_id'] as String?,
    inquiredPlanTitle: row['inquired_plan_title'] as String?,
    studentGoal: row['student_goal'] as String?,
    status: ContactRequestStatus.values.byName(row['status'] as String),
    conversationId: conversation?['id'] as String?,
    createdAt: DateTime.parse(row['created_at'] as String),
    resolvedAt: row['resolved_at'] == null
        ? null
        : DateTime.parse(row['resolved_at'] as String),
  );
}

/// Resolve visible related rows in bounded batches and retain request ordering.
Future<List<ContactRequest>> studentMapRequests(
  SupabaseClient client,
  List<Map<String, dynamic>> rows,
) async {
  const batchSize = 50;
  final result = <ContactRequest>[];
  for (var offset = 0; offset < rows.length; offset += batchSize) {
    final batch = rows.skip(offset).take(batchSize).toList();
    final studentIds = batch
        .map((r) => r['student_id'] as String)
        .toSet()
        .toList();
    final coachIds = batch.map((r) => r['coach_id'] as String).toSet().toList();
    final students = await studentPages(
      (start, end) async => await client
          .from('profiles')
          .select('id,full_name,avatar_path')
          .inFilter('id', studentIds)
          .order('id')
          .range(start, end),
    );
    final coaches = await studentPages(
      (start, end) async => await client
          .from('coaches')
          .select(
            'id,profile_id,profiles!coaches_profile_id_fkey(full_name,avatar_path)',
          )
          .inFilter('id', coachIds)
          .order('id')
          .range(start, end),
    );
    final conversations = await studentPages(
      (start, end) async => await client
          .from('conversations')
          .select('id,student_id,coach_id')
          .inFilter('student_id', studentIds)
          .inFilter('coach_id', coachIds)
          .order('id')
          .range(start, end),
    );
    final studentById = {for (final r in students) r['id'] as String: r};
    final coachById = {for (final r in coaches) r['id'] as String: r};
    final conversationByPair = {
      for (final r in conversations)
        (r['student_id'] as String, r['coach_id'] as String): r,
    };
    for (final row in batch) {
      final studentId = row['student_id'] as String;
      final coachId = row['coach_id'] as String;
      final coach = coachById[coachId];
      result.add(
        _studentRequestFromRows(
          row,
          studentById[studentId],
          coach?['profiles'] as Map<String, dynamic>?,
          conversationByPair[(studentId, coachId)],
        ),
      );
    }
  }
  return result;
}
