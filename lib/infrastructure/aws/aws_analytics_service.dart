import '../../domain/services/analytics_service.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsAnalyticsService implements AnalyticsService {
  AwsAnalyticsService(this._api);

  final AwsApiClient _api;

  @override
  Future<void> track({
    required AnalyticsEventName name,
    String? userId,
    Map<String, Object?> properties = const {},
  }) async {
    if (userId != null) await requireAwsActor(_api, userId);
    await _api.call('analytics', 'track', {
      'name': name.name,
      'userId': userId,
      'properties': properties,
    });
  }

  @override
  Future<List<AnalyticsEvent>> getTrackedEvents() async {
    if (await _api.currentUserId == null) return [];
    return awsList(
      await _api.call('analytics', 'getTrackedEvents'),
      decodeAnalyticsEvent,
    );
  }
}
