import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/coach.dart';
import '../../domain/models/swipe.dart';
import '../../domain/repositories/coach_repository.dart';
import '../../domain/repositories/swipe_repository.dart';
import '../supabase_student_support.dart';

class SupabaseSwipeRepository implements SwipeRepository {
  SupabaseSwipeRepository(this._client, {required CoachRepository coaches})
    : _coaches = coaches;
  final SupabaseClient _client;
  final CoachRepository _coaches;
  Swipe _swipe(Map<String, dynamic> r) => Swipe(
    id: r['id'] as String,
    studentId: r['student_id'] as String,
    coachId: r['coach_id'] as String,
    // Los swipes históricos también pueden contener el valor legado.
    type: switch (r['type']) {
      'like' || 'super_interest' => SwipeType.favorite,
      'pass' => SwipeType.pass,
      final value => throw FormatException('Tipo de swipe desconocido: $value'),
    },
    sessionId: r['session_id'] as String,
    createdAt: DateTime.parse(r['created_at'] as String),
  );
  SwipeLimits _limits(Map<String, dynamic> r) => SwipeLimits(
    undosUsedInSession: r['undos_used_in_session'] as int,
    hasUndoableSwipe: r['has_undoable_swipe'] as bool,
  );
  @override
  Future<SwipeResult> recordSwipe({
    required String studentId,
    required String coachId,
    required SwipeType type,
    required String sessionId,
    String? message,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) => studentGuard(() async {
    studentActor(_client, studentId);
    final r = Map<String, dynamic>.from(
      await _client.rpc(
            'record_swipe',
            params: {
              'p_coach_id': coachId,
              'p_type': type == SwipeType.favorite ? 'like' : 'pass',
              'p_session_id': sessionId,
              'p_message': message,
              'p_inquired_plan_id': inquiredPlanId,
              'p_inquired_plan_title': inquiredPlanTitle,
            },
          )
          as Map,
    );
    return SwipeResult(
      swipe: _swipe(Map<String, dynamic>.from(r['swipe'] as Map)),
      contactRequest: r['contact_request'] == null
          ? null
          : await studentMapRequest(
              _client,
              Map<String, dynamic>.from(r['contact_request'] as Map),
            ),
      isMatch: r['is_match'] as bool,
      limits: _limits(Map<String, dynamic>.from(r['limits'] as Map)),
    );
  });
  @override
  Future<Swipe?> undoLastSwipe({
    required String studentId,
    required String sessionId,
  }) => studentGuard(() async {
    studentActor(_client, studentId);
    final r = await _client.rpc(
      'undo_last_swipe',
      params: {'p_session_id': sessionId},
    );
    return r == null ? null : _swipe(Map<String, dynamic>.from(r as Map));
  });
  Future<List<Swipe>> _all(
    String id, {
    String? sessionId,
    bool descending = false,
  }) async {
    final rows = await studentPages((start, end) async {
      var q = _client.from('swipes').select().eq('student_id', id);
      if (sessionId != null) q = q.eq('session_id', sessionId);
      return await q
          .order('created_at', ascending: !descending)
          .order('id', ascending: !descending)
          .range(start, end);
    });
    return rows.map(_swipe).toList();
  }

  @override
  Future<List<Swipe>> getSessionSwipes({
    required String studentId,
    required String sessionId,
  }) => studentGuard(() async {
    studentActor(_client, studentId);
    return _all(studentId, sessionId: sessionId);
  });
  @override
  Future<Set<String>> getSeenCoachIds({
    required String studentId,
    required String sessionId,
  }) => studentGuard(() async {
    studentActor(_client, studentId);
    return (await _all(studentId))
        .where((s) => s.sessionId == sessionId || s.type != SwipeType.pass)
        .map((s) => s.coachId)
        .toSet();
  });
  @override
  Future<List<Coach>> getPassedCoaches(String studentId) => studentGuard(
    () async {
      studentActor(_client, studentId);
      final seen = <String>{};
      final result = <Coach>[];
      for (final swipe in await _all(studentId, descending: true)) {
        if (!seen.add(swipe.coachId) || swipe.type != SwipeType.pass) continue;
        final coach = await _coaches.getCoachById(swipe.coachId);
        if (coach != null && coach.isAvailable && !coach.isPaused) {
          result.add(coach);
        }
      }
      return result;
    },
  );
  @override
  Future<void> resetPassedCoaches({
    required String studentId,
    required String sessionId,
  }) => studentGuard(() async {
    studentActor(_client, studentId);
    await _client.rpc('reset_passed_coaches');
  });
  @override
  Future<SwipeLimits> getSwipeLimits({
    required String studentId,
    required String sessionId,
  }) => studentGuard(() async {
    studentActor(_client, studentId);
    return _limits(
      Map<String, dynamic>.from(
        await _client.rpc(
              'get_swipe_limits',
              params: {'p_session_id': sessionId},
            )
            as Map,
      ),
    );
  });
}
