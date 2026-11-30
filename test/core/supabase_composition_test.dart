import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('la composición remota no contiene puertos mock', () {
    final client = SupabaseClient(
      'https://example.invalid',
      'public-test-key',
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    final deps = AppDependencies.supabase(client);
    final ports = [
      deps.coachRepository,
      deps.favoriteRepository,
      deps.chatRepository,
      deps.contactRequestRepository,
      deps.planRepository,
      deps.quickReplyRepository,
      deps.reviewRepository,
      deps.notificationRepository,
      deps.adRepository,
      deps.swipeRepository,
      deps.studentProfileRepository,
      deps.coachProfileRepository,
      deps.coachAnalyticsRepository,
      deps.analyticsService,
      deps.mediaStorage,
      deps.moderationService,
      deps.pushNotificationService,
      deps.consentService,
    ];
    for (final port in ports) {
      expect(port.runtimeType.toString(), startsWith('Supabase'));
    }
    expect(() => deps.currentStudentId, throwsStateError);
    expect(() => deps.currentCoachId, throwsStateError);
    expect(() => deps.currentCoachProfileId, throwsStateError);
    client.dispose();
  });
}
