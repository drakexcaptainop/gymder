import '../../domain/models/coach_dashboard.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/models/student_profile.dart';
import '../../domain/repositories/coach_analytics_repository.dart';
import '../../domain/repositories/coach_repository.dart';
import '../../domain/repositories/contact_request_repository.dart';
import '../../domain/repositories/student_profile_repository.dart';
import '../../domain/services/compatibility_scorer.dart';
import '../../domain/services/moderation_service.dart';

/// Métricas del panel del coach por rango 7 / 30 / 90 días con variación vs.
/// periodo anterior y serie diaria de interés (§8.1).
class GetCoachDashboardMetrics {
  final CoachAnalyticsRepository _repository;

  const GetCoachDashboardMetrics(this._repository);

  Future<CoachDashboardMetrics> call({
    required String coachId,
    DashboardRange range = DashboardRange.days7,
  }) => _repository.getDashboardMetrics(coachId: coachId, range: range);
}

/// Registra una visita al perfil completo del coach.
class RecordCoachProfileView {
  final CoachAnalyticsRepository _repository;

  const RecordCoachProfileView(this._repository);

  Future<void> call({required String coachId, String? viewerId}) =>
      _repository.recordProfileView(coachId: coachId, viewerId: viewerId);
}

/// Lista de estudiantes interesados para la vista "Interesados" del coach (§8.2):
/// - Super interés siempre primero.
/// - Luego ordenados por compatibilidad descendente y fecha más reciente.
/// - Filtrables por objetivo (`goal`) y por plan consultado (`planId`).
/// - Excluye estudiantes bloqueados por el coach.
class GetInterestedStudents {
  final ContactRequestRepository _contactRequests;
  final CoachRepository _coaches;
  final StudentProfileRepository _studentProfiles;
  final ModerationService _moderation;
  final double? Function(String studentId, String coachId)? _distanceLookup;

  const GetInterestedStudents({
    required ContactRequestRepository contactRequests,
    required CoachRepository coaches,
    required StudentProfileRepository studentProfiles,
    required ModerationService moderation,
    double? Function(String studentId, String coachId)? distanceLookup,
  }) : _contactRequests = contactRequests,
       _coaches = coaches,
       _studentProfiles = studentProfiles,
       _moderation = moderation,
       _distanceLookup = distanceLookup;

  String _norm(String value) => value.trim().toLowerCase();

  Future<List<InterestedStudent>> call({
    required String coachId,
    String? goalFilter,
    String? planIdFilter,
    bool includeResolved = false,
  }) async {
    final coach = await _coaches.getCoachById(coachId);
    final requests = await _contactRequests.getCoachRequests(coachId);
    final blockedIds = coach == null
        ? const <String>{}
        : await _moderation.getBlockedUserIds(coach.profileId);

    final interested = <InterestedStudent>[];
    for (final req in requests) {
      if (!includeResolved && req.status != ContactRequestStatus.pending) {
        continue;
      }
      if (blockedIds.contains(req.studentId)) continue;

      final student =
          await _studentProfiles.getStudentProfile(req.studentId) ??
          StudentProfile(
            userId: req.studentId,
            name: req.studentName,
            goals: req.studentGoal != null ? [req.studentGoal!] : const [],
          );

      final primaryGoal =
          req.studentGoal ??
          (student.goals.isNotEmpty ? student.goals.first : 'Salud general');

      if (goalFilter != null && goalFilter.trim().isNotEmpty) {
        final targetGoal = _norm(goalFilter);
        final matchesPrimary = _norm(primaryGoal) == targetGoal;
        final matchesAnyGoal = student.goals.any((g) => _norm(g) == targetGoal);
        if (!matchesPrimary && !matchesAnyGoal) continue;
      }

      if (planIdFilter != null && planIdFilter.trim().isNotEmpty) {
        if (req.inquiredPlanId != planIdFilter) continue;
      }

      final compatScore = coach == null
          ? 0
          : computeCompatibility(student, coach).score;

      interested.add(
        InterestedStudent(
          requestId: req.id,
          studentId: req.studentId,
          studentName: req.studentName ?? student.name ?? 'Estudiante',
          studentAvatarPath: req.studentAvatarPath ?? student.photoUrl,
          age: student.age,
          goal: primaryGoal,
          level: student.level,
          modality: student.modality,
          budgetMin: student.budgetMin,
          budgetMax: student.budgetMax,
          currencyCode: student.currencyCode,
          distanceKm: _distanceLookup?.call(req.studentId, coachId),
          compatibilityScore: compatScore,
          isSuperInterest: req.isSuperInterest,
          inquiredPlanId: req.inquiredPlanId,
          inquiredPlanTitle: req.inquiredPlanTitle,
          status: req.status,
          createdAt: req.createdAt,
        ),
      );
    }

    interested.sort((a, b) {
      if (a.isSuperInterest != b.isSuperInterest) {
        return a.isSuperInterest ? -1 : 1;
      }
      final compatCmp = b.compatibilityScore.compareTo(a.compatibilityScore);
      if (compatCmp != 0) return compatCmp;
      return b.createdAt.compareTo(a.createdAt);
    });
    return interested;
  }
}
