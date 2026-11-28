import '../../domain/services/analytics_service.dart';

class MockAnalyticsService implements AnalyticsService {
  final DateTime Function() _clock;
  final List<AnalyticsEvent> _events = [];

  MockAnalyticsService({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  @override
  Future<void> track({
    required AnalyticsEventName name,
    String? userId,
    Map<String, Object?> properties = const {},
  }) async {
    _events.add(
      AnalyticsEvent(
        name: name,
        userId: userId,
        properties: Map.unmodifiable(properties),
        timestamp: _clock().toUtc(),
      ),
    );
  }

  @override
  Future<List<AnalyticsEvent>> getTrackedEvents() async {
    return List.unmodifiable(_events);
  }
}
