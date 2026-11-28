import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/student_profile.dart';
import 'package:gymder/domain/services/compatibility_scorer.dart';

void main() {
  group('computeCompatibility', () {
    const baseStudent = StudentProfile(
      userId: 's1',
      goals: ['Fuerza', 'Ganar músculo'],
      level: StudentLevel.intermediate,
      modality: CoachModality.inPerson,
      radiusKm: 10,
      budgetMin: 100,
      budgetMax: 200,
      city: 'La Paz',
    );

    const idealCoach = Coach(
      id: 'c1',
      profileId: 'p1',
      name: 'Carlos Mendoza',
      specialties: ['Fuerza', 'Hipertrofia'],
      modality: CoachModality.inPerson,
      distanceKm: 0,
      startingPrice: 150,
      currencyCode: 'BOB',
      rating: 5.0,
      reviewsCount: 12,
      recentActivityScore: 1.0,
      experienceYears: 8,
      isVerified: true,
    );

    test('otorga 100 cuando todos los factores coinciden al máximo', () {
      final result = computeCompatibility(baseStudent, idealCoach);
      expect(result.score, 100);
      expect(result.reasons.length, inInclusiveRange(2, 3));
      expect(result.reasons.first, contains('fuerza'));
      expect(result.reasons, contains('Dentro de tu presupuesto'));
    });

    test('respeta exactamente los pesos 40/25/20/10/5', () {
      const zeroCoach = Coach(
        id: 'c0',
        profileId: 'p0',
        name: 'Zero',
        specialties: ['Embarazo'],
        modality: CoachModality.online, // 0% para estudiante presencial
        startingPrice: 1000, // fuera de presupuesto -> 0%
        currencyCode: 'BOB',
        rating: 0.0, // 0%
        recentActivityScore: 0.0, // 0%
      );
      expect(computeCompatibility(baseStudent, zeroCoach).score, 0);

      // Solo objetivos (40%)
      final onlyGoals = computeCompatibility(
        baseStudent,
        zeroCoach.copyWith(specialties: ['Fuerza', 'Hipertrofia']),
      );
      expect(onlyGoals.score, 40);

      // Solo distancia/modalidad (25%)
      final onlyDist = computeCompatibility(
        baseStudent,
        zeroCoach.copyWith(modality: CoachModality.inPerson, distanceKm: 0),
      );
      expect(onlyDist.score, 25);

      // Solo presupuesto (20%)
      final onlyBudget = computeCompatibility(
        baseStudent,
        zeroCoach.copyWith(startingPrice: 150),
      );
      expect(onlyBudget.score, 20);

      // Solo calificación (10%)
      final onlyRating = computeCompatibility(
        baseStudent,
        zeroCoach.copyWith(rating: 5.0),
      );
      expect(onlyRating.score, 10);

      // Solo actividad reciente (5%)
      final onlyActivity = computeCompatibility(
        baseStudent,
        zeroCoach.copyWith(recentActivityScore: 1.0),
      );
      expect(onlyActivity.score, 5);
    });

    test('genera razones legibles para distancia, presupuesto y modalidad online', () {
      final nearCoach = idealCoach.copyWith(distanceKm: 3.0);
      final resNear = computeCompatibility(baseStudent, nearCoach);
      expect(resNear.reasons, contains('A 3 km de ti'));
      expect(resNear.reasons, contains('Dentro de tu presupuesto'));

      final onlineStudent = baseStudent.copyWith(modality: CoachModality.online);
      final onlineCoach = idealCoach.copyWith(
        modality: CoachModality.online,
        distanceKm: null,
      );
      final resOnline = computeCompatibility(onlineStudent, onlineCoach);
      expect(resOnline.reasons, contains('Trabaja online'));
      expect(resOnline.score, greaterThanOrEqualTo(90));
    });

    test('compara objetivos y especialidades ignorando mayúsculas y tildes', () {
      final student = baseStudent.copyWith(goals: ['rehabilitacion']);
      final coach = idealCoach.copyWith(specialties: ['Rehabilitación']);
      final result = computeCompatibility(student, coach);
      expect(result.score, 100);
      expect(result.reasons.first, contains('rehabilitación'));
    });
  });
}
