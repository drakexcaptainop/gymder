/// Eventos de producto definidos en §11.
enum AnalyticsEventName {
  signUp,
  onboardingCompleted,
  swipe,
  matchCreated,
  planViewed,
  planInquired,
  adImpression,
  adClick,
  adSkipped,
  profileViewed,
  accountDeleted,
}

/// Registro inmutable de un evento analítico.
class AnalyticsEvent {
  final AnalyticsEventName name;
  final String? userId;
  final Map<String, Object?> properties;
  final DateTime timestamp;

  const AnalyticsEvent({
    required this.name,
    this.userId,
    this.properties = const {},
    required this.timestamp,
  });
}

/// Puerto de analítica de eventos (§11).
/// Supabase: tabla `analytics_events` (INSERT append-only) o SDK de analítica
/// (PostHog / Amplitude / Firebase Analytics).
abstract class AnalyticsService {
  /// Registra un evento con propiedades arbitrarias serializables.
  Future<void> track({
    required AnalyticsEventName name,
    String? userId,
    Map<String, Object?> properties = const {},
  });

  /// Eventos registrados en memoria (útil para auditoría local y pruebas).
  Future<List<AnalyticsEvent>> getTrackedEvents();
}
