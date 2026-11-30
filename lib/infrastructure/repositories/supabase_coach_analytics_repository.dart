import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/coach_dashboard.dart';
import '../../domain/repositories/coach_analytics_repository.dart';
import '../supabase_coach_support.dart';

class SupabaseCoachAnalyticsRepository implements CoachAnalyticsRepository {
  SupabaseCoachAnalyticsRepository(this._client);
  final SupabaseClient _client;
  @override
  Future<void> recordProfileView({required String coachId, String? viewerId}) =>
      coachGuard(() async {
        final actor = _client.auth.currentUser?.id;
        if (viewerId != null && viewerId != actor)
          throw StateError('Identidad no válida');
        await _client.from('coach_profile_views').insert({
          'coach_id': coachId,
          'viewer_id': actor,
        });
      });
  @override
  Future<CoachDashboardMetrics> getDashboardMetrics({
    required String coachId,
    required DashboardRange range,
  }) => coachGuard(() async {
    final raw = await _client.rpc(
      'get_coach_dashboard_metrics',
      params: {'p_coach_id': coachId, 'p_range_days': range.days},
    );
    if (raw == null) throw StateError('Métricas no disponibles');
    final r = Map<String, dynamic>.from(raw);
    MetricWithDelta metric(String key) {
      final v = r[key] as Map;
      return MetricWithDelta(
        currentValue: v['current'] as int,
        previousValue: v['previous'] as int,
      );
    }

    return CoachDashboardMetrics(
      range: range,
      profileViews: metric('profile_views'),
      interestsReceived: metric('interests_received'),
      matches: metric('matches'),
      planInquiries: metric('plan_inquiries'),
      dailyInterest: (r['daily_interest'] as List)
          .map(
            (e) => DailyInterestPoint(
              date: DateTime.parse(e['date'] as String).toUtc(),
              count: e['count'] as int,
            ),
          )
          .toList(),
    );
  });
}
