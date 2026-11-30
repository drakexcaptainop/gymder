import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/services/consent_service.dart';
import 'package:gymder/infrastructure/services/supabase_consent_service.dart';
import 'supabase_student_test_support.dart';

void main() {
  late StudentServer server;
  late SupabaseConsentService repo;
  setUp(() async {
    server = StudentServer();
    await server.signIn();
    repo = SupabaseConsentService(
      server.client,
      clock: () => DateTime.utc(2026),
    );
  });
  tearDown(() => server.client.dispose());
  test('mezcla estado y escribe el consentimiento', () async {
    server.respond = (r) async {
      if (r.method == 'GET') return jsonResponse(null, r);
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      expect(data['tracking_status'], 'authorized');
      expect(data['personalized_ads_accepted'], true);
      data['updated_at'] = '2026-01-01T00:00:00Z';
      return jsonResponse(data, r);
    };
    final consent = await repo.updateConsent(
      userId: actor,
      personalizedAdsAccepted: true,
      trackingStatus: TrackingAuthorizationStatus.authorized,
    );
    expect(consent.canServePersonalizedAds, true);
    expect(consent.dataProcessingAccepted, false);
  });
  test('valor predeterminado y borrado propio', () async {
    server.respond = (r) async => jsonResponse(null, r);
    expect(await repo.canShowPersonalizedAds(actor), false);
    expect(
      (await repo.getConsent(actor)).trackingStatus,
      TrackingAuthorizationStatus.notDetermined,
    );
    await repo.clearConsent(actor);
    expect(server.requests.last.url.queryParameters['user_id'], 'eq.$actor');
    await expectLater(repo.getConsent('other'), throwsStateError);
  });
}
