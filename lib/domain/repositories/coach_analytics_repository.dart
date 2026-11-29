import '../models/coach_dashboard.dart';

/// Puerto de analítica y métricas del panel del coach (§8.1).
/// Supabase: función RPC `get_coach_dashboard_metrics(coach_id, range_days)`
/// y tabla `coach_profile_views` (INSERT, SELECT agregado por periodo).
abstract class CoachAnalyticsRepository {
  /// Métricas del coach para [range] (7/30/90 días), con comparación contra el
  /// periodo anterior inmediato y serie diaria de interés recibido.
  Future<CoachDashboardMetrics> getDashboardMetrics({
    required String coachId,
    required DashboardRange range,
  });

  /// Registra una visita al perfil completo del coach.
  Future<void> recordProfileView({required String coachId, String? viewerId});
}
