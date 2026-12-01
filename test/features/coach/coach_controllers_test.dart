import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/coach/coach_use_cases.dart';
import 'package:gymder/application/coach_dashboard/coach_dashboard_use_cases.dart';
import 'package:gymder/application/coach_profile/coach_profile_use_cases.dart';
import 'package:gymder/application/contact/contact_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/application/plans/plan_use_cases.dart';
import 'package:gymder/application/reviews/review_use_cases.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/coach_dashboard.dart';
import 'package:gymder/domain/models/plan.dart';
import 'package:gymder/domain/services/analytics_service.dart';
import 'package:gymder/features/coach/controllers/coach_dashboard_controller.dart';
import 'package:gymder/features/coach/controllers/coach_interested_controller.dart';
import 'package:gymder/features/coach/controllers/coach_profile_controller.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/infrastructure/services/mock_push_notification_service.dart';

import '../../support/fixtures.dart';

class _OfflinePushService extends MockPushNotificationService {
  @override
  Future<String?> getRegisteredToken(String userId) async =>
      throw Exception('sin red');
}

void main() {
  late Fixture f;
  late InMemoryAppPreferences prefs;
  late MockAuthRepository auth;

  setUp(() async {
    f = Fixture();
    prefs = InMemoryAppPreferences();
    auth = MockAuthRepository(latency: Duration.zero);
    await auth.signInWithEmail(
      email: 'coach.carlos@correo.com',
      password: 'Password123',
    );
  });

  tearDown(() => auth.dispose());

  group('CoachDashboardController', () {
    CoachDashboardController buildDashboard() => CoachDashboardController(
      coachId: carlosCoach,
      getCoachProfile: GetCoachProfile(f.coachProfiles),
      setCoachVisibility: SetCoachVisibility(f.coachProfiles),
      setCoachPaused: SetCoachPaused(f.coachProfiles),
      getMetrics: GetCoachDashboardMetrics(f.coachAnalytics),
      getInterestedStudents: GetInterestedStudents(
        contactRequests: f.contacts,
        coaches: f.coaches,
        studentProfiles: f.studentProfiles,
        moderation: f.moderation,
        distanceLookup: f.distanceLookup,
      ),
      resolveContactRequest: ResolveContactRequest(f.contacts),
      findConversation: FindConversationBetween(f.chat),
      analytics: f.analytics,
    );

    test('carga métricas por 7, 30 y 90 días y los 3 últimos interesados', () async {
      final ctrl = buildDashboard();
      await ctrl.load();

      expect(ctrl.isLoading, isFalse);
      expect(ctrl.firstName, 'Carlos');
      expect(ctrl.metrics?.range, DashboardRange.days7);
      expect(ctrl.metrics?.dailyInterest, hasLength(7));
      expect(ctrl.recentInterested, hasLength(3));

      await ctrl.setRange(DashboardRange.days30);
      expect(ctrl.metrics?.range, DashboardRange.days30);
      expect(ctrl.metrics?.dailyInterest, hasLength(30));

      await ctrl.setRange(DashboardRange.days90);
      expect(ctrl.metrics?.range, DashboardRange.days90);
      expect(ctrl.metrics?.dailyInterest, hasLength(90));
      ctrl.dispose();
    });

    test('permite ocultar y volver a mostrar el perfil en el feed', () async {
      final ctrl = buildDashboard();
      await ctrl.load();

      expect(ctrl.profile?.isLiveInFeed, isTrue);
      await ctrl.toggleVisibility(false);
      expect(ctrl.profile?.visible, isFalse);
      expect(ctrl.profile?.isLiveInFeed, isFalse);

      await ctrl.toggleVisibility(true);
      expect(ctrl.profile?.isLiveInFeed, isTrue);
      ctrl.dispose();
    });
  });

  group('CoachInterestedController', () {
    CoachInterestedController buildInterested() => CoachInterestedController(
      coachId: carlosCoach,
      coachProfileId: carlosProfile,
      getInterestedStudents: GetInterestedStudents(
        contactRequests: f.contacts,
        coaches: f.coaches,
        studentProfiles: f.studentProfiles,
        moderation: f.moderation,
        distanceLookup: f.distanceLookup,
      ),
      getAllCoachPlans: GetAllCoachPlans(f.plans),
      resolveContactRequest: ResolveContactRequest(f.contacts),
      findConversation: FindConversationBetween(f.chat),
      reportContent: ReportContent(f.moderation),
      blockUser: BlockUser(f.moderation),
      analytics: f.analytics,
    );

    test('ordena por compatibilidad y filtra por objetivo y plan', () async {
      final ctrl = buildInterested();
      await ctrl.load();

      expect(ctrl.students.length, 8);
      final scores = ctrl.students.map((student) => student.compatibilityScore).toList();
      expect(scores, orderedEquals([...scores]..sort((a, b) => b.compareTo(a))));

      await ctrl.setGoalFilter('Fuerza');
      expect(ctrl.students, isNotEmpty);
      expect(
        ctrl.students.every((s) => s.goal == 'Fuerza' || s.studentName == 'Martín Gutiérrez'),
        isTrue,
      );

      await ctrl.clearFilters();
      await ctrl.setPlanFilter(
        planId: '30000000-0000-4000-8000-000000000002',
      );
      expect(ctrl.students, hasLength(1));
      expect(ctrl.students.single.inquiredPlanTitle, 'Plus');
      ctrl.dispose();
    });

    test('aceptar crea match/chat y rechazar ("Ahora no") oculta al estudiante', () async {
      final ctrl = buildInterested();
      await ctrl.load();

      final first = ctrl.students.first;
      final convId = await ctrl.accept(first);
      expect(convId, isNotNull);
      expect(ctrl.students.any((s) => s.requestId == first.requestId), isFalse);

      final second = ctrl.students.first;
      await ctrl.decline(second);
      expect(ctrl.students.any((s) => s.requestId == second.requestId), isFalse);

      final events = await f.analytics.getTrackedEvents();
      expect(
        events.any((e) => e.name == AnalyticsEventName.matchCreated),
        isTrue,
      );
      ctrl.dispose();
    });
  });

  group('CoachProfileController', () {
    CoachProfileController buildProfile({
      MockPushNotificationService? push,
    }) => CoachProfileController(
      coachId: carlosCoach,
      coachProfileId: carlosProfile,
      getCoachProfile: GetCoachProfile(f.coachProfiles),
      updateCoachProfile: UpdateCoachProfile(f.coachProfiles),
      reorderCoachGallery: ReorderCoachGallery(f.coachProfiles),
      setCoachPaused: SetCoachPaused(f.coachProfiles),
      setCoachVisibility: SetCoachVisibility(f.coachProfiles),
      submitCoachVerification: SubmitCoachVerification(f.coachProfiles),
      getCoachDetail: GetCoachDetail(f.coaches),
      getAllCoachPlans: GetAllCoachPlans(f.plans),
      createCoachPlan: CreateCoachPlan(f.plans),
      updateCoachPlan: UpdateCoachPlan(f.plans),
      setPlanActive: SetPlanActive(f.plans),
      setPopularPlan: SetPopularPlan(f.plans),
      reorderCoachPlans: ReorderCoachPlans(f.plans),
      deleteCoachPlan: DeleteCoachPlan(f.plans),
      getCoachReviews: GetCoachReviews(f.reviews),
      replyToReview: ReplyToReview(f.reviews),
      mediaStorage: f.mediaStorage,
      pushService: push ?? f.push,
      analyticsService: f.analytics,
      authRepository: auth,
      preferences: prefs,
    );

    test('un fallo al desactivar notificaciones no parece un éxito', () async {
      final ctrl = buildProfile(push: _OfflinePushService());

      final error = await ctrl.setNotificationsEnabled(false);

      expect(error, isNotNull);
      expect(ctrl.notificationsEnabled, isTrue);
      ctrl.dispose();
    });

    test('respeta tope de 5 planes activos y un único plan Más popular', () async {
      final ctrl = buildProfile();
      await ctrl.load();

      // Carlos inicia con 3 planes activos (Start, Plus [popular], Pro)
      expect(ctrl.activePlansCount, 3);
      expect(ctrl.plans.where((p) => p.isPopular), hasLength(1));

      // Crear plan 4 y 5 activos
      expect(
        await ctrl.savePlan(
          const Plan(
            id: '',
            coachId: carlosCoach,
            title: 'Plan 4',
            price: 300,
            currencyCode: 'BOB',
            isActive: true,
          ),
          isNew: true,
        ),
        isNull,
      );
      expect(
        await ctrl.savePlan(
          const Plan(
            id: '',
            coachId: carlosCoach,
            title: 'Plan 5',
            price: 350,
            currencyCode: 'BOB',
            isActive: true,
          ),
          isNew: true,
        ),
        isNull,
      );
      expect(ctrl.activePlansCount, 5);
      expect(ctrl.hasReachedActivePlansLimit, isTrue);

      // Intentar crear un 6to plan activo debe fallar con mensaje claro
      final limitErr = await ctrl.savePlan(
        const Plan(
          id: '',
          coachId: carlosCoach,
          title: 'Plan 6',
          price: 400,
          currencyCode: 'BOB',
          isActive: true,
        ),
        isNew: true,
      );
      expect(limitErr, isNotNull);
      expect(ctrl.activePlansCount, 5);

      // Marcar otro plan como Más popular desmarca el anterior
      final firstPlanId = ctrl.plans.first.id;
      expect(await ctrl.setPopularPlan(firstPlanId), isNull);
      final populars = ctrl.plans.where((p) => p.isPopular).toList();
      expect(populars, hasLength(1));
      expect(populars.single.id, firstPlanId);
      ctrl.dispose();
    });

    test('reordena galería (primera = portada), responde reseñas y envía verificación', () async {
      final ctrl = buildProfile();
      await ctrl.load();

      final secondPhoto = ctrl.profile!.gallery[1];
      expect(await ctrl.reorderGallery(1, 0), isNull);
      expect(ctrl.profile!.gallery.first, secondPhoto);
      expect(ctrl.profile!.coverPhotoUrl, secondPhoto);

      final review = ctrl.reviews.first;
      expect(
        await ctrl.replyToReview(
          reviewId: review.id,
          reply: '¡Gracias por entrenar conmigo!',
        ),
        isNull,
      );
      expect(ctrl.reviews.first.coachReply, '¡Gracias por entrenar conmigo!');

      expect(
        await ctrl.submitVerification(
          idDocument: const PickedMediaFile(fileName: 'ci.pdf', bytes: [1, 2]),
          certificationDocument: const PickedMediaFile(
            fileName: 'cert.pdf',
            bytes: [3, 4],
          ),
        ),
        isNull,
      );
      expect(ctrl.profile!.verificationStatus, VerificationStatus.inReview);
      ctrl.dispose();
    });

    test('eliminar cuenta llama a AuthRepository.deleteAccount y registra evento', () async {
      final ctrl = buildProfile();
      await ctrl.load();

      expect(await ctrl.deleteAccount(), isNull);
      expect(await auth.currentUser, isNull);
      final events = await f.analytics.getTrackedEvents();
      expect(
        events.any((e) => e.name == AnalyticsEventName.accountDeleted),
        isTrue,
      );
      ctrl.dispose();
    });
  });
}
