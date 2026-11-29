import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/features/coach/widgets/segmented_selector.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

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
  group('M3: tokens de tema y contador único de bio', () {
    testWidgets(
      'onboarding paso 3 renderiza un solo contador de bio sin duplicarlo',
      (tester) async {
        final auth = MockAuthRepository(latency: Duration.zero);
        addTearDown(auth.dispose);
        await auth.signInWithEmail(
          email: 'coach.carlos@correo.com',
          password: 'Password123',
        );
        final prefs = InMemoryAppPreferences();
        final deps = AppDependencies.forTesting(preferences: prefs);

        await tester.pumpWidget(
          _wrap(deps, auth, CoachOnboardingPage(preferences: prefs)),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).at(0), 'Valeria Ríos');
        await tester.enterText(find.byType(TextField).at(1), 'Cochabamba');
        await tester.enterText(find.byType(TextField).at(2), '7');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Fuerza'));
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        // Solo el contador integrado de TextField (0/300), no un segundo Text manual
        expect(find.text('0/300'), findsOneWidget);
      },
    );

    testWidgets(
      'CoachSegmentedSelector usa el token AppRadii.control',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: CoachSegmentedSelector<int>(
                options: const [
                  (value: 1, label: 'Uno'),
                  (value: 2, label: 'Dos'),
                ],
                selected: 1,
                onSelected: (_) {},
              ),
            ),
          ),
        );

        final btn = tester.widget<TextButton>(find.byType(TextButton).first);
        final shape =
            btn.style?.shape?.resolve(<WidgetState>{})
                as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.circular(AppRadii.control));
      },
    );
  });
}
