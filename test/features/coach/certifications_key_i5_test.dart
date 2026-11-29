import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('I5: quitar la primera certificación conserva el texto visible de la segunda', (tester) async {
    final prefs = InMemoryAppPreferences();
    final deps = AppDependencies.forTesting(preferences: prefs);
    final auth = MockAuthRepository(latency: Duration.zero);
    addTearDown(auth.dispose);

    await auth.signUp(
      role: UserRole.coach,
      name: 'Valeria Ríos',
      email: 'valeria.i5@coach.com',
      password: 'Password123',
    );
    await auth.verifyEmailCode(email: 'valeria.i5@coach.com', code: '123456');
    final user = (await auth.currentUser)!;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDependencies>.value(value: deps),
          Provider<AuthRepository>.value(value: auth),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: CoachOnboardingPage(profileId: user.id, preferences: prefs),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Ir a paso 3 (Bio y credenciales)
    await tester.enterText(find.byType(TextField).at(0), 'Valeria Ríos');
    await tester.enterText(find.byType(TextField).at(1), 'La Paz');
    await tester.enterText(find.byType(TextField).at(2), '6');
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fuerza'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    // Agregar segunda certificación
    await tester.scrollUntilVisible(
      find.text('Agregar certificación'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Agregar certificación'));
    await tester.pumpAndSettle();

    final nameFields = find.widgetWithText(
      TextFormField,
      'Nombre de la certificación',
    );
    expect(nameFields, findsNWidgets(2));

    await tester.enterText(nameFields.at(0), 'Certificación A');
    await tester.enterText(nameFields.at(1), 'Certificación B');
    await tester.pumpAndSettle();

    // Quitar la primera certificación (A)
    await tester.tap(find.byTooltip('Eliminar certificación').first);
    await tester.pumpAndSettle();

    // Debe mostrarse únicamente Certificación B, nunca A
    expect(find.text('Certificación A'), findsNothing);
    expect(find.text('Certificación B'), findsOneWidget);

    // Editar la certificación restante actualiza B correctamente
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Certificación B'),
      'Certificación B Editada',
    );
    await tester.pumpAndSettle();
    expect(find.text('Certificación B Editada'), findsOneWidget);
  });
}
