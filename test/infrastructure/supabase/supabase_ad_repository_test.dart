import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/models/ad.dart';
import 'package:gymder/domain/services/ad_feed_inserter.dart';
import 'package:gymder/infrastructure/repositories/supabase_ad_repository.dart';
import 'supabase_catalog_test_support.dart';

void main() {
  test('anuncios anónimos, ventana y eventos', () async {
    final server = CatalogServer();
    server.handler = (r) async => r.method == 'GET'
        ? jsonResponse([
            {
              'id': 'a',
              'advertiser_name': 'Marca',
              'title': 'Anuncio',
              'body': null,
              'cta_label': 'Ver',
              'image_url': null,
              'media_type': 'video',
              'video_duration_seconds': 12,
              'destination_url': 'https://example.invalid',
              'status': 'active',
              'is_house_ad': false,
              'starts_at': null,
              'ends_at': null,
            },
          ], request: r)
        : jsonResponse(null, status: 201, request: r);
    final repo = SupabaseAdRepository(
      server.client,
      clock: () => DateTime.utc(2026, 1, 1),
    );
    final ad = (await repo.getActiveAds()).single;
    expect(ad.mediaType, AdMediaType.video);
    expect(ad.videoDurationSeconds, 12);
    final query = server.requests.first.url.queryParametersAll;
    expect(query['status'], ['eq.active']);
    expect(query['or']!.length, 2);
    expect(query['order'], ['id.asc.nullslast']);
    await repo.trackEvent(
      adId: 'a',
      type: AdEventType.skipped,
      viewedSeconds: 2,
      feedPosition: 4,
    );
    expect(jsonDecode(server.requests.last.body), {
      'ad_id': 'a',
      'profile_id': null,
      'event_type': 'skipped',
      'viewed_seconds': 2,
      'feed_position': 4,
    });
    await expectLater(
      repo.trackEvent(adId: 'a', type: AdEventType.click, profileId: 'other'),
      throwsStateError,
    );
    await expectLater(
      repo.trackEvent(adId: 'a', type: AdEventType.click, viewedSeconds: -1),
      throwsArgumentError,
    );
    await server.signIn();
    await repo.trackEvent(adId: 'a', type: AdEventType.click);
    expect(jsonDecode(server.requests.last.body)['profile_id'], isNull);
    await repo.trackEvent(adId: 'a', type: AdEventType.click, profileId: actor);
    expect(jsonDecode(server.requests.last.body)['profile_id'], actor);
    final before = server.requests.length;
    await repo.trackEvent(
      adId: AdFeedInserter.defaultHouseAd.id,
      type: AdEventType.click,
    );
    expect(server.requests.length, before);
    await expectLater(
      repo.trackEvent(
        adId: AdFeedInserter.defaultHouseAd.id,
        type: AdEventType.click,
        profileId: 'other',
      ),
      throwsStateError,
    );
    expect(server.requests.length, before);
    await server.client.dispose();
  });
  test('paginación y denegación de eventos', () async {
    final server = CatalogServer();
    final ad = {
      'id': 'a',
      'advertiser_name': 'Marca',
      'title': 'Anuncio',
      'body': null,
      'cta_label': 'Ver',
      'image_url': null,
      'media_type': 'image',
      'video_duration_seconds': null,
      'destination_url': 'https://example.invalid',
      'status': 'active',
      'is_house_ad': false,
      'starts_at': null,
      'ends_at': null,
    };
    var pages = 0;
    server.handler = (r) async {
      if (r.method == 'GET') {
        pages++;
        return jsonResponse(
          pages == 1 ? List.filled(500, ad) : [ad],
          request: r,
        );
      }
      return failure(r, '42501', 'denied');
    };
    final repo = SupabaseAdRepository(server.client);
    expect((await repo.getActiveAds()).length, 501);
    expect(server.requests[1].url.queryParameters['offset'], '500');
    await expectLater(
      repo.trackEvent(adId: 'a', type: AdEventType.click),
      throwsStateError,
    );
    await server.client.dispose();
  });
}
