import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const actor = '00000000-0000-4000-8000-000000000001';

class StudentServer {
  final requests = <http.Request>[];
  late final SupabaseClient client;
  Future<http.Response> Function(http.Request)? respond;
  StudentServer() {
    client = SupabaseClient(
      'http://localhost:54321',
      'sb_publishable_test',
      httpClient: MockClient((r) async {
        requests.add(r);
        if (r.url.path.endsWith('/token')) {
          return jsonResponse({
            'access_token': 'token',
            'refresh_token': 'refresh',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': {
              'id': actor,
              'aud': 'authenticated',
              'created_at': '2026-01-01T00:00:00Z',
              'app_metadata': {},
              'user_metadata': {},
            },
          }, r);
        }
        return respond!(r);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  }
  Future<void> signIn() async {
    await client.auth.signInWithPassword(
      email: 'test@example.com',
      password: 'test-password',
    );
    requests.clear();
  }
}

http.Response jsonResponse(
  Object? body,
  http.Request request, [
  int status = 200,
]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
  request: request,
);
