import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const actor = '00000000-0000-4000-8000-000000000001';

class CatalogServer {
  final requests = <http.Request>[];
  Future<http.Response> Function(http.Request)? handler;
  late final SupabaseClient client = SupabaseClient(
    'http://localhost:54321',
    'test-key',
    httpClient: MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/token'))
        return jsonResponse({
          'access_token': 'test-token',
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
        }, request: request);
      return handler!(request);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  Future<void> signIn() async {
    await client.auth.signInWithPassword(
      email: 'test@example.invalid',
      password: 'synthetic',
    );
    requests.clear();
  }
}

http.Response jsonResponse(
  Object? value, {
  int status = 200,
  http.Request? request,
}) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
  request: request,
);
http.Response failure(
  http.Request request,
  String code,
  String message, {
  int status = 400,
}) => jsonResponse(
  {'code': code, 'message': message, 'details': null, 'hint': null},
  status: status,
  request: request,
);
final coachRow = <String, dynamic>{
  'id': 'coach-1',
  'profile_id': 'profile-1',
  'specialty': 'Fuerza',
  'specialties': ['Yoga'],
  'bio': null,
  'experience_years': 3,
  'languages': ['Español'],
  'city': 'La Paz',
  'zone': null,
  'schedule': null,
  'modality': 'in_person',
  'starting_price': 20,
  'currency_code': 'BOB',
  'trial_class_available': false,
  'trial_class_price': null,
  'is_verified': true,
  'status': 'active',
  'is_paused': false,
  'open_messages': true,
  'short_video_url': null,
  'gender': null,
};
final reviewRow = <String, dynamic>{
  'id': 'review-1',
  'coach_id': 'coach-1',
  'student_id': actor,
  'rating': 5,
  'comment': 'Bien',
  'coach_reply': null,
  'replied_at': null,
  'created_at': '2026-01-01T00:00:00Z',
};
