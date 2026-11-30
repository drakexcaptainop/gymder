import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/infrastructure/repositories/supabase_contact_request_repository.dart';
import 'supabase_student_test_support.dart';

final row = {
  'id': 'r',
  'student_id': actor,
  'coach_id': 'c',
  'message': null,
  'is_super_interest': true,
  'inquired_plan_id': null,
  'inquired_plan_title': null,
  'student_goal': null,
  'status': 'pending',
  'created_at': '2026-01-01T00:00:00Z',
  'resolved_at': null,
};
void main() {
  late StudentServer server;
  late SupabaseContactRequestRepository repo;
  setUp(() async {
    server = StudentServer();
    await server.signIn();
    repo = SupabaseContactRequestRepository(server.client);
  });
  tearDown(() => server.client.dispose());
  test('inserta super interés y enriquece nombres', () async {
    server.respond = (r) async {
      if (r.url.path.endsWith('/profiles')) {
        return jsonResponse({'full_name': 'Ana', 'avatar_path': 'a'}, r);
      }
      if (r.url.path.endsWith('/coaches')) {
        return jsonResponse({
          'profiles': {'full_name': 'Coach', 'avatar_path': 'b'},
        }, r);
      }
      if (r.url.path.endsWith('/conversations')) return jsonResponse(null, r);
      final body = jsonDecode(r.body) as Map;
      expect(body['is_super_interest'], true);
      expect(body['student_id'], actor);
      expect(body['coach_id'], 'c');
      return jsonResponse(row, r, 201);
    };
    final result = await repo.createRequest(
      studentId: actor,
      coachId: 'c',
      isSuperInterest: true,
    );
    expect(result.studentName, 'Ana');
    expect(result.coachName, 'Coach');
  });
  test('lista y operaciones sin filas y errores de servidor', () async {
    server.respond = (r) async =>
        jsonResponse(r.method == 'GET' ? [] : null, r);
    expect(await repo.getStudentRequests(actor), isEmpty);
    expect(server.requests.last.url.queryParameters['student_id'], 'eq.$actor');
    expect(await repo.getCoachRequests('c'), isEmpty);
    await expectLater(repo.cancelRequest('r'), throwsStateError);
    await expectLater(
      repo.resolveRequest(
        requestId: 'r',
        coachId: 'c',
        status: ContactRequestStatus.pending,
      ),
      throwsArgumentError,
    );
    server.respond = (r) async => jsonResponse(
      {'code': 'P0001', 'message': 'super_interest_limit'},
      r,
      400,
    );
    await expectLater(
      repo.createRequest(studentId: actor, coachId: 'c', isSuperInterest: true),
      throwsStateError,
    );
    await expectLater(repo.getStudentRequests('other'), throwsStateError);
  });
  test('resuelve y cancela con filtros y consulta conversación', () async {
    server.respond = (r) async {
      if (r.url.path.endsWith('/profiles')) {
        return jsonResponse({'full_name': 'Ana'}, r);
      }
      if (r.url.path.endsWith('/coaches')) {
        return jsonResponse({
          'profiles': {'full_name': 'Coach'},
        }, r);
      }
      if (r.url.path.endsWith('/conversations')) {
        return jsonResponse({'id': 'chat'}, r);
      }
      if (r.url.path.endsWith('/rpc/delete_coach_requests')) {
        expect(jsonDecode(r.body)['p_coach_id'], 'c');
        return jsonResponse(null, r);
      }
      expect(r.url.queryParameters['status'], 'eq.pending');
      final status = (jsonDecode(r.body) as Map)['status'];
      return jsonResponse({
        ...row,
        'status': status,
        'resolved_at': '2026-01-02T00:00:00Z',
      }, r);
    };
    final accepted = await repo.resolveRequest(
      requestId: 'r',
      coachId: 'c',
      status: ContactRequestStatus.accepted,
    );
    expect(accepted.conversationId, 'chat');
    expect(accepted.status, ContactRequestStatus.accepted);
    expect(
      (await repo.cancelRequest('r')).status,
      ContactRequestStatus.cancelled,
    );
    await repo.deleteRequestsForCoach('c');
  });
}
