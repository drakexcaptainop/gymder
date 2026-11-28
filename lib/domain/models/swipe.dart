import '../services/compatibility_scorer.dart';
import 'coach.dart';
import 'contact_request.dart';

/// Acción de swipe del estudiante sobre una tarjeta de coach (§7.1, §9, §10).
enum SwipeType { like, pass, superInterest }

/// Registro de un swipe del estudiante sobre un coach (tabla swipes).
class Swipe {
  final String id;
  final String studentId;
  final String coachId;
  final SwipeType type;
  final String sessionId;
  final DateTime createdAt;

  const Swipe({
    required this.id,
    required this.studentId,
    required this.coachId,
    required this.type,
    required this.sessionId,
    required this.createdAt,
  });
}

/// Estado de los límites diarios y de sesión de una cuenta gratuita (§7.1, §9):
/// - 1 super interés por día.
/// - 1 deshacer por sesión.
class SwipeLimits {
  static const int freeDailySuperLimit = 1;
  static const int freeSessionUndoLimit = 1;

  final int superInterestsUsedToday;
  final int undosUsedInSession;
  final bool hasUndoableSwipe;

  const SwipeLimits({
    required this.superInterestsUsedToday,
    required this.undosUsedInSession,
    required this.hasUndoableSwipe,
  });

  int get superInterestsRemainingToday =>
      (freeDailySuperLimit - superInterestsUsedToday).clamp(
        0,
        freeDailySuperLimit,
      );

  int get undosRemainingInSession =>
      (freeSessionUndoLimit - undosUsedInSession).clamp(
        0,
        freeSessionUndoLimit,
      );

  bool get canSuperInterest => superInterestsRemainingToday > 0;
  bool get canUndo => hasUndoableSwipe && undosRemainingInSession > 0;
}

/// Resultado de registrar un swipe.
class SwipeResult {
  final Swipe swipe;

  /// Solicitud de contacto pendiente o aceptada creada/existente al dar
  /// `like` o `superInterest`. Es `null` en `pass`.
  final ContactRequest? contactRequest;

  /// Verdadero si ya existía una solicitud aceptada (match) con ese coach.
  final bool isMatch;

  final SwipeLimits limits;

  const SwipeResult({
    required this.swipe,
    this.contactRequest,
    this.isMatch = false,
    required this.limits,
  });
}

/// Filtros aplicables al feed de Descubrir (§7.2).
class DiscoveryFilter {
  final CoachModality? modality;
  final double? maxDistanceKm;
  final List<String> specialties;
  final double? minPrice;
  final double? maxPrice;
  final double? minRating;
  final String? gender;
  final String? language;

  const DiscoveryFilter({
    this.modality,
    this.maxDistanceKm,
    this.specialties = const [],
    this.minPrice,
    this.maxPrice,
    this.minRating,
    this.gender,
    this.language,
  });

  bool get hasActiveFilters =>
      modality != null ||
      maxDistanceKm != null ||
      specialties.isNotEmpty ||
      minPrice != null ||
      maxPrice != null ||
      minRating != null ||
      (gender != null && gender!.isNotEmpty) ||
      (language != null && language!.isNotEmpty);
}

/// Coach enriquecido con su puntaje y razones de compatibilidad para el feed.
class RankedCoach {
  final Coach coach;
  final CompatibilityScore compatibility;

  const RankedCoach({required this.coach, required this.compatibility});
}
