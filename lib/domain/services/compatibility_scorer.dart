import '../models/coach.dart';
import '../models/student_profile.dart';

/// Resultado del cálculo de compatibilidad entre estudiante y coach (§7.1, §7.3, §9).
class CompatibilityScore {
  /// Puntaje entero en el rango 0..100.
  final int score;

  /// Entre 2 y 3 razones legibles para mostrar en la ficha del coach.
  final List<String> reasons;

  const CompatibilityScore({required this.score, required this.reasons});
}

/// Pesos oficiales de compatibilidad (§9):
/// - 40% objetivos del estudiante vs. especialidades del coach
/// - 25% distancia / modalidad
/// - 20% presupuesto del estudiante vs. tarifa del coach
/// - 10% calificación del coach
/// -  5% actividad reciente del coach
const double kWeightGoals = 40.0;
const double kWeightDistanceModality = 25.0;
const double kWeightBudget = 20.0;
const double kWeightRating = 10.0;
const double kWeightRecentActivity = 5.0;

const Map<String, List<String>> _kGoalToSpecialties = {
  'bajar de peso': ['perdida de grasa', 'funcional', 'running', 'crossfit'],
  'ganar musculo': ['hipertrofia', 'fuerza'],
  'fuerza': ['fuerza', 'calistenia', 'crossfit', 'hipertrofia'],
  'resistencia': ['running', 'crossfit', 'funcional'],
  'movilidad': ['movilidad', 'yoga', 'pilates'],
  'rehabilitacion': ['rehabilitacion', 'adulto mayor', 'movilidad', 'pilates'],
  'preparacion para competencia': [
    'deportes especificos',
    'crossfit',
    'fuerza',
    'running',
  ],
  'salud general': ['funcional', 'yoga', 'pilates', 'adulto mayor'],
};

String _normalize(String input) {
  return input
      .trim()
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ñ', 'n');
}

/// Función pura que calcula la compatibilidad (0–100) y 2–3 razones legibles
/// entre un [StudentProfile] y un [Coach].
CompatibilityScore computeCompatibility(StudentProfile student, Coach coach) {
  // 1. Objetivos vs. especialidades (40%)
  final coachSpecs = coach.effectiveSpecialties;
  final normalizedCoachSpecs = coachSpecs.map(_normalize).toList();
  final goals = student.goals.isEmpty ? const ['Salud general'] : student.goals;

  String? matchedSpecialtyDisplay;
  var matchedGoals = 0;
  for (final goal in goals) {
    final normGoal = _normalize(goal);
    final mapped = _kGoalToSpecialties[normGoal] ?? [normGoal];
    var hit = false;
    for (var i = 0; i < normalizedCoachSpecs.length; i++) {
      final coachSpec = normalizedCoachSpecs[i];
      if (mapped.any(
        (m) => coachSpec.contains(m) || m.contains(coachSpec),
      )) {
        hit = true;
        matchedSpecialtyDisplay ??= coachSpecs[i];
        break;
      }
    }
    if (hit) matchedGoals++;
  }
  final goalsRatio = goals.isEmpty ? 0.0 : matchedGoals / goals.length;

  // 2. Distancia / modalidad (25%)
  final coachModality = coach.modality ?? CoachModality.hybrid;
  double distanceModalityRatio;
  String? locationReason;

  if (student.modality == CoachModality.online) {
    if (coachModality == CoachModality.online ||
        coachModality == CoachModality.hybrid) {
      distanceModalityRatio = 1.0;
      locationReason = 'Trabaja online';
    } else {
      distanceModalityRatio = 0.2;
    }
  } else if (student.modality == CoachModality.inPerson) {
    if (coachModality == CoachModality.online) {
      distanceModalityRatio = 0.0;
    } else {
      final km = coach.distanceKm;
      final radius = student.radiusKm > 0 ? student.radiusKm.toDouble() : 10.0;
      if (km == null) {
        distanceModalityRatio = 0.7;
        locationReason = coach.city != null
            ? 'Entrena presencial en ${coach.city}'
            : 'Entrena presencial';
      } else {
        distanceModalityRatio = (1.0 - (km / (radius * 1.5))).clamp(0.0, 1.0);
        if (km <= radius) {
          locationReason = 'A ${km.round()} km de ti';
        }
      }
    }
  } else {
    // Student acepta ambas modalidades (hybrid)
    if (coachModality == CoachModality.hybrid) {
      distanceModalityRatio = 1.0;
      locationReason = coach.distanceKm != null
          ? 'A ${coach.distanceKm!.round()} km y online'
          : 'Ofrece presencial y online';
    } else if (coachModality == CoachModality.online) {
      distanceModalityRatio = 0.9;
      locationReason = 'Trabaja online';
    } else {
      final km = coach.distanceKm;
      final radius = student.radiusKm > 0 ? student.radiusKm.toDouble() : 10.0;
      distanceModalityRatio = km == null
          ? 0.8
          : (1.0 - (km / (radius * 1.5))).clamp(0.2, 1.0);
      if (km != null && km <= radius) {
        locationReason = 'A ${km.round()} km de ti';
      }
    }
  }

  // 3. Presupuesto vs. tarifa (20%)
  double budgetRatio;
  String? budgetReason;
  final price = coach.startingPrice;
  if (price == null) {
    budgetRatio = 0.5;
  } else if (price <= student.budgetMax && price >= student.budgetMin) {
    budgetRatio = 1.0;
    budgetReason = 'Dentro de tu presupuesto';
  } else if (price < student.budgetMin) {
    budgetRatio = 0.95;
    budgetReason = 'Dentro de tu presupuesto';
  } else {
    final excess = price - student.budgetMax;
    final tolerance = student.budgetMax > 0 ? student.budgetMax * 0.5 : 100.0;
    budgetRatio = (1.0 - (excess / tolerance)).clamp(0.0, 1.0);
  }

  // 4. Calificación (10%)
  final ratingRatio = (coach.rating / 5.0).clamp(0.0, 1.0);

  // 5. Actividad reciente (5%)
  final activityRatio = coach.recentActivityScore.clamp(0.0, 1.0);

  final rawScore =
      goalsRatio * kWeightGoals +
      distanceModalityRatio * kWeightDistanceModality +
      budgetRatio * kWeightBudget +
      ratingRatio * kWeightRating +
      activityRatio * kWeightRecentActivity;

  final score = rawScore.round().clamp(0, 100);

  // Construye 2–3 razones legibles priorizadas por impacto.
  final reasons = <String>[];
  if (matchedSpecialtyDisplay != null) {
    reasons.add(
      'Entrena ${matchedSpecialtyDisplay.toLowerCase()} como buscas',
    );
  }
  if (locationReason != null) {
    reasons.add(locationReason);
  }
  if (budgetReason != null) {
    reasons.add(budgetReason);
  }
  if (reasons.length < 3 && coach.rating >= 4.5 && coach.reviewsCount > 0) {
    reasons.add(
      'Calificación destacada (${coach.rating.toStringAsFixed(1)})',
    );
  }
  if (reasons.length < 2 && coach.experienceYears > 0) {
    reasons.add('${coach.experienceYears} años de experiencia');
  }
  if (reasons.length < 2 && coach.isVerified) {
    reasons.add('Perfil verificado');
  }
  if (reasons.length < 2 && coach.city != null && coach.city!.isNotEmpty) {
    reasons.add('Disponible en ${coach.city}');
  }

  return CompatibilityScore(
    score: score,
    reasons: List.unmodifiable(reasons.take(3)),
  );
}
