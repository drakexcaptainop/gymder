import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/app/its_gymtastic_app.dart';
import 'package:gymder/app/session_controller.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/domain/services/consent_service.dart';
import 'package:gymder/domain/services/push_notification_service.dart';
import 'package:gymder/features/student/coach/student_coach_detail.dart';
import 'package:gymder/features/student/coach/student_plan_detail.dart';
import 'package:gymder/features/student/profile/student_consent.dart';
import 'package:gymder/features/student/profile/student_profile_form.dart';
import 'package:gymder/features/student/profile/student_profile_page.dart';
import 'package:gymder/features/student/student_match_page.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('las pantallas de estudiante toleran una sesión cerrada', (
    tester,
  ) async {
    final auth = MockAuthRepository(latency: Duration.zero);
    final session = SessionController(auth);
    addTearDown(auth.dispose);
    addTearDown(session.dispose);
    await session.restore();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(
          home: Column(
            children: [
              StudentCoachDetailPage(coachId: 'coach'),
              StudentPlanDetailPage(planId: 'plan'),
              StudentMatchPage(coachId: 'coach'),
              StudentProfileForm(),
              StudentConsentPage(),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(Scaffold), findsNothing);
  });

  testWidgets('guardar la preferencia solicita ATT y conserva el rechazo', (
    tester,
  ) async {
    final auth = MockAuthRepository(latency: Duration.zero);
    final deps = AppDependencies.forTesting();
    final tracking = _DeniedTracking();
    addTearDown(auth.dispose);
    await _signIn(auth, email: 'tracking@example.org');
    await deps.preferences.setBool(PrefKeys.swipeTutorialSeen, true);
    await tester.pumpWidget(
      ItsGymtasticApp(
        authRepository: auth,
        dependencies: deps,
        trackingTransparency: tracking,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publicidad personalizada'));
    await tester.pump();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    final userId = (await auth.currentUser)!.id;
    final consent = await deps.consentService.getConsent(userId);
    expect(tracking.requests, 1);
    expect(consent.policyVersion, studentConsentPolicyVersion);
    expect(consent.personalizedAdsAccepted, isTrue);
    expect(consent.trackingStatus, TrackingAuthorizationStatus.denied);
    expect(consent.canServePersonalizedAds, isFalse);
    expect(find.text('Verás publicidad sin personalizar.'), findsOneWidget);
  });

  testWidgets('Privacidad permite desbloquear un coach', (tester) async {
    final auth = MockAuthRepository(latency: Duration.zero);
    final deps = AppDependencies.forTesting();
    addTearDown(auth.dispose);
    await _signIn(auth, email: 'moderacion@example.org');
    final user = (await auth.currentUser)!;
    final coaches = await tester.runAsync(deps.getDiscoveryCoaches.call);
    final coach = coaches!.first;
    await deps.blockUser(blockerId: user.id, blockedUserId: coach.profileId);
    await deps.preferences.setBool(PrefKeys.swipeTutorialSeen, true);
    await tester.pumpWidget(
      ItsGymtasticApp(authRepository: auth, dependencies: deps),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    final privacy = find.text('Privacidad');
    await tester.ensureVisible(privacy);
    await tester.tap(privacy);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usuarios bloqueados'));
    await tester.pumpAndSettle();
    expect(find.text(coach.name), findsOneWidget);
    await tester.tap(find.text('Desbloquear'));
    await tester.pumpAndSettle();
    expect(find.text('No tienes usuarios bloqueados'), findsOneWidget);
    expect(await deps.getBlockedUsers(user.id), isEmpty);
  });

  test(
    'ajustes registran y revocan el token y limpian las preferencias al eliminar',
    () async {
      final auth = MockAuthRepository(latency: Duration.zero);
      final deps = AppDependencies.forTesting();
      addTearDown(auth.dispose);
      await _signIn(auth, email: 'push@example.org');
      final user = (await auth.currentUser)!;
      final prefs = deps.preferences;
      final controller = StudentSettingsController(
        user.id,
        deps,
        prefs,
        auth,
        pushTokens: _PushToken(),
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.setNotifications(true);
      final push = deps.pushNotificationService;
      expect(await push.getRegisteredToken(user.id), 'test-token');
      await controller.setNotifications(false);
      expect(await push.getRegisteredToken(user.id), isNull);
      await controller.setNotifications(true);
      await controller.setPrivacy('coaches');
      await prefs.setString(studentConsentKey(user.id), '10');
      await deps.consentService.updateConsent(
        userId: user.id,
        policyVersion: studentConsentPolicyVersion,
        dataProcessingAccepted: true,
      );
      await controller.deleteAccount();
      expect(await auth.currentUser, isNull);
      expect(await prefs.getString(studentConsentKey(user.id)), isNull);
      final consent = await deps.consentService.getConsent(user.id);
      expect(consent.dataProcessingAccepted, isFalse);
      expect(consent.policyVersion, isEmpty);
      expect(
        await prefs.getString('${PrefKeys.messagePrivacy}_${user.id}'),
        isNull,
      );
      expect(
        await prefs.getBool(
          '${PrefKeys.notificationsEnabled}_${user.id}',
          defaultValue: false,
        ),
        isFalse,
      );
      expect(await push.getRegisteredToken(user.id), isNull);
    },
  );

  test(
    'una carga anterior de ajustes no sobrescribe la más reciente',
    () async {
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);
      final prefs = _DelayedPreferences();
      final deps = AppDependencies.forTesting(preferences: prefs);
      final controller = StudentSettingsController(
        'student',
        deps,
        prefs,
        auth,
      );
      addTearDown(controller.dispose);
      final first = controller.load();
      final second = controller.load();
      prefs.reads.last.complete(false);
      await second;
      expect(controller.notifications, isFalse);
      prefs.reads.first.complete(true);
      await first;
      expect(controller.notifications, isFalse);
    },
  );

  test(
    'quitar un favorito cancela el interés pendiente y conserva los matches',
    () async {
      final deps = AppDependencies.forTesting();
      const studentId = 'student-favorite';
      final coaches = await deps.getDiscoveryCoaches();
      final [first, second] = coaches.take(2).toList();
      for (final coach in [first, second]) {
        await deps.recordSwipe(
          studentId: studentId,
          coachId: coach.id,
          sessionId: 'favorites',
          type: SwipeType.favorite,
        );
      }
      final requests = await deps.getMyContactRequests(studentId);
      await deps.resolveContactRequest(
        requestId: requests
            .firstWhere((request) => request.coachId == second.id)
            .id,
        coachId: second.id,
        status: ContactRequestStatus.accepted,
      );
      for (final coach in [first, second]) {
        await deps.removeFavorite(studentId: studentId, coachId: coach.id);
        expect(
          await deps.isFavorite(studentId: studentId, coachId: coach.id),
          isFalse,
        );
      }
      final statuses = {
        for (final request in await deps.getMyContactRequests(studentId))
          request.coachId: request.status,
      };
      expect(statuses[first.id], ContactRequestStatus.cancelled);
      expect(statuses[second.id], ContactRequestStatus.accepted);
    },
  );
}

Future<void> _signIn(MockAuthRepository auth, {required String email}) async {
  await auth.signUp(
    role: UserRole.student,
    name: 'María Vega',
    email: email,
    password: 'Password123!',
  );
  await auth.verifyEmailCode(email: email, code: '123456');
  await auth.markOnboardingCompleted();
}

class _DeniedTracking implements TrackingTransparencyService {
  int requests = 0;

  @override
  Future<TrackingAuthorizationStatus> authorizationStatus({
    bool requestIfUndetermined = false,
  }) async {
    if (requestIfUndetermined) requests++;
    return TrackingAuthorizationStatus.denied;
  }
}

class _PushToken implements DevicePushTokenSource {
  @override
  Future<DevicePushToken> currentToken() async =>
      (token: 'test-token', platform: PushPlatform.ios);
}

class _DelayedPreferences extends InMemoryAppPreferences {
  final reads = <Completer<bool>>[];

  @override
  Future<bool> getBool(String key, {bool defaultValue = false}) {
    final read = Completer<bool>();
    reads.add(read);
    return read.future;
  }
}
