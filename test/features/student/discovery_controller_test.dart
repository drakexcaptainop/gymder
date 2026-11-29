import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/domain/models/ad.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/domain/services/ad_feed_inserter.dart';
import 'package:gymder/domain/services/analytics_service.dart';
import 'package:gymder/domain/services/consent_service.dart';
import 'package:gymder/features/student/discovery/discovery_controller.dart';
import 'package:gymder/infrastructure/repositories/mock_ad_repository.dart';

String coachId(FeedItem<RankedCoach>? item) =>
    (item as CoachFeedItem<RankedCoach>).coach.coach.id;

void main() {
  final dependencies = AppDependencies();

  test('decide a partir del 35 % del ancho y según la dirección dominante', () {
    expect(swipeDecision(const Offset(139, 0), 400), isNull);
    expect(swipeDecision(const Offset(140, 20), 400), SwipeType.like);
    expect(swipeDecision(const Offset(-140, -80), 400), SwipeType.pass);
    expect(swipeDecision(const Offset(30, -140), 400), SwipeType.superInterest);
    expect(swipeDecision(const Offset(0, 175), 400), isNull);
    expect(swipeDecision(const Offset(500, 0), 0), isNull);
    expect(dismissAdGesture(const Offset(0, 175), 400), isTrue);
  });

  test(
    'aplica los límites diarios y de sesión y devuelve el coach deshecho',
    () async {
      final controller = DiscoveryController(
        dependencies: dependencies,
        studentId: 'test-student-limits',
        sessionId: 'test-limits',
      );
      addTearDown(controller.dispose);
      await controller.load();
      final first = coachId(controller.current);
      expect(controller.limits.canUndo, isFalse);
      expect(controller.undoUnavailable, contains('Todavía'));
      final swipe = await controller.swipe(SwipeType.superInterest);
      expect(swipe?.swipe.coachId, first);
      expect(coachId(controller.current), isNot(first));
      expect(controller.limits.canUndo, isTrue);
      expect(controller.canSwipe(SwipeType.superInterest), isFalse);
      expect(controller.superUnavailable, contains('hoy'));
      expect(await controller.swipe(SwipeType.superInterest), isNull);
      expect(await controller.undo(), isTrue);
      expect(coachId(controller.current), first);
      expect(controller.canSwipe(SwipeType.superInterest), isTrue);
      expect(controller.undoUnavailable, contains('esta sesión'));
      expect(await controller.undo(), isFalse);
    },
  );

  test(
    'intercala publicidad tras los coaches 7 y 14 y omitir no crea swipes',
    () async {
      final ads = dependencies.adRepository as MockAdRepository;
      final initialEvents = ads.trackedEvents.length;
      final controller = DiscoveryController(
        dependencies: dependencies,
        studentId: 'test-student-ad-slots',
        sessionId: 'test-ads',
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.current, isA<CoachFeedItem<RankedCoach>>());
      final slots = <int>[];
      var position = 0;
      while (position < 17 && controller.current != null) {
        position++;
        if (controller.currentAd case final ad?) {
          slots.add(position);
          expect(ad.feedPosition, slots.length * 7);
          expect(controller.canSwipe(SwipeType.pass), isFalse);
          expect(await controller.undo(), isFalse);
          controller.clickAd();
          controller.dismissAd(gesture: true);
          expect(controller.currentAd, isNull);
        } else {
          expect(await controller.swipe(SwipeType.pass), isNotNull);
        }
      }
      expect(slots, [8, 16]);
      // El segundo slot sigue a 14 coaches y hay un anuncio anterior.
      final swipes = await dependencies.swipeRepository.getSessionSwipes(
        studentId: controller.studentId,
        sessionId: controller.sessionId,
      );
      expect(swipes.length, position - slots.length);
      final recorded = ads.trackedEvents.skip(initialEvents).toList();
      expect(recorded.map((event) => event.type), [
        AdEventType.impression,
        AdEventType.click,
        AdEventType.skipped,
        AdEventType.impression,
        AdEventType.click,
        AdEventType.skipped,
      ]);
      expect(recorded.map((event) => event.feedPosition), [
        7,
        7,
        7,
        14,
        14,
        14,
      ]);
      expect(
        recorded.every(
          (event) => event.viewedSeconds != null && event.profileId == null,
        ),
        isTrue,
      );
      final analytics = (await dependencies.analyticsService.getTrackedEvents())
          .where((event) => event.properties.containsKey('adId'))
          .toList();
      expect(analytics.map((event) => event.name), [
        AnalyticsEventName.adImpression,
        AnalyticsEventName.adClick,
        AnalyticsEventName.adSkipped,
        AnalyticsEventName.adImpression,
        AnalyticsEventName.adClick,
        AnalyticsEventName.adSkipped,
      ]);
      expect(analytics.every((event) => event.userId == null), isTrue);
      expect(analytics.map((event) => event.properties['feedPosition']), [
        7,
        7,
        7,
        14,
        14,
        14,
      ]);
    },
  );

  test(
    'los pasados siguen ocultos en otra sesión hasta solicitar revisarlos',
    () async {
      final firstSession = DiscoveryController(
        dependencies: dependencies,
        studentId: 'test-review-passes',
        sessionId: 'passing',
      );
      addTearDown(firstSession.dispose);
      await firstSession.load();
      final first = coachId(firstSession.current);
      await firstSession.swipe(SwipeType.pass);

      final secondSession = DiscoveryController(
        dependencies: dependencies,
        studentId: firstSession.studentId,
        sessionId: 'reviewing',
      );
      addTearDown(secondSession.dispose);
      await secondSession.load();
      expect(coachId(secondSession.current), isNot(first));
      await secondSession.reviewPassed();
      expect(coachId(secondSession.current), first);
    },
  );

  test(
    'el inventario personalizado se solicita solo con ATT y consentimiento',
    () async {
      const studentId = 'student-personalized-ads';
      final targetedUsers = <String>[];
      final dependencies = AppDependencies.forTesting(
        personalizedAdInventory: (id) async {
          targetedUsers.add(id);
          return const [];
        },
      );
      final tracking = _TrackingPermission();
      final controller = DiscoveryController(
        dependencies: dependencies,
        studentId: studentId,
        sessionId: 'personalized',
        tracking: tracking,
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(targetedUsers, isEmpty);

      await dependencies.consentService.updateConsent(
        userId: studentId,
        personalizedAdsAccepted: true,
      );
      await controller.load();
      expect(targetedUsers, isEmpty);

      tracking.status = TrackingAuthorizationStatus.authorized;
      await controller.load();
      expect(targetedUsers, [studentId]);

      tracking.status = TrackingAuthorizationStatus.denied;
      await controller.load();
      expect(targetedUsers, [studentId]);
      expect(
        await dependencies.consentService.canShowPersonalizedAds(studentId),
        isFalse,
      );
    },
  );

  test('una recarga espera a la decisión animada', () async {
    final controller = DiscoveryController(
      dependencies: AppDependencies.forTesting(),
      studentId: 'student-animation',
      sessionId: 'animation',
    );
    addTearDown(controller.dispose);
    await controller.load();
    final first = coachId(controller.current);
    controller.setAnimatingDecision(true);
    await controller.load();
    expect(controller.loading, isFalse);
    expect((await controller.swipe(SwipeType.pass))?.swipe.coachId, first);
    controller.setAnimatingDecision(false);
    expect(controller.loading, isTrue);
    await controller.load();
    expect(coachId(controller.current), isNot(first));
  });

  test(
    'un anuncio no registra impresión hasta que Descubrir esté visible',
    () async {
      final dependencies = AppDependencies.forTesting();
      final controller = DiscoveryController(
        dependencies: dependencies,
        studentId: 'student-visibility',
        sessionId: 'visibility',
        visible: false,
        loadFeed:
            ({
              required studentId,
              required sessionId,
              filter = const DiscoveryFilter(),
              previouslySeenCoaches = 0,
            }) async => [
              const AdFeedItem(
                ad: AdFeedInserter.defaultHouseAd,
                feedPosition: 7,
              ),
            ],
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(await dependencies.analyticsService.getTrackedEvents(), isEmpty);
      controller.setVisible(true);
      await Future<void>.value();
      final events = await dependencies.analyticsService.getTrackedEvents();
      expect(events.single.name, AnalyticsEventName.adImpression);
    },
  );
}

class _TrackingPermission implements TrackingTransparencyService {
  TrackingAuthorizationStatus status =
      TrackingAuthorizationStatus.notDetermined;

  @override
  Future<TrackingAuthorizationStatus> authorizationStatus({
    bool requestIfUndetermined = false,
  }) async => status;
}
