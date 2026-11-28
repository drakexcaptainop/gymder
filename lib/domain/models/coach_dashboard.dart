import 'coach.dart';
import 'contact_request.dart';
import 'student_profile.dart';

/// Rango de días del panel de métricas del coach (§8.1).
enum DashboardRange {
  days7(7),
  days30(30),
  days90(90);

  final int days;
  const DashboardRange(this.days);
}

/// Métrica numérica con su variación contra el periodo anterior (§8.1).
class MetricWithDelta {
  final int currentValue;
  final int previousValue;

  const MetricWithDelta({
    required this.currentValue,
    required this.previousValue,
  });

  int get delta => currentValue - previousValue;

  /// Porcentaje de variación vs. periodo anterior (0.0 si ambos son 0, 100.0 si
  /// el periodo anterior fue 0 y el actual es positivo).
  double get deltaPercentage {
    if (previousValue == 0) {
      return currentValue == 0 ? 0.0 : 100.0;
    }
    return ((currentValue - previousValue) / previousValue) * 100.0;
  }
}

/// Punto diario de interés recibido para la gráfica de barras del panel (§8.1).
class DailyInterestPoint {
  final DateTime date;
  final int count;

  const DailyInterestPoint({required this.date, required this.count});
}

/// Métricas agregadas del panel del coach (§8.1).
class CoachDashboardMetrics {
  final DashboardRange range;
  final MetricWithDelta profileViews;
  final MetricWithDelta interestsReceived;
  final MetricWithDelta matches;
  final MetricWithDelta planInquiries;
  final List<DailyInterestPoint> dailyInterest;

  const CoachDashboardMetrics({
    required this.range,
    required this.profileViews,
    required this.interestsReceived,
    required this.matches,
    required this.planInquiries,
    required this.dailyInterest,
  });
}

/// Tarjeta de estudiante interesado en la bandeja del coach (§8.2).
class InterestedStudent {
  final String requestId;
  final String studentId;
  final String studentName;
  final String? studentAvatarPath;
  final int? age;
  final String goal;
  final StudentLevel level;
  final CoachModality modality;
  final double budgetMin;
  final double budgetMax;
  final String currencyCode;
  final double? distanceKm;
  final int compatibilityScore;
  final bool isSuperInterest;
  final String? inquiredPlanId;
  final String? inquiredPlanTitle;
  final ContactRequestStatus status;
  final DateTime createdAt;

  const InterestedStudent({
    required this.requestId,
    required this.studentId,
    required this.studentName,
    this.studentAvatarPath,
    this.age,
    required this.goal,
    required this.level,
    required this.modality,
    required this.budgetMin,
    required this.budgetMax,
    required this.currencyCode,
    this.distanceKm,
    required this.compatibilityScore,
    required this.isSuperInterest,
    this.inquiredPlanId,
    this.inquiredPlanTitle,
    required this.status,
    required this.createdAt,
  });
}
