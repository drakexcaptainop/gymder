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

Widget _wrap(AppDependencies deps, AuthRepository auth, Widget child) {
  return MultiProvider(
    providers: [
      Provider<AppDependencies>.value(value: deps),
      Provider<AuthRepository>.value(value: auth),
    ],
    child: MaterialApp(theme: buildAppTheme(), home: child),
  );
}

void main() {
  group('C1: aislamiento de identidad por cuenta de coach', () {
    test('ensureCoachProfile provisiona fichas independientes sin sobrescribir a Carlos', () async {
      final deps = AppDependencies.forTesting();

      final coachIdA = await deps.ensureCoachProfile(
        profileId: 'profile-coach-a',
        displayName: 'Sofía Paredes',
        city: 'La Paz',
      );
      final coachIdB = await deps.ensureCoachProfile(
        profileId: 'profile-coach-b',
        displayName: 'Diego Morales',
        city: 'Santa Cruz',
      );

      expect(coachIdA, isNot(equals(carlosCoach)));
      expect(coachIdB, isNot(equals(carlosCoach)));
      expect(coachIdA, isNot(equals(coachIdB)));
      expect(await deps.getCoachIdForProfile('profile-coach-a'), coachIdA);
      expect(await deps.getCoachIdForProfile('profile-coach-b'), coachIdB);
      // Idempotente
      expect(
        await deps.ensureCoachProfile(
          profileId: 'profile-coach-a',
          displayName: 'Otro Nombre',
        ),
        coachIdA,
      );

      final carlos = await deps.getCoachProfile(carlosCoach);
      expect(carlos?.publicName, 'Carlos Mendoza');
      expect(await deps.getAllCoachPlans(coachIdA), isEmpty);
      expect(await deps.getQuickReplyTemplates(coachIdA), isEmpty);
      expect(await deps.getConversationSummaries('profile-coach-a'), isEmpty);
    });

    testWidgets('CoachOnboardingPage, Panel, Interesados, Mi perfil y Mensajes usan la identidad recibida', (tester) async {
      final prefs = InMemoryAppPreferences();
      final deps = AppDependencies.forTesting(preferences: prefs);
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      await auth.signUp(
        role: UserRole.coach,
        name: 'Sofía Paredes',
        email: 'sofia@coach.com',
        password: 'Password123',
      );
      await auth.verifyEmailCode(email: 'sofia@coach.com', code: '123456');
      final user = (await auth.currentUser)!;

      // 1) Onboarding con profileId propio (sin coachId explícito -> provisiona el suyo)
      await tester.pumpWidget(
        _wrap(
          deps,
          auth,
          CoachOnboardingPage(
            profileId: user.id,
            displayName: user.name,
            preferences: prefs,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Sofía Paredes');
      await tester.enterText(find.byType(TextField).at(1), 'Tarija');
      await tester.enterText(find.byType(TextField).at(2), '4');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fuerza'));
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Entreno fuerza funcional.');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terminar después'));
      await tester.pumpAndSettle();

      final sofiaCoachId = await tester.runAsync(
        () => deps.getCoachIdForProfile(user.id),
      );
      expect(sofiaCoachId, isNotNull);
      expect(sofiaCoachId, isNot(carlosCoach));
      final carlosProfileAfter = await tester.runAsync(
        () => deps.getCoachProfile(carlosCoach),
      );
      expect(carlosProfileAfter?.publicName, 'Carlos Mendoza');
      final sofiaProfile = await tester.runAsync(
        () => deps.getCoachProfile(sofiaCoachId!),
      );
      expect(sofiaProfile?.publicName, 'Sofía Paredes');

      // 2) Panel usa a Sofía, no a Carlos
      await tester.pumpWidget(
        _wrap(
          deps,
          auth,
          CoachDashboardTab(
            coachId: sofiaCoachId,
            coachProfileId: user.id,
            preferences: prefs,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hola, Sofía'), findsOneWidget);
      expect(find.text('Hola, Carlos'), findsNothing);

      // 3) Interesados de Sofía está vacío (no muestra los 8 de Carlos)
      await tester.pumpWidget(
        _wrap(
          deps,
          auth,
          CoachInterestedTab(
            coachId: sofiaCoachId,
            coachProfileId: user.id,
            preferences: prefs,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aún no recibiste favoritos'), findsOneWidget);

      // 4) Mensajes de Sofía está vacío (no muestra el chat de Carlos con Jorge)
      await tester.pumpWidget(
        _wrap(
          deps,
          auth,
          MessagesTab(
            role: UserRole.coach,
            profileId: user.id,
            coachId: sofiaCoachId,
            preferences: prefs,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sin conversaciones'), findsOneWidget);
      expect(find.text('Jorge Barahona'), findsNothing);

      // 5) Mi perfil carga a Sofía y 0/5 planes activos (no los 3 de Carlos)
      await tester.pumpWidget(
        _wrap(
          deps,
          auth,
          CoachProfileTab(
            coachId: sofiaCoachId,
            coachProfileId: user.id,
            preferences: prefs,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sofía Paredes'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('0/5 activos'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('0/5 activos'), findsOneWidget);
    });
  });
}
