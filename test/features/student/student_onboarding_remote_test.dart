import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/features/student/profile/student_profile_form.dart';
import 'package:gymder/features/student/student_support.dart';
import 'package:gymder/infrastructure/auth/supabase_auth_repository.dart';
import 'package:http/http.dart' as http;

import '../../infrastructure/supabase/supabase_student_test_support.dart';

void main() {
  late StudentServer server;
  late List<http.Request> writes;
  var failProfileSave = false;

  setUp(() {
    server = StudentServer();
    writes = [];
    failProfileSave = false;
    Map<String, dynamic>? stored;
    server.respond = (request) async {
      final path = request.url.path;
      if (request.method != 'GET') writes.add(request);
      if (path.endsWith('/user')) {
        return jsonResponse({
          'id': actor,
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00Z',
          'app_metadata': {},
          'user_metadata': jsonDecode(request.body)['data'],
        }, request);
      }
      if (path.endsWith('/student_profiles')) {
        if (request.method == 'POST') {
          if (failProfileSave) {
            return jsonResponse({'message': 'fallo'}, request, 500);
          }
          final body = jsonDecode(request.body);
          stored = Map<String, dynamic>.from(
            body is List ? body.single as Map : body as Map,
          );
          return jsonResponse(null, request, 201);
        }
        final row = stored == null
            ? null
            : {
                ...stored!,
                'ad_free': false,
                'profiles': {'full_name': 'Prueba'},
              };
        return jsonResponse(row == null ? [] : [row], request);
      }
      if (path.endsWith('/profiles')) {
        final row = {'id': actor, 'role': 'student', 'full_name': 'Prueba'};
        if (request.method == 'PATCH') {
          return jsonResponse([
            {'id': actor},
          ], request);
        }
        return jsonResponse(
          request.headers['Accept']?.contains('object') == true ? row : [row],
          request,
        );
      }
      return jsonResponse([], request);
    };
  });

  Future<StudentProfileEditor> editor() async {
    await server.signIn();
    final auth = SupabaseAuthRepository(server.client);
    final user = (await auth.currentUser)!;
    final result = StudentProfileEditor(
      user: user,
      dependencies: AppDependencies.supabase(
        server.client,
        preferences: InMemoryAppPreferences(),
      ),
      auth: auth,
      activity: StudentActivity(),
    );
    await result.load();
    result
      ..goals = {'Fuerza'}
      ..city.text = 'Cochabamba'
      ..step = 4;
    writes.clear();
    return result;
  }

  Iterable<http.Request> completionMarks() =>
      writes.where((r) => r.url.path.endsWith('/auth/v1/user'));

  test(
    'el onboarding guarda las respuestas antes de darse por hecho',
    () async {
      final form = await editor();

      expect(await form.next(onboarding: true), isTrue);

      final save = writes.firstWhere(
        (r) => r.url.path.endsWith('/student_profiles'),
      );
      final body = jsonDecode(save.body);
      final row = body is List ? body.single as Map : body as Map;
      expect(row['goals'], ['Fuerza']);
      expect(row['city'], 'Cochabamba');
      expect(row['onboarding_completed'], isTrue);
      expect(completionMarks(), hasLength(1));
      expect(
        writes.indexOf(save),
        lessThan(writes.indexOf(completionMarks().single)),
      );
    },
  );

  test('si el guardado falla, el onboarding no se marca completado', () async {
    final form = await editor();
    failProfileSave = true;

    expect(await form.next(onboarding: true), isFalse);

    expect(form.saveError, isNotNull);
    expect(completionMarks(), isEmpty);
  });
}
