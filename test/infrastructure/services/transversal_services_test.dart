import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/ads/ad_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/domain/models/ad.dart';
import 'package:gymder/domain/services/ad_feed_inserter.dart';
import 'package:gymder/domain/services/analytics_service.dart';
import 'package:gymder/domain/services/consent_service.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/domain/services/moderation_service.dart';
import 'package:gymder/domain/services/push_notification_service.dart';

import '../../support/fixtures.dart';

void main() {
  late Fixture f;

  setUp(() => f = Fixture(initialNow: DateTime.utc(2026, 11, 28, 12)));

  group('AnalyticsService', () {
    test('registra eventos de §11 con propiedades y timestamp', () async {
      await f.analytics.track(
        name: AnalyticsEventName.onboardingCompleted,
        userId: jorge,
        properties: {'role': 'student'},
      );
      await f.analytics.track(
        name: AnalyticsEventName.planViewed,
        userId: jorge,
        properties: {'planId': 'p1'},
      );

      final events = await f.analytics.getTrackedEvents();
      expect(events, hasLength(2));
      expect(events.first.name, AnalyticsEventName.onboardingCompleted);
      expect(events.first.properties['role'], 'student');
      expect(events.first.timestamp, f.now);
    });
  });

  group('MediaStorage', () {
    test('sube archivo y devuelve URL local determinista; luego permite borrar', () async {
      final result = await f.mediaStorage.uploadMedia(
        ownerId: carlosCoach,
        fileName: 'portada coach 1.jpg',
        mediaType: MediaType.image,
        bytes: const [1, 2, 3, 4],
        folder: 'coach-gallery',
      );

      expect(result.url, 'local://media/coach-gallery/$carlosCoach/portada_coach_1.jpg');
      expect(result.sizeBytes, 4);
      expect(f.mediaStorage.containsPath(result.storagePath), isTrue);

      await f.mediaStorage.deleteMedia(result.storagePath);
      expect(f.mediaStorage.containsPath(result.storagePath), isFalse);
    });

    test('rechaza archivo vacío', () {
      expect(
        f.mediaStorage.uploadMedia(
          ownerId: carlosCoach,
          fileName: 'vacio.jpg',
          mediaType: MediaType.image,
          bytes: const [],
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('ModerationService', () {
    test('permite reportar perfiles y anuncios, y bloquear/desbloquear usuarios', () async {
      final report = await ReportContent(f.moderation)(
        reporterId: jorge,
        targetId: 'a0000000-0000-4000-8000-000000000001',
        targetType: ReportTargetType.ad,
        reason: ReportReason.misleadingAd,
        details: 'Promoción vencida',
      );
      expect(report.id, isNotEmpty);
      expect(report.targetType, ReportTargetType.ad);

      await BlockUser(f.moderation)(blockerId: jorge, blockedUserId: carlosProfile);
      expect(await GetBlockedUsers(f.moderation)(jorge), contains(carlosProfile));

      await UnblockUser(f.moderation)(blockerId: jorge, blockedUserId: carlosProfile);
      expect(await GetBlockedUsers(f.moderation)(jorge), isEmpty);
    });

    test('impide reportarse o bloquearse a uno mismo', () {
      expect(
        BlockUser(f.moderation)(blockerId: jorge, blockedUserId: jorge),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        ReportContent(f.moderation)(
          reporterId: jorge,
          targetId: jorge,
          targetType: ReportTargetType.studentProfile,
          reason: ReportReason.spam,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('PushNotificationService', () {
    test('registra y revoca tokens push en memoria', () async {
      await f.push.registerToken(
        userId: jorge,
        token: 'apns-token-123',
        platform: PushPlatform.ios,
      );
      expect(await f.push.getRegisteredToken(jorge), 'apns-token-123');

      await f.push.unregisterToken(userId: jorge, token: 'apns-token-123');
      expect(await f.push.getRegisteredToken(jorge), isNull);
    });
  });

  group('ConsentService', () {
    test('publicidad personalizada exige consentimiento explícito + ATT autorizado', () async {
      expect(await f.consent.canShowPersonalizedAds(jorge), isFalse);

      await f.consent.updateConsent(
        userId: jorge,
        dataProcessingAccepted: true,
        personalizedAdsAccepted: true,
        trackingStatus: TrackingAuthorizationStatus.denied,
      );
      expect(await f.consent.canShowPersonalizedAds(jorge), isFalse);

      await f.consent.updateConsent(
        userId: jorge,
        trackingStatus: TrackingAuthorizationStatus.authorized,
      );
      expect(await f.consent.canShowPersonalizedAds(jorge), isTrue);
    });
  });

  group('TrackAdEvent extendido', () {
    test('registra omitido, segundos vistos, posición y house ad', () async {
      final track = TrackAdEvent(f.ads);
      await track(
        adId: AdFeedInserter.defaultHouseAd.id,
        profileId: jorge,
        type: AdEventType.skipped,
        viewedSeconds: 4,
        feedPosition: 7,
      );

      final last = f.ads.trackedEvents.last;
      expect(last.type, AdEventType.skipped);
      expect(last.viewedSeconds, 4);
      expect(last.feedPosition, 7);
    });
  });
}
