import '../../domain/models/coach_dashboard.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/repositories/coach_analytics_repository.dart';
import '../../domain/repositories/contact_request_repository.dart';

class _ProfileViewEvent {
  final String coachId;
  final String? viewerId;
  final DateTime viewedAt;

  const _ProfileViewEvent({
    required this.coachId,
    this.viewerId,
    required this.viewedAt,
  });
}

/// Implementación mock determinista de [CoachAnalyticsRepository].
/// Combina visitas registradas en memoria + solicitudes reales del periodo
/// con un histórico base determinista para que los rangos 7/30/90 días tengan
/// variación y serie diaria coherentes.
class MockCoachAnalyticsRepository implements CoachAnalyticsRepository {
  final ContactRequestRepository _contactRequests;
  final DateTime Function() _clock;
  final List<_ProfileViewEvent> _views = [];

  MockCoachAnalyticsRepository({
    required ContactRequestRepository contactRequests,
    DateTime Function()? clock,
  }) : _contactRequests = contactRequests,
       _clock = clock ?? (() => DateTime.now().toUtc());

  DateTime _startOfDay(DateTime dt) {
    final u = dt.toUtc();
    return DateTime.utc(u.year, u.month, u.day);
  }

  @override
  Future<void> recordProfileView({
    required String coachId,
    String? viewerId,
  }) async {
    _views.add(
      _ProfileViewEvent(
        coachId: coachId,
        viewerId: viewerId,
        viewedAt: _clock().toUtc(),
      ),
    );
  }

  @override
  Future<CoachDashboardMetrics> getDashboardMetrics({
    required String coachId,
    required DashboardRange range,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final now = _clock().toUtc();
    final today = _startOfDay(now);
    final days = range.days;
    final currentStart = today.subtract(Duration(days: days - 1));
    final previousStart = currentStart.subtract(Duration(days: days));

    final requests = await _contactRequests.getCoachRequests(coachId);

    bool inCurrent(DateTime d) => !d.toUtc().isBefore(currentStart);
    bool inPrevious(DateTime d) =>
        !d.toUtc().isBefore(previousStart) && d.toUtc().isBefore(currentStart);

    // Histórico base determinista por rango (para que la UI del panel sea rica).
    final baseViewsCurrent = switch (range) {
      DashboardRange.days7 => 124,
      DashboardRange.days30 => 480,
      DashboardRange.days90 => 1320,
    };
    final baseViewsPrevious = switch (range) {
      DashboardRange.days7 => 102,
      DashboardRange.days30 => 415,
      DashboardRange.days90 => 1110,
    };

    final liveViewsCurrent = _views
        .where((v) => v.coachId == coachId && inCurrent(v.viewedAt))
        .length;
    final liveViewsPrevious = _views
        .where((v) => v.coachId == coachId && inPrevious(v.viewedAt))
        .length;

    final currentInterests = requests
        .where((r) => inCurrent(r.createdAt))
        .length;
    final previousInterests = requests
        .where((r) => inPrevious(r.createdAt))
        .length;

    final currentMatches = requests
        .where(
          (r) =>
              r.status == ContactRequestStatus.accepted &&
              inCurrent(r.resolvedAt ?? r.createdAt),
        )
        .length;
    final previousMatches = requests
        .where(
          (r) =>
              r.status == ContactRequestStatus.accepted &&
              inPrevious(r.resolvedAt ?? r.createdAt),
        )
        .length;

    final currentPlanInquiries = requests
        .where((r) => r.inquiredPlanId != null && inCurrent(r.createdAt))
        .length;
    final previousPlanInquiries = requests
        .where((r) => r.inquiredPlanId != null && inPrevious(r.createdAt))
        .length;

    // Serie diaria de interés recibido en el rango seleccionado.
    final countsByDay = <DateTime, int>{};
    for (final req in requests) {
      final day = _startOfDay(req.createdAt);
      if (!day.isBefore(currentStart) && !day.isAfter(today)) {
        countsByDay[day] = (countsByDay[day] ?? 0) + 1;
      }
    }

    final dailySeries = List<DailyInterestPoint>.generate(days, (i) {
      final day = currentStart.add(Duration(days: i));
      return DailyInterestPoint(date: day, count: countsByDay[day] ?? 0);
    });

    return CoachDashboardMetrics(
      range: range,
      profileViews: MetricWithDelta(
        currentValue: baseViewsCurrent + liveViewsCurrent,
        previousValue: baseViewsPrevious + liveViewsPrevious,
      ),
      interestsReceived: MetricWithDelta(
        currentValue: currentInterests,
        previousValue: previousInterests,
      ),
      matches: MetricWithDelta(
        currentValue: currentMatches,
        previousValue: previousMatches,
      ),
      planInquiries: MetricWithDelta(
        currentValue: currentPlanInquiries,
        previousValue: previousPlanInquiries,
      ),
      dailyInterest: List.unmodifiable(dailySeries),
    );
  }
}
