import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/domain/models/ad.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/domain/services/ad_feed_inserter.dart';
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
          controller.dismissAd();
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
}
