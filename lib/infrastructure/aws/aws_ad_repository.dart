import '../../domain/models/ad.dart';
import '../../domain/repositories/ad_repository.dart';
import '../../domain/services/ad_feed_inserter.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsAdRepository implements AdRepository {
  AwsAdRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<List<Ad>> getActiveAds() async {
    return awsList(await _api.call('ads', 'getActiveAds'), decodeAd);
  }

  @override
  Future<void> trackEvent({
    required String adId,
    String? profileId,
    required AdEventType type,
    int? viewedSeconds,
    int? feedPosition,
  }) async {
    if (profileId != null) await requireAwsActor(_api, profileId);
    if (adId == AdFeedInserter.defaultHouseAd.id) return;
    if ((viewedSeconds != null && viewedSeconds < 0) ||
        (feedPosition != null && feedPosition < 0)) {
      throw ArgumentError('Valor negativo');
    }
    await _api.call('ads', 'trackEvent', {
      'adId': adId,
      'profileId': profileId,
      'type': type.name,
      'viewedSeconds': viewedSeconds,
      'feedPosition': feedPosition,
    });
  }
}
