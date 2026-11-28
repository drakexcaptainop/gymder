import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/contact/contact_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/application/swipes/swipe_use_cases.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/domain/services/ad_feed_inserter.dart';

import '../../support/fixtures.dart';

void main() {
  late Fixture f;
  late GetDiscoveryFeed getFeed;
  late RecordSwipe recordSwipe;
  late UndoLastSwipe undoLastSwipe;
  late GetPassedCoaches getPassedCoaches;
  late ResetPassedCoaches resetPassedCoaches;
  late GetSwipeLimits getLimits;

  setUp(() {
    f = Fixture(initialNow: DateTime.utc(2026, 11, 28, 10, 0));
    getFeed = GetDiscoveryFeed(
      coaches: f.coaches,
      studentProfiles: f.studentProfiles,
      swipes: f.swipes,
      moderation: f.moderation,
      ads: f.ads,
      adInserter: f.adInserter,
    );
    recordSwipe = RecordSwipe(f.swipes, analytics: f.analytics);
    undoLastSwipe = UndoLastSwipe(f.swipes);
    getPassedCoaches = GetPassedCoaches(f.swipes);
    resetPassedCoaches = ResetPassedCoaches(f.swipes);
    getLimits = GetSwipeLimits(f.swipes);
  });

  group('Swipes y límites diarios / por sesión', () {
    test(
      'like agrega favorito y crea solicitud pendiente; el coach acepta y crea match',
      () async {
        final result = await recordSwipe(
          studentId: jorge,
          coachId: valeriaCoach,
          type: SwipeType.like,
          sessionId: 'sess-1',
        );

        expect(result.swipe.type, SwipeType.like);
        expect(result.isMatch, isFalse);
        expect(result.contactRequest, isNotNull);
        expect(result.contactRequest!.status, ContactRequestStatus.pending);
        expect(
          await f.favorites.isFavorite(studentId: jorge, coachId: valeriaCoach),
          isTrue,
        );

        // El coach resuelve -> match + conversación abierta
        final accepted = await ResolveContactRequest(f.contacts)(
          requestId: result.contactRequest!.id,
          coachId: valeriaCoach,
          status: ContactRequestStatus.accepted,
        );
        expect(accepted.status, ContactRequestStatus.accepted);
        final convs = await f.chat.getConversations(jorge);
        expect(convs.any((c) => c.coachId == valeriaCoach), isTrue);
      },
    );

    test(
      'super interés tiene límite de 1 por día y se reinicia al día siguiente',
      () async {
        final first = await recordSwipe(
          studentId: jorge,
          coachId: valeriaCoach,
          type: SwipeType.superInterest,
          sessionId: 'sess-1',
        );
        expect(first.contactRequest!.isSuperInterest, isTrue);
        expect(first.limits.superInterestsRemainingToday, 0);
        expect(first.limits.canSuperInterest, isFalse);

        // Segundo super interés el mismo día falla
        await expectLater(
          recordSwipe(
            studentId: jorge,
            coachId: '20000000-0000-4000-8000-000000000005',
            type: SwipeType.superInterest,
            sessionId: 'sess-1',
          ),
          throwsA(isA<StateError>()),
        );

        // Avanza el reloj al día siguiente -> vuelve a permitirse
        f.now = DateTime.utc(2026, 11, 29, 9, 0);
        final nextDayLimits = await getLimits(
          studentId: jorge,
          sessionId: 'sess-2',
        );
        expect(nextDayLimits.canSuperInterest, isTrue);

        final second = await recordSwipe(
          studentId: jorge,
          coachId: '20000000-0000-4000-8000-000000000005',
          type: SwipeType.superInterest,
          sessionId: 'sess-2',
        );
        expect(second.swipe.type, SwipeType.superInterest);
      },
    );

    test(
      'undoLastSwipe permite 1 deshacer por sesión y revierte favorito, solicitud y cuota super',
      () async {
        await recordSwipe(
          studentId: jorge,
          coachId: valeriaCoach,
          type: SwipeType.superInterest,
          sessionId: 'sess-undo',
        );

        final undone = await undoLastSwipe(
          studentId: jorge,
          sessionId: 'sess-undo',
        );
        expect(undone, isNotNull);
        expect(undone!.coachId, valeriaCoach);
        expect(
          await f.favorites.isFavorite(studentId: jorge, coachId: valeriaCoach),
          isFalse,
        );

        // La cuota de super interés se recuperó tras deshacer, pero undo ya no está disponible en esta sesión
        final limits = await getLimits(
          studentId: jorge,
          sessionId: 'sess-undo',
        );
        expect(limits.canSuperInterest, isTrue);
        expect(limits.canUndo, isFalse);
        expect(limits.undosRemainingInSession, 0);

        await expectLater(
          undoLastSwipe(studentId: jorge, sessionId: 'sess-undo'),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('excluye vistos en la sesión y permite revisar los que pasaste', () async {
      await recordSwipe(
        studentId: jorge,
        coachId: valeriaCoach,
        type: SwipeType.pass,
        sessionId: 'sess-pass',
      );

      final feedAfterPass = await getFeed(
        studentId: jorge,
        sessionId: 'sess-pass',
      );
      expect(feedAfterPass.any((r) => r.coach.id == valeriaCoach), isFalse);

      final passed = await getPassedCoaches(jorge);
      expect(passed.map((c) => c.id), [valeriaCoach]);

      // Al revisar pasados vuelve al feed
      await resetPassedCoaches(studentId: jorge, sessionId: 'sess-pass');
      expect(await getPassedCoaches(jorge), isEmpty);
      final feedAfterReset = await getFeed(
        studentId: jorge,
        sessionId: 'sess-pass',
      );
      expect(feedAfterReset.any((r) => r.coach.id == valeriaCoach), isTrue);
    });
  });

  group('GetDiscoveryFeed (compatibilidad, filtros, bloqueo y anuncios)', () {
    test('ordena el feed por compatibilidad descendente', () async {
      final feed = await getFeed(studentId: jorge, sessionId: 'sess-order');
      expect(feed.length, greaterThanOrEqualTo(20));

      for (var i = 1; i < feed.length; i++) {
        expect(
          feed[i - 1].compatibility.score,
          greaterThanOrEqualTo(feed[i].compatibility.score),
        );
      }
      // Carlos coincide en fuerza+hipertrofia, presencial 3 km, presupuesto 150 y rating 5.0
      expect(feed.first.coach.id, carlosCoach);
    });

    test('aplica filtros de modalidad, distancia, precio, especialidad e idioma', () async {
      final filtered = await getFeed(
        studentId: jorge,
        sessionId: 'sess-filter',
        filter: const DiscoveryFilter(
          modality: CoachModality.online,
          maxPrice: 130,
          specialties: ['Yoga'],
          language: 'Inglés',
        ),
      );
      expect(filtered, isNotEmpty);
      expect(filtered.map((r) => r.coach.id), contains(anaCoach));
      for (final item in filtered) {
        expect(item.coach.startingPrice!, lessThanOrEqualTo(130));
        expect(item.coach.languages, contains('Inglés'));
      }
    });

    test('oculta del feed a los coaches bloqueados por el estudiante', () async {
      await BlockUser(f.moderation)(
        blockerId: jorge,
        blockedUserId: carlosProfile,
      );
      await BlockUser(f.moderation)(
        blockerId: jorge,
        blockedUserId: valeriaCoach,
      );

      final feed = await getFeed(studentId: jorge, sessionId: 'sess-block');
      expect(feed.any((r) => r.coach.id == carlosCoach), isFalse);
      expect(feed.any((r) => r.coach.id == valeriaCoach), isFalse);
    });

    test('withAds intercala 1 anuncio cada 7 coaches en el feed real', () async {
      final items = await getFeed.withAds(
        studentId: jorge,
        sessionId: 'sess-ads',
      );
      expect(items.first, isA<CoachFeedItem<RankedCoach>>());
      expect(items[7], isA<AdFeedItem<RankedCoach>>());
      expect(items[15], isA<AdFeedItem<RankedCoach>>());
      expect(items.whereType<AdFeedItem<RankedCoach>>().length, greaterThanOrEqualTo(2));
    });
  });
}
