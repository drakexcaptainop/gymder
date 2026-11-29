import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/services/analytics_service.dart';
import 'package:gymder/features/coach/controllers/coach_profile_controller.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';

import '../../support/fixtures.dart';

class _FailingAnalyticsService implements AnalyticsService {
  @override
  Future<void> track({
    required AnalyticsEventName name,
    String? userId,
    Map<String, Object?> properties = const {},
  }) async {
    throw StateError('Analítica caída');
  }

  @override
  Future<List<AnalyticsEvent>> getTrackedEvents() async => const [];
}

void main() {
  group('I2: eliminar cuenta retira ficha pública, planes, plantillas y chats', () {
    test('deleteAccount limpia catálogo, planes, solicitudes, chats y tolera caída de analítica', () async {
      final deps = AppDependencies.forTesting();
      final prefs = InMemoryAppPreferences();
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      await auth.signInWithEmail(
        email: 'coach.carlos@correo.com',
        password: 'Password123',
      );

      final ctrl = CoachProfileController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getCoachProfile: deps.getCoachProfile,
        updateCoachProfile: deps.updateCoachProfile,
        reorderCoachGallery: deps.reorderCoachGallery,
        setCoachPaused: deps.setCoachPaused,
        setCoachVisibility: deps.setCoachVisibility,
        submitCoachVerification: deps.submitCoachVerification,
        deleteCoachAccountData: deps.deleteCoachAccountData,
        getCoachDetail: deps.getCoachDetail,
        getAllCoachPlans: deps.getAllCoachPlans,
        createCoachPlan: deps.createCoachPlan,
        updateCoachPlan: deps.updateCoachPlan,
        setPlanActive: deps.setPlanActive,
        setPopularPlan: deps.setPopularPlan,
        reorderCoachPlans: deps.reorderCoachPlans,
        deleteCoachPlan: deps.deleteCoachPlan,
        getCoachReviews: deps.getCoachReviews,
        replyToReview: deps.replyToReview,
        mediaStorage: deps.mediaStorage,
        pushService: deps.pushNotificationService,
        analyticsService: _FailingAnalyticsService(),
        authRepository: auth,
        preferences: prefs,
      );
      await ctrl.load();

      expect(await deps.getCoachDetail(carlosCoach), isNotNull);
      expect(await deps.getCoachPlans(carlosCoach), isNotEmpty);
      expect(await deps.getConversationSummaries(jorge), isNotEmpty);

      // Eliminar cuenta debe triunfar aunque analítica falle
      final err = await ctrl.deleteAccount();
      expect(err, isNull);
      expect(await auth.currentUser, isNull);
      expect(ctrl.profile, isNull);
      expect(ctrl.plans, isEmpty);

      // Perfil público, discovery, planes, plantillas, solicitudes y conversaciones retirados
      expect(await deps.getCoachProfile(carlosCoach), isNull);
      expect(await deps.getCoachDetail(carlosCoach), isNull);
      final discovery = await deps.getDiscoveryCoaches();
      expect(discovery.any((c) => c.id == carlosCoach), isFalse);
      expect(await deps.getCoachPlans(carlosCoach), isEmpty);
      expect(await deps.getAllCoachPlans(carlosCoach), isEmpty);
      expect(await deps.getQuickReplyTemplates(carlosCoach), isEmpty);
      expect(await deps.getCoachContactRequests(carlosCoach), isEmpty);
      expect(await deps.getConversationSummaries(jorge), isEmpty);
      expect(await deps.getConversationSummaries(carlosProfile), isEmpty);

      // Idempotencia: repetir la limpieza de datos no lanza error
      await deps.deleteCoachAccountData(
        coachId: carlosCoach,
        profileId: carlosProfile,
      );
      ctrl.dispose();
    });
  });
}
