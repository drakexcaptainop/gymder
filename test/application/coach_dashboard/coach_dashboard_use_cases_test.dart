import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/coach_dashboard/coach_dashboard_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/domain/models/coach_dashboard.dart';

import '../../support/fixtures.dart';

void main() {
  late Fixture f;
  late GetCoachDashboardMetrics getMetrics;
  late RecordCoachProfileView recordView;
  late GetInterestedStudents getInterested;

  setUp(() {
    f = Fixture(initialNow: DateTime.utc(2026, 11, 28, 12, 0));
    getMetrics = GetCoachDashboardMetrics(f.coachAnalytics);
    recordView = RecordCoachProfileView(f.coachAnalytics);
    getInterested = GetInterestedStudents(
      contactRequests: f.contacts,
      coaches: f.coaches,
      studentProfiles: f.studentProfiles,
      moderation: f.moderation,
      distanceLookup: f.distanceLookup,
    );
  });

  group('GetCoachDashboardMetrics', () {
    test('devuelve métricas y serie diaria para rangos 7, 30 y 90 días', () async {
      final m7 = await getMetrics(
        coachId: carlosCoach,
        range: DashboardRange.days7,
      );
      final m30 = await getMetrics(
        coachId: carlosCoach,
        range: DashboardRange.days30,
      );
      final m90 = await getMetrics(
        coachId: carlosCoach,
        range: DashboardRange.days90,
      );

      expect(m7.dailyInterest, hasLength(7));
      expect(m30.dailyInterest, hasLength(30));
      expect(m90.dailyInterest, hasLength(90));
      expect(m7.profileViews.delta, greaterThan(0));
      expect(m7.interestsReceived.currentValue, greaterThan(0));
      expect(m30.matches.currentValue, greaterThanOrEqualTo(1));
      expect(m30.planInquiries.currentValue, greaterThanOrEqualTo(4));
    });

    test('recordProfileView incrementa las visitas del periodo actual', () async {
      final before = await getMetrics(
        coachId: carlosCoach,
        range: DashboardRange.days7,
      );
      await recordView(coachId: carlosCoach, viewerId: jorge);
      final after = await getMetrics(
        coachId: carlosCoach,
        range: DashboardRange.days7,
      );

      expect(after.profileViews.currentValue, before.profileViews.currentValue + 1);
    });
  });

  group('GetInterestedStudents', () {
    test(
      'devuelve los 8 interesados pendientes con super interés primero y compatibilidad descendente',
      () async {
        final list = await getInterested(coachId: carlosCoach);
        expect(list, hasLength(8));

        // Los primeros 2 tienen super interés
        expect(list[0].isSuperInterest, isTrue);
        expect(list[1].isSuperInterest, isTrue);
        expect(list[2].isSuperInterest, isFalse);

        // Dentro de cada grupo, compatibilidad descendente
        expect(
          list[0].compatibilityScore,
          greaterThanOrEqualTo(list[1].compatibilityScore),
        );
        for (var i = 3; i < list.length; i++) {
          expect(
            list[i - 1].compatibilityScore,
            greaterThanOrEqualTo(list[i].compatibilityScore),
          );
        }
      },
    );

    test('filtra por objetivo y por plan consultado', () async {
      final byGoal = await getInterested(
        coachId: carlosCoach,
        goalFilter: 'Fuerza',
      );
      expect(byGoal, isNotEmpty);
      expect(
        byGoal.every(
          (s) => s.goal == 'Fuerza' || s.studentName == 'Martín Gutiérrez',
        ),
        isTrue,
      );

      final byPlan = await getInterested(
        coachId: carlosCoach,
        planIdFilter: '30000000-0000-4000-8000-000000000001',
      );
      expect(byPlan, hasLength(2));
      expect(
        byPlan.every((s) => s.inquiredPlanTitle == 'Start'),
        isTrue,
      );
    });

    test('excluye estudiantes bloqueados por el coach', () async {
      await BlockUser(f.moderation)(
        blockerId: carlosProfile,
        blockedUserId: '10000000-0000-4000-8000-000000000011',
      );

      final list = await getInterested(coachId: carlosCoach);
      expect(list, hasLength(7));
      expect(
        list.any((s) => s.studentId == '10000000-0000-4000-8000-000000000011'),
        isFalse,
      );
    });
  });
}
