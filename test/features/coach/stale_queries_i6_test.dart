import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/coach_dashboard/coach_dashboard_use_cases.dart';
import 'package:gymder/application/coach_profile/coach_profile_use_cases.dart';
import 'package:gymder/application/contact/contact_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/application/plans/plan_use_cases.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/models/coach_dashboard.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/repositories/coach_analytics_repository.dart';
import 'package:gymder/domain/repositories/contact_request_repository.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

import '../../support/fixtures.dart';

class _ControlledAnalyticsRepo implements CoachAnalyticsRepository {
  final Map<DashboardRange, Completer<CoachDashboardMetrics>> completers = {};
  bool failDays30 = false;

  @override
  Future<CoachDashboardMetrics> getDashboardMetrics({
    required String coachId,
    required DashboardRange range,
  }) async {
    if (range == DashboardRange.days30 && failDays30) {
      throw StateError('Fallo al cargar 30 días');
    }
    final c = completers[range];
    if (c != null) return c.future;
    return CoachDashboardMetrics(
      range: range,
      profileViews: MetricWithDelta(currentValue: range.days, previousValue: 1),
      interestsReceived: const MetricWithDelta(currentValue: 1, previousValue: 0),
      matches: const MetricWithDelta(currentValue: 1, previousValue: 0),
      planInquiries: const MetricWithDelta(currentValue: 0, previousValue: 0),
      dailyInterest: const [],
    );
  }

  @override
  Future<void> recordProfileView({required String coachId, String? viewerId}) async {}
}

class _ControlledContactRepo implements ContactRequestRepository {
  final List<Completer<List<ContactRequest>>> queue = [];

  @override
  Future<List<ContactRequest>> getCoachRequests(String coachId) {
    final c = Completer<List<ContactRequest>>();
    queue.add(c);
    return c.future;
  }

  @override
  Future<ContactRequest> cancelRequest(String requestId) => throw UnimplementedError();
  @override
  Future<ContactRequest> createRequest({
    required String studentId,
    required String coachId,
    String? message,
    bool isSuperInterest = false,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? studentGoal,
  }) => throw UnimplementedError();
  @override
  Future<List<ContactRequest>> getStudentRequests(String studentId) async => const [];
  @override
  Future<ContactRequest> resolveRequest({
    required String requestId,
    required String coachId,
    required ContactRequestStatus status,
  }) => throw UnimplementedError();
  @override
  Future<void> deleteRequestsForCoach(String coachId) async {}
}

