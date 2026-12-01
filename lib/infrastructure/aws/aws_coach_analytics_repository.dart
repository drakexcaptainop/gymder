import '../../domain/models/coach_dashboard.dart';
import '../../domain/repositories/coach_analytics_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsCoachAnalyticsRepository implements CoachAnalyticsRepository {
  AwsCoachAnalyticsRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<CoachDashboardMetrics> getDashboardMetrics({
    required String coachId,
    required DashboardRange range,
  }) async {
    return decodeCoachDashboardMetrics(
      await _api.call('coach-analytics', 'getDashboardMetrics', {
        'coachId': coachId,
        'range': range.name,
      }),
      range,
    );
  }

  @override
  Future<void> recordProfileView({
    required String coachId,
    String? viewerId,
  }) async {
    if (viewerId != null) await requireAwsActor(_api, viewerId);
    await _api.call('coach-analytics', 'recordProfileView', {
      'coachId': coachId,
      'viewerId': viewerId,
    });
  }
}
