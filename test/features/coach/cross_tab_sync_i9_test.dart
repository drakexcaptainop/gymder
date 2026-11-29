import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/features/messages/messages.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

import '../../support/fixtures.dart';

void main() {
  group('I9: sincronización entre pestañas y recarga en bandeja vacía', () {
    test('guardar bio en Mi perfil no revierte visibilidad cambiada desde Panel', () async {
      final deps = AppDependencies.forTesting();
      final prefs = InMemoryAppPreferences();
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      final profileCtrl = CoachProfileController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getCoachProfile: deps.getCoachProfile,
        updateCoachProfile: deps.updateCoachProfile,
        reorderCoachGallery: deps.reorderCoachGallery,
        setCoachPaused: deps.setCoachPaused,
        setCoachVisibility: deps.setCoachVisibility,
        submitCoachVerification: deps.submitCoachVerification,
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
        analyticsService: deps.analyticsService,
        authRepository: auth,
        preferences: prefs,
        onProfileChanged: deps.coachProfileRepository.onProfileChanged,
      );

      final dashboardCtrl = CoachDashboardController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getCoachProfile: deps.getCoachProfile,
        setCoachVisibility: deps.setCoachVisibility,
        setCoachPaused: deps.setCoachPaused,
        getMetrics: deps.getCoachDashboardMetrics,
        getInterestedStudents: deps.getInterestedStudents,
        resolveContactRequest: deps.resolveContactRequest,
        findConversation: deps.findConversationBetween,
        analytics: deps.analyticsService,
        preferences: prefs,
        onProfileChanged: deps.coachProfileRepository.onProfileChanged,
      );

      await Future.wait([profileCtrl.load(), dashboardCtrl.load()]);
      expect(profileCtrl.profile?.visible, isTrue);

      // Ocultar desde Panel
      expect(await dashboardCtrl.toggleVisibility(false), isTrue);

      // Editar bio desde Mi perfil (sin recargar manualmente)
      final err = await profileCtrl.savePublicData(
        publicName: 'Carlos Mendoza',
        bio: 'Bio actualizada sin revertir visibilidad.',
        city: 'La Paz',
        experienceYears: 8,
        languages: const ['Español'],
      );
      expect(err, isNull);

      final persisted = await deps.getCoachProfile(carlosCoach);
      expect(persisted?.bio, 'Bio actualizada sin revertir visibilidad.');
      expect(persisted?.visible, isFalse);

      profileCtrl.dispose();
      dashboardCtrl.dispose();
    });

    test('aceptar un interesado actualiza automáticamente la bandeja de Mensajes', () async {
      final deps = AppDependencies.forTesting();

      final inboxCtrl = MessagesListController(
        getSummaries: deps.getConversationSummaries,
        getBlockedUsers: deps.getBlockedUsers,
        getMutuallyBlockedUsers: deps.getMutuallyBlockedUsers,
        onBlocksChanged: deps.moderationService.onBlocksChanged,
        onConversationsChanged: deps.chatRepository.onConversationsChanged,
        profileId: carlosProfile,
      );
      final interestedCtrl = CoachInterestedController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getInterestedStudents: deps.getInterestedStudents,
        getAllCoachPlans: deps.getAllCoachPlans,
        resolveContactRequest: deps.resolveContactRequest,
        findConversation: deps.findConversationBetween,
        reportContent: deps.reportContent,
        blockUser: deps.blockUser,
        analytics: deps.analyticsService,
      );

      await Future.wait([inboxCtrl.load(), interestedCtrl.load()]);
      expect(inboxCtrl.summaries, hasLength(1));

      final student = interestedCtrl.students.first;
      final convId = await interestedCtrl.accept(student);
      expect(convId, isNotNull);

      // Espera a que termine la recarga automática disparada por onConversationsChanged.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(inboxCtrl.summaries, hasLength(2));
      expect(
        inboxCtrl.summaries.any((s) => s.conversationId == convId),
        isTrue,
      );

      inboxCtrl.dispose();
      interestedCtrl.dispose();
    });

    testWidgets('MessagesTab vacío mantiene RefreshIndicator y botón Actualizar', (tester) async {
      final deps = AppDependencies.forTesting();
      await tester.pumpWidget(
        Provider<AppDependencies>.value(
          value: deps,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const MessagesTab(
              role: UserRole.student,
              profileId: laura,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RefreshIndicator), findsOneWidget);
      expect(find.text('Actualizar'), findsOneWidget);
      await tester.tap(find.text('Actualizar'));
      await tester.pumpAndSettle();
      expect(find.text('Cuando haya match podrás escribir aquí'), findsOneWidget);
    });
  });
}
