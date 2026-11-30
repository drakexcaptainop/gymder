import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/services/analytics_service.dart';
import '../supabase_coach_support.dart';

class SupabaseAnalyticsService implements AnalyticsService {
  SupabaseAnalyticsService(this._client);
  final SupabaseClient _client;
  @override
  Future<void> track({
    required AnalyticsEventName name,
    String? userId,
    Map<String, Object?> properties = const {},
  }) => coachGuard(() async {
    final actor = _client.auth.currentUser?.id;
    if (userId != null && userId != actor)
      throw StateError('Identidad no válida');
    await _client.from('analytics_events').insert({
      'user_id': userId,
      'name': coachSnake(name.name),
      'properties': properties,
    });
  });
  @override
  Future<List<AnalyticsEvent>> getTrackedEvents() => coachGuard(() async {
    final actor = _client.auth.currentUser?.id;
    if (actor == null) return [];
    final events = <AnalyticsEvent>[];
    var offset = 0;
    while (true) {
      final rows = await _client
          .from('analytics_events')
          .select()
          .eq('user_id', actor)
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + 999);
      events.addAll(
        rows.map(
          (r) => AnalyticsEvent(
            name: AnalyticsEventName.values.firstWhere(
              (e) => coachSnake(e.name) == r['name'],
            ),
            userId: r['user_id'],
            properties: Map<String, Object?>.from(r['properties']),
            timestamp: DateTime.parse(r['created_at']).toUtc(),
          ),
        ),
      );
      if (rows.length < 1000) return events;
      offset += rows.length;
    }
  });
}