void main() {
  group('I6: respuestas tardías no sustituyen selección vigente y error de rango es visible', () {
    test('Panel descarta respuesta tardía de 30 días cuando 90 días ya respondió', () async {
      final f = Fixture();
      final analyticsRepo = _ControlledAnalyticsRepo();
      final c30 = Completer<CoachDashboardMetrics>();
      final c90 = Completer<CoachDashboardMetrics>();
      analyticsRepo.completers[DashboardRange.days30] = c30;
      analyticsRepo.completers[DashboardRange.days90] = c90;

      final ctrl = CoachDashboardController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getCoachProfile: GetCoachProfile(f.coachProfiles),
        setCoachVisibility: SetCoachVisibility(f.coachProfiles),
        setCoachPaused: SetCoachPaused(f.coachProfiles),
        getMetrics: GetCoachDashboardMetrics(analyticsRepo),
        getInterestedStudents: GetInterestedStudents(
          contactRequests: f.contacts,
          coaches: f.coaches,
          studentProfiles: f.studentProfiles,
          moderation: f.moderation,
        ),
        resolveContactRequest: ResolveContactRequest(f.contacts),
        findConversation: FindConversationBetween(f.chat),
        analytics: f.analytics,
      );
      await ctrl.load();
      expect(ctrl.metrics?.range, DashboardRange.days7);

      // Arrancar 30d y luego 90d; resolver 90d primero y 30d tarde
      final f30 = ctrl.setRange(DashboardRange.days30);
      final f90 = ctrl.setRange(DashboardRange.days90);
      c90.complete(
        const CoachDashboardMetrics(
          range: DashboardRange.days90,
          profileViews: MetricWithDelta(currentValue: 900, previousValue: 800),
          interestsReceived: MetricWithDelta(currentValue: 90, previousValue: 80),
          matches: MetricWithDelta(currentValue: 9, previousValue: 8),
          planInquiries: MetricWithDelta(currentValue: 9, previousValue: 8),
          dailyInterest: [],
        ),
      );
      await f90;
      expect(ctrl.range, DashboardRange.days90);
      expect(ctrl.metrics?.range, DashboardRange.days90);
      expect(ctrl.metrics?.profileViews.currentValue, 900);

      c30.complete(
        const CoachDashboardMetrics(
          range: DashboardRange.days30,
          profileViews: MetricWithDelta(currentValue: 300, previousValue: 200),
          interestsReceived: MetricWithDelta(currentValue: 30, previousValue: 20),
          matches: MetricWithDelta(currentValue: 3, previousValue: 2),
          planInquiries: MetricWithDelta(currentValue: 3, previousValue: 2),
          dailyInterest: [],
        ),
      );
      await f30;
      expect(ctrl.range, DashboardRange.days90);
      expect(ctrl.metrics?.range, DashboardRange.days90);
      expect(ctrl.metrics?.profileViews.currentValue, 900);
      ctrl.dispose();
    });

    testWidgets('Panel muestra error de sección con Reintentar al fallar cambio a 30 días', (tester) async {
      final analyticsRepo = _ControlledAnalyticsRepo()..failDays30 = true;
      final deps = AppDependencies.forTesting(
        coachAnalyticsRepository: analyticsRepo,
      );
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AppDependencies>.value(value: deps),
            Provider<AuthRepository>.value(value: auth),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const CoachDashboardTab(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('30 días'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('30 días'));
      await tester.pumpAndSettle();

      expect(find.text('Reintentar'), findsOneWidget);

      // Al reintentar tras recuperarse la red, vuelven las métricas de 30 días
      analyticsRepo.failDays30 = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Reintentar'), findsNothing);
      expect(find.text('30'), findsWidgets);
    });

    test('Interesados descarta respuesta tardía y aplica filtros capturados al lanzar', () async {
      final f = Fixture();
      final controlled = _ControlledContactRepo();
      final ctrl = CoachInterestedController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getInterestedStudents: GetInterestedStudents(
          contactRequests: controlled,
          coaches: f.coaches,
          studentProfiles: f.studentProfiles,
          moderation: f.moderation,
        ),
        getAllCoachPlans: GetAllCoachPlans(f.plans),
        resolveContactRequest: ResolveContactRequest(f.contacts),
        findConversation: FindConversationBetween(f.chat),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        analytics: f.analytics,
      );

      final firstLoad = ctrl.setPlanFilter(planId: null, onlyWithPlan: true);
      await Future<void>.delayed(const Duration(milliseconds: 70));
      final secondLoad = ctrl.setPlanFilter(planId: null, onlyWithPlan: false);
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(controlled.queue, hasLength(2));

      final reqWithoutPlan = ContactRequest(
        id: 'req-no-plan',
        studentId: laura,
        coachId: carlosCoach,
        studentName: 'Laura Camacho',
        studentGoal: 'Movilidad',
        createdAt: DateTime.utc(2026, 11, 28),
      );
      final reqWithPlan = ContactRequest(
        id: 'req-with-plan',
        studentId: jorge,
        coachId: carlosCoach,
        studentName: 'Jorge Barahona',
        inquiredPlanId: 'plan-1',
        inquiredPlanTitle: 'Plus',
        studentGoal: 'Fuerza',
        createdAt: DateTime.utc(2026, 11, 28),
      );

      // Resolver segundo filtro primero (sin filtro de plan -> devuelve ambos)
      controlled.queue[1].complete([reqWithoutPlan, reqWithPlan]);
      await secondLoad;
      expect(ctrl.students.map((s) => s.requestId), hasLength(2));

      // Resolver primer filtro tarde (solo con plan) -> debe descartarse
      controlled.queue[0].complete([reqWithPlan]);
      await firstLoad;
      expect(ctrl.students.map((s) => s.requestId), hasLength(2));
      ctrl.dispose();
    });
  });
}
