import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/models/ad.dart';
import 'package:gymder/domain/services/ad_feed_inserter.dart';

void main() {
  const inserter = AdFeedInserter();
  final now = DateTime.utc(2026, 11, 28, 12);

  final ads = [
    const Ad(
      id: 'ad1',
      advertiserName: 'Marca A',
      title: 'Promo A',
      destinationUrl: 'https://example.com/a',
      isActive: true,
    ),
    const Ad(
      id: 'ad2',
      advertiserName: 'Marca B',
      title: 'Promo B',
      destinationUrl: 'https://example.com/b',
      isActive: true,
    ),
    const Ad(
      id: 'ad-inactive',
      advertiserName: 'Inactiva',
      title: 'No mostrar',
      destinationUrl: 'https://example.com/x',
      isActive: false,
    ),
  ];

  group('AdFeedInserter', () {
    test('intercala exactamente 1 anuncio cada 7 tarjetas de coach', () {
      final coaches = List.generate(20, (i) => 'coach_${i + 1}');
      final feed = inserter.buildFeed(
        coaches: coaches,
        activeAds: ads,
        now: now,
      );

      // 20 coaches -> anuncios tras el #7 y tras el #14 => 22 elementos totales
      expect(feed, hasLength(22));
      expect(feed.first, isA<CoachFeedItem<String>>());
      expect(feed[7], isA<AdFeedItem<String>>());
      expect((feed[7] as AdFeedItem<String>).feedPosition, 7);
      expect((feed[7] as AdFeedItem<String>).ad.id, 'ad1');

      expect(feed[15], isA<AdFeedItem<String>>());
      expect((feed[15] as AdFeedItem<String>).feedPosition, 14);
      expect((feed[15] as AdFeedItem<String>).ad.id, 'ad2');

      // El contador solo cuenta coaches, nunca hay dos anuncios seguidos
      for (var i = 1; i < feed.length; i++) {
        final consecutiveAds =
            feed[i - 1] is AdFeedItem && feed[i] is AdFeedItem;
        expect(consecutiveAds, isFalse);
      }
      expect(feed.whereType<CoachFeedItem<String>>(), hasLength(20));
      expect(feed.whereType<AdFeedItem<String>>(), hasLength(2));
    });

    test('nunca coloca un anuncio en la primera posición ni en listas vacías', () {
      expect(
        inserter.buildFeed<String>(coaches: const [], activeAds: ads, now: now),
        isEmpty,
      );

      final shortFeed = inserter.buildFeed(
        coaches: ['c1', 'c2', 'c3'],
        activeAds: ads,
        now: now,
      );
      expect(shortFeed, hasLength(3));
      expect(shortFeed.whereType<AdFeedItem<String>>(), isEmpty);
    });

    test('usa anuncio de relleno (house ad) cuando no hay inventario activo', () {
      final coaches = List.generate(7, (i) => 'c${i + 1}');
      final feed = inserter.buildFeed(
        coaches: coaches,
        activeAds: [ads.last], // solo el inactivo
        now: now,
      );

      expect(feed, hasLength(8));
      final adItem = feed.last as AdFeedItem<String>;
      expect(adItem.ad.isHouseAd, isTrue);
      expect(adItem.ad.id, AdFeedInserter.defaultHouseAd.id);
    });

    test('respeta previouslySeenCoaches entre tandas de paginación', () {
      // Ya vio 5 coaches antes -> tras 2 coaches más (total 7) debe venir anuncio.
      final feed = inserter.buildFeed(
        coaches: ['c6', 'c7', 'c8'],
        activeAds: ads,
        previouslySeenCoaches: 5,
        now: now,
      );

      expect(feed, hasLength(4));
      expect(feed[0], isA<CoachFeedItem<String>>());
      expect(feed[1], isA<CoachFeedItem<String>>());
      expect(feed[2], isA<AdFeedItem<String>>());
      expect((feed[2] as AdFeedItem<String>).feedPosition, 7);
      expect(feed[3], isA<CoachFeedItem<String>>());
    });

    test('no inserta anuncios si el usuario tiene adFree=true', () {
      final coaches = List.generate(15, (i) => 'c${i + 1}');
      final feed = inserter.buildFeed(
        coaches: coaches,
        activeAds: ads,
        adFree: true,
        now: now,
      );

      expect(feed, hasLength(15));
      expect(feed.whereType<AdFeedItem<String>>(), isEmpty);
    });

    test('shouldShowAdAfterCoach solo es true en múltiplos positivos de 7', () {
      expect(inserter.shouldShowAdAfterCoach(0), isFalse);
      expect(inserter.shouldShowAdAfterCoach(6), isFalse);
      expect(inserter.shouldShowAdAfterCoach(7), isTrue);
      expect(inserter.shouldShowAdAfterCoach(14), isTrue);
      expect(inserter.shouldShowAdAfterCoach(7, adFree: true), isFalse);
    });
  });
}
