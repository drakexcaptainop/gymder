import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/domain/repositories/coach_repository.dart';
import 'package:gymder/infrastructure/repositories/supabase_swipe_repository.dart';
import 'supabase_student_test_support.dart';

class Coaches implements CoachRepository {
  @override
  Future<Coach?> getCoachById(String id) async => null;
  @override
  Future<List<Coach>> getDiscoveryCoaches() async => [];
  @override
  Future<List<Coach>> getCoachesBySpecialty(String specialty) async => [];
}

final swipe = {
  'id': 's',
  'student_id': actor,
  'coach_id': 'c',
  'type': 'pass',
  'session_id': 'session',
  'created_at': '2026-01-01T00:00:00Z',
};
final limits = {
  'super_interests_used_today': 1,
  'undos_used_in_session': 0,
  'has_undoable_swipe': true,
};
void main() {
  late StudentServer server;
  late SupabaseSwipeRepository repo;
  setUp(() async {
    server = StudentServer();
    await server.signIn();
    repo = SupabaseSwipeRepository(server.client, coaches: Coaches());
  });
  tearDown(() => server.client.dispose());
  test('RPC conserva cupo compartido y envía parámetros', () async {
    server.respond = (r) async {
      expect(r.url.path, endsWith('/rpc/record_swipe'));
      final body = jsonDecode(r.body) as Map;
      expect(body['p_type'], 'super_interest');
      expect(body['p_session_id'], 'session');
      expect(body['p_coach_id'], 'c');
      return jsonResponse({
        'swipe': {...swipe, 'type': 'super_interest'},
        'contact_request': null,
        'is_match': false,
        'limits': limits,
      }, r);
    };
    final result = await repo.recordSwipe(
      studentId: actor,
      coachId: 'c',
      type: SwipeType.superInterest,
      sessionId: 'session',
    );
    expect(result.swipe.type, SwipeType.superInterest);
    expect(result.limits.canSuperInterest, false);
  });
  test('consulta filtros y orden y admite deshacer vacío', () async {
    server.respond = (r) async =>
        jsonResponse(r.url.path.endsWith('/swipes') ? [swipe] : null, r);
    expect(
      (await repo.getSessionSwipes(
        studentId: actor,
        sessionId: 'session',
      )).single.coachId,
      'c',
    );
    expect(server.requests.last.url.queryParameters['student_id'], 'eq.$actor');
    expect(
      server.requests.last.url.queryParameters['session_id'],
      'eq.session',
    );
    expect(await repo.getSeenCoachIds(studentId: actor, sessionId: 'session'), {
      'c',
    });
    expect(await repo.getPassedCoaches(actor), isEmpty);
    expect(
      await repo.undoLastSwipe(studentId: actor, sessionId: 'session'),
      isNull,
    );
    await repo.resetPassedCoaches(studentId: actor, sessionId: 'session');
    await expectLater(
      repo.getSwipeLimits(studentId: 'other', sessionId: 'session'),
      throwsStateError,
    );
  });
  test('traduce límite sin ocultar errores desconocidos', () async {
    server.respond = (r) async => jsonResponse(
      {'code': 'P0001', 'message': 'super_interest_limit'},
      r,
      400,
    );
    await expectLater(
      repo.getSwipeLimits(studentId: actor, sessionId: 'session'),
      throwsStateError,
    );
    server.respond = (r) async =>
        jsonResponse({'code': 'P0001', 'message': 'unknown_failure'}, r, 400);
    await expectLater(
      repo.getSwipeLimits(studentId: actor, sessionId: 'session'),
      throwsA(isNot(isA<StateError>())),
    );
  });
  test('mapea límites', () async {
    server.respond = (r) async => jsonResponse(limits, r);
    expect(
      (await repo.getSwipeLimits(
        studentId: actor,
        sessionId: 'session',
      )).undosUsedInSession,
      0,
    );
  });
  test('envía parámetros al deshacer, reiniciar y consultar límites', () async {
    server.respond = (r) async {
      if (r.url.path.endsWith('/get_swipe_limits')) {
        expect(jsonDecode(r.body)['p_session_id'], 'session');
        return jsonResponse(limits, r);
      }
      if (r.url.path.endsWith('/undo_last_swipe')) {
        expect(jsonDecode(r.body)['p_session_id'], 'session');
        return jsonResponse(swipe, r);
      }
      expect(r.url.path, endsWith('/reset_passed_coaches'));
      return jsonResponse(null, r);
    };
    expect(
      (await repo.undoLastSwipe(studentId: actor, sessionId: 'session'))?.id,
      's',
    );
    expect(
      (await repo.getSwipeLimits(
        studentId: actor,
        sessionId: 'session',
      )).hasUndoableSwipe,
      true,
    );
    await repo.resetPassedCoaches(studentId: actor, sessionId: 'session');
  });
}
