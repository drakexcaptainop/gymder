import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/repositories/contact_request_repository.dart';
import '../supabase_student_support.dart';

class SupabaseContactRequestRepository implements ContactRequestRepository {
  SupabaseContactRequestRepository(this._client);
  final SupabaseClient _client;
  @override
  Future<ContactRequest> createRequest({
    required String studentId,
    required String coachId,
    String? message,
    bool isSuperInterest = false,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? studentGoal,
  }) => studentGuard(() async {
    studentActor(_client, studentId);
    final text = message?.trim();
    final row = await _client
        .from('contact_requests')
        .insert({
          'student_id': studentId,
          'coach_id': coachId,
          'message': text == null || text.isEmpty ? null : text,
          'is_super_interest': isSuperInterest,
          'inquired_plan_id': inquiredPlanId,
          'inquired_plan_title': inquiredPlanTitle,
          'student_goal': studentGoal,
        })
        .select()
        .single();
    return studentMapRequest(_client, row);
  });
  Future<List<ContactRequest>> _list(String column, String id) =>
      studentGuard(() async {
        final rows = await studentPages(
          (start, end) async => await _client
              .from('contact_requests')
              .select()
              .eq(column, id)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .range(start, end),
        );
        return Future.wait(rows.map((r) => studentMapRequest(_client, r)));
      });
  @override
  Future<List<ContactRequest>> getStudentRequests(String studentId) async {
    studentActor(_client, studentId);
    return _list('student_id', studentId);
  }

  @override
  Future<List<ContactRequest>> getCoachRequests(String coachId) async {
    studentActor(_client);
    return _list('coach_id', coachId);
  }

  @override
  Future<ContactRequest> resolveRequest({
    required String requestId,
    required String coachId,
    required ContactRequestStatus status,
  }) => studentGuard(() async {
    studentActor(_client);
    if (status != ContactRequestStatus.accepted &&
        status != ContactRequestStatus.declined) {
      throw ArgumentError('Estado inválido');
    }
    final row = await _client
        .from('contact_requests')
        .update({'status': status.name})
        .eq('id', requestId)
        .eq('coach_id', coachId)
        .eq('status', 'pending')
        .select()
        .maybeSingle();
    if (row == null) throw StateError('Solicitud no encontrada');
    return studentMapRequest(_client, row);
  });
  @override
  Future<ContactRequest> cancelRequest(String requestId) =>
      studentGuard(() async {
        final id = studentActor(_client);
        final row = await _client
            .from('contact_requests')
            .update({'status': 'cancelled'})
            .eq('id', requestId)
            .eq('student_id', id)
            .eq('status', 'pending')
            .select()
            .maybeSingle();
        if (row == null) throw StateError('Solicitud no encontrada');
        return studentMapRequest(_client, row);
      });
  @override
  Future<void> deleteRequestsForCoach(String coachId) => studentGuard(() async {
    studentActor(_client);
    await _client.rpc('delete_coach_requests', params: {'p_coach_id': coachId});
  });
}
