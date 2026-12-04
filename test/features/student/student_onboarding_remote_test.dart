import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/features/student/profile/student_profile_form.dart';
import 'package:gymder/features/student/student_support.dart';
import 'package:gymder/infrastructure/aws/aws_auth_repository.dart';
import 'package:gymder/infrastructure/aws/aws_auth_store.dart';
import 'package:gymder/infrastructure/aws/aws_config.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _config = AwsConfig(
  apiUrl: 'https://api.example.test',
  region: 'us-east-1',
  userPoolId: 'us-east-1_Test',
  userPoolClientId: 'publicClient',
  cognitoDomain: 'https://login.example.test',
);
const _actor = '00000000-0000-4000-8000-000000000001';
const _save = '/v1/student-profile/updateStudentProfile';
const _mark = '/v1/account/markOnboardingCompleted';

class _MemoryStore implements AwsAuthStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

String _idToken() {
  final claims = base64UrlEncode(
    utf8.encode(
      jsonEncode({
        'iss': 'https://cognito-idp.us-east-1.amazonaws.com/us-east-1_Test',
        'aud': 'publicClient',
        'sub': _actor,
        'token_use': 'id',
        'email': 'prueba@example.test',
        'exp':
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000,
      }),
    ),
  ).replaceAll('=', '');
  return 'header.$claims.firma';
}

void main() {
  late List<http.Request> calls;
  var failProfileSave = false;

  setUp(() {
    calls = [];
    failProfileSave = false;
  });

  Future<StudentProfileEditor> editor() async {
    Object? stored;
    var completed = false;
    final auth = AwsAuthRepository(
      _config,
      store: _MemoryStore(),
      httpClient: MockClient((request) async {
        http.Response reply(Object body, [int status = 200]) =>
            http.Response.bytes(utf8.encode(jsonEncode(body)), status);
        if (request.url.host != 'api.example.test') {
          return reply({
            'AuthenticationResult': {
              'IdToken': _idToken(),
              'AccessToken': 'access',
              'RefreshToken': 'refresh',
            },
          });
        }
        calls.add(request);
        final path = request.url.path;
        if (path == _save) {
          if (failProfileSave) return reply({'message': 'fallo'}, 500);
          stored = (jsonDecode(request.body) as Map)['profile'];
          return reply({'data': stored});
        }
        if (path == _mark) completed = true;
        return reply({
          'data': switch (path) {
            '/v1/account/getProfile' => {
              'id': _actor,
              'name': 'Prueba',
              'role': 'student',
              'createdAt': '2026-11-30T11:00:00Z',
              'onboardingCompleted': completed,
            },
            '/v1/student-profile/getStudentProfile' => stored,
            _ => null,
          },
        });
      }),
    );
    addTearDown(auth.dispose);
    await auth.signInWithEmail(
      email: 'prueba@example.test',
      password: 'Secreto100!',
    );
    final user = (await auth.currentUser)!;
    final result = StudentProfileEditor(
      user: user,
      dependencies: AppDependencies.aws(
        _config,
        auth: auth,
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
    calls.clear();
    return result;
  }

  Iterable<http.Request> completionMarks() =>
      calls.where((r) => r.url.path == _mark);

  test(
    'el onboarding guarda las respuestas antes de darse por hecho',
    () async {
      final form = await editor();

      expect(await form.next(onboarding: true), isTrue);

      final save = calls.firstWhere((r) => r.url.path == _save);
      final row = (jsonDecode(save.body) as Map)['profile'] as Map;
      expect(row['goals'], ['Fuerza']);
      expect(row['city'], 'Cochabamba');
      expect(row['onboardingCompleted'], isTrue);
      expect(completionMarks(), hasLength(1));
      expect(
        calls.indexOf(save),
        lessThan(calls.indexOf(completionMarks().single)),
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
