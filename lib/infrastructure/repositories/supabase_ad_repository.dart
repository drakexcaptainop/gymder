import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/ad.dart';
import '../../domain/repositories/ad_repository.dart';
import '../../domain/services/ad_feed_inserter.dart';
import '../supabase_catalog_support.dart';

class SupabaseAdRepository implements AdRepository {
  final SupabaseClient _client;
  final DateTime Function() _clock;
  SupabaseAdRepository(this._client, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  @override
  Future<List<Ad>> getActiveAds() => catalogErrors(() async {
    final now = _clock().toUtc().toIso8601String();
    final rows = await catalogPages(
      (from, to) async => await _client
          .from('ads')
          .select()
          .eq('status', 'active')
          .or('starts_at.is.null,starts_at.lte.$now')
          .or('ends_at.is.null,ends_at.gt.$now')
          .order('id', ascending: true)
          .range(from, to),
    );
    return rows
        .map(
          (r) => Ad(
            id: r['id'] as String,
            advertiserName: r['advertiser_name'] as String,
            title: r['title'] as String,
            body: r['body'] as String?,
            ctaLabel: r['cta_label'] as String,
            imageUrl: r['image_url'] as String?,
            mediaType: r['media_type'] == 'video'
                ? AdMediaType.video
                : AdMediaType.image,
            videoDurationSeconds: r['video_duration_seconds'] as int?,
            destinationUrl: r['destination_url'] as String,
            isActive: r['status'] == 'active',
            isHouseAd: r['is_house_ad'] as bool,
            startsAt: r['starts_at'] == null
                ? null
                : DateTime.parse(r['starts_at'] as String).toUtc(),
            endsAt: r['ends_at'] == null
                ? null
                : DateTime.parse(r['ends_at'] as String).toUtc(),
          ),
        )
        .toList();
  });
  @override
  Future<void> trackEvent({
    required String adId,
    String? profileId,
    required AdEventType type,
    int? viewedSeconds,
    int? feedPosition,
  }) => catalogErrors(() async {
    final actor = _client.auth.currentUser?.id;
    if (profileId != null && profileId != actor) {
      throw StateError('Identidad inválida');
    }
    if (adId == AdFeedInserter.defaultHouseAd.id) return;
    if ((viewedSeconds != null && viewedSeconds < 0) ||
        (feedPosition != null && feedPosition < 0))
      throw ArgumentError('Valor negativo');
    await _client.from('ad_events').insert({
      'ad_id': adId,
      'profile_id': profileId,
      'event_type': type.name,
      'viewed_seconds': viewedSeconds,
      'feed_position': feedPosition,
    });
  });
}
