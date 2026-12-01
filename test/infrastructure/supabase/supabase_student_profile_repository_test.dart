import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/models/student_profile.dart';
import 'package:gymder/infrastructure/repositories/supabase_student_profile_repository.dart';
import 'supabase_student_test_support.dart';

void main() {
  late StudentServer server;
  late SupabaseStudentProfileRepository repo;
  setUp(() async {
    server = StudentServer();
    await server.signIn();
    repo = SupabaseStudentProfileRepository(server.client);
  });
  tearDown(() => server.client.dispose());
  test('guarda campos permitidos y recarga perfil', () async {
    server.respond = (r) async {
      if (r.url.path.endsWith('/profiles')) {
        return jsonResponse([
          {'id': actor},
        ], r);
      }
      if (r.method == 'POST') {
        final data = jsonDecode(r.body) as Map;
        expect(data['user_id'], actor);
        expect(data.containsKey('ad_free'), false);
        expect(data.containsKey('updated_at'), false);
        return jsonResponse(null, r, 201);
      }
      expect(
        r.url.queryParameters['select'],
        '*,profiles!student_profiles_user_id_fkey(full_name)',
      );
      return jsonResponse({
        'user_id': actor,
        'profiles': {'full_name': 'Ana'},
        'goals': ['fuerza'],
        'level': 'beginner',
        'modality': 'in_person',
        'radius_km': 10,
        'budget_min': 0,
        'budget_max': 300,
        'currency_code': 'BOB',
        'ad_free': true,
        'onboarding_completed': true,
      }, r);
    };
    final p = await repo.updateStudentProfile(
      const StudentProfile(userId: actor, name: 'Ana', goals: ['fuerza']),
    );
    expect(p.name, 'Ana');
    expect(p.adFree, true);
    expect(p.onboardingCompleted, true);
    expect(server.requests.last.url.queryParameters['user_id'], 'eq.$actor');
  });
  test('vacío devuelve null y valida identidad y presupuesto', () async {
    server.respond = (r) async => jsonResponse(null, r);
    expect(await repo.getStudentProfile('other'), isNull);
    await expectLater(
      repo.updateStudentProfile(const StudentProfile(userId: 'other')),
      throwsStateError,
    );
    await expectLater(
      repo.updateStudentProfile(
        const StudentProfile(userId: actor, budgetMax: -1),
      ),
      throwsArgumentError,
    );
  });
}
