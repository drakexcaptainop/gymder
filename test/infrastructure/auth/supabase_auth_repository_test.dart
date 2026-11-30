import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/infrastructure/auth/supabase_auth_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '00000000-0000-4000-8000-000000000001';

Map<String, Object?> _authUser({List<Object?>? identities}) => {
  'id': _userId,
  'aud': 'authenticated',
  'email': 'ana@example.com',
  'created_at': '2026-11-01T00:00:00Z',
  'app_metadata': <String, Object?>{},
  'user_metadata': {'full_name': 'Ana Prueba', 'role': 'coach'},
  'identities':
      identities ??
      [
        {
          'id': _userId,
          'user_id': _userId,
          'identity_id': _userId,
          'provider': 'email',
          'identity_data': <String, Object?>{},
        },
      ],
};

/// Servidor Supabase falso con lo mínimo que usa el repositorio.
class _FakeSupabase {
  Map<String, Object?>? profile;
  bool offline = false;
  int functionStatus = 204;
  int functionCalls = 0;

  Future<http.Response> handle(http.Request request) async {
    if (offline) throw http.ClientException('offline');
    final path = request.url.path;
    if (path.endsWith('/token')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['password'] != 'correcta-123') {
        return _json({
          'code': 'invalid_credentials',
          'error_code': 'invalid_credentials',
          'msg': 'Invalid login credentials',
        }, 400);
      }
      return _json({
        'access_token': 'token',
        'refresh_token': 'refresh',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': _authUser(),
      });
    }
    if (path.endsWith('/delete-account')) {
      functionCalls++;
      expect(request.method, 'POST');
      expect(request.body, isEmpty);
      return http.Response('', functionStatus, request: request);
    }
    if (path.endsWith('/signup')) return _json(_authUser(identities: []));
    if (path.endsWith('/logout')) return http.Response('', 204);
    if (path.endsWith('/profiles')) {
      if (request.method == 'POST') {
        final body = jsonDecode(request.body);
        profile = Map<String, Object?>.from(
          (body is List ? body.single : body) as Map,
        );
        return http.Response('', 201, request: request);
      }
      final single = request.headers['Accept']?.contains('object') ?? false;
      return _json(single ? profile : [?profile], 200, request);
    }
    return _json({'message': 'unexpected $path'}, 500);
  }

  http.Response _json(
    Object? body, [
    int status = 200,
    http.Request? request,
  ]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
    request: request,
  );
}

void main() {
  late _FakeSupabase server;
  late SupabaseClient client;
  late SupabaseAuthRepository repository;

  setUp(() {
    server = _FakeSupabase();
    client = SupabaseClient(
      'http://localhost:54321',
      'sb_publishable_test',
      httpClient: MockClient(server.handle),
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    repository = SupabaseAuthRepository(client);
  });

  tearDown(() async {
    await repository.dispose();
    await client.dispose();
  });

  Future<void> signIn([String password = 'correcta-123']) => repository
      .signInWithEmail(email: ' Ana@Example.com ', password: password);

  Matcher failsWith(AuthFailureCode code) =>
      throwsA(isA<AuthFailure>().having((f) => f.code, 'code', code));

  test('el primer ingreso crea el perfil y lo publica', () async {
    final emitted = repository.authStateChanges.first;
    await signIn();

    final user = await emitted;
    expect(user?.id, _userId);
    expect(user?.name, 'Ana Prueba');
    expect(user?.role, UserRole.coach);
    expect(user?.onboardingCompleted, isFalse);
    expect(server.profile?['id'], _userId);
  });

  test('un perfil existente manda sobre los metadatos', () async {
    server.profile = {'full_name': 'Ana Guardada', 'role': 'student'};
    await signIn();

    final user = await repository.currentUser;
    expect(user?.name, 'Ana Guardada');
    expect(user?.role, UserRole.student);
  });

  test('una contraseña incorrecta no abre sesión', () async {
    await expectLater(
      signIn('mala'),
      failsWith(AuthFailureCode.credencialesInvalidas),
    );
    expect(await repository.currentUser, isNull);
  });

  test('sin red informa falta de conexión', () async {
    server.offline = true;
    await expectLater(signIn(), failsWith(AuthFailureCode.sinConexion));
  });

  test('registrar un correo existente avisa que está en uso', () async {
    await expectLater(
      repository.signUp(
        role: UserRole.student,
        name: 'Ana Prueba',
        email: 'ana@example.com',
        password: 'correcta-123',
      ),
      failsWith(AuthFailureCode.correoEnUso),
    );
  });

  test('cerrar sesión publica null', () async {
    await signIn();
    final emitted = repository.authStateChanges.first;
    await repository.signOut();

    expect(await emitted, isNull);
    expect(await repository.currentUser, isNull);
  });

  test('Google, Apple y borrar cuenta sin sesión no simulan éxito', () async {
    await expectLater(
      repository.deleteAccount(),
      failsWith(AuthFailureCode.credencialesInvalidas),
    );
    for (final action in [
      repository.signInWithGoogle,
      repository.signInWithApple,
    ]) {
      await expectLater(action(), failsWith(AuthFailureCode.desconocido));
    }
  });

  test(
    'borrar cuenta invoca función y limpia sesión solo tras éxito',
    () async {
      await signIn();
      server.functionStatus = 401;
      await expectLater(
        repository.deleteAccount(),
        failsWith(AuthFailureCode.credencialesInvalidas),
      );
      expect(await repository.currentUser, isNotNull);
      server.functionStatus = 500;
      await expectLater(
        repository.deleteAccount(),
        failsWith(AuthFailureCode.desconocido),
      );
      expect(await repository.currentUser, isNotNull);
      server.functionStatus = 204;
      await repository.deleteAccount();
      expect(server.functionCalls, 3);
      expect(await repository.currentUser, isNull);
    },
  );
}
