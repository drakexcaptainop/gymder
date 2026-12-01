import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/app/session_controller.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/infrastructure/auth/supabase_auth_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('cada rol tiene su propio onboarding al cambiar de rol', () async {
    var role = 'student';
    final metadata = <String, dynamic>{
      'role': 'student',
      'onboarding_completed': true,
    };
    Map<String, dynamic> user() => {
      'id': '00000000-0000-4000-8000-000000000001',
      'aud': 'authenticated',
      'email': 'test@example.invalid',
      'created_at': '2026-11-01T00:00:00Z',
      'app_metadata': <String, dynamic>{},
      'user_metadata': metadata,
    };
    final client = SupabaseClient(
      'https://example.invalid',
      'test-public-key',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
      httpClient: MockClient((request) async {
        Object? body;
        if (request.url.path.endsWith('/token')) {
          body = {
            'access_token': 'fake-token',
            'refresh_token': 'fake-refresh',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': user(),
          };
        } else if (request.url.path.endsWith('/user')) {
          metadata.addAll(
            Map<String, dynamic>.from(jsonDecode(request.body)['data'] as Map),
          );
          body = user();
        } else if (request.url.path.endsWith('/profiles')) {
          if (request.method == 'PATCH')
            role = jsonDecode(request.body)['role'] as String;
          final row = {'id': user()['id'], 'role': role, 'full_name': 'Prueba'};
          body = request.headers['Accept']?.contains('object') == true
              ? row
              : [row];
        } else {
          return http.Response('unexpected path', 500);
        }
        return http.Response(
          jsonEncode(body),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final auth = SupabaseAuthRepository(client);
    await auth.signInWithEmail(
      email: 'test@example.invalid',
      password: 'not-a-real-password',
    );
    final session = SessionController(auth);
    final deps = AppDependencies.supabase(client);
    await session.refreshCurrentUser();
    expect(session.role, UserRole.student);
    expect(session.status, SessionStatus.autenticado);

    // Primera vez como coach: debe pasar por el onboarding de coach.
    await deps.switchRole(UserRole.coach);
    await session.refreshCurrentUser();
    expect(session.role, UserRole.coach);
    expect(session.status, SessionStatus.enOnboarding);

    await auth.markOnboardingCompleted();
    await session.refreshCurrentUser();
    expect(session.status, SessionStatus.autenticado);

    // Volver a estudiante no repite su onboarding.
    await deps.switchRole(UserRole.student);
    await session.refreshCurrentUser();
    expect(session.role, UserRole.student);
    expect(session.status, SessionStatus.autenticado);

    session.dispose();
    await auth.dispose();
    await client.dispose();
  });
}
