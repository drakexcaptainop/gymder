import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/infrastructure/datasources/mock/mock_coaches_data.dart';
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
  group('M1: objetivos táctiles >=44 y reorden accesible de galería', () {
    testWidgets(
      'quitar foto en onboarding ocupa al menos 44x44',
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
          _wrap(
            deps,
            auth,
            CoachOnboardingPage(
              preferences: prefs,
              pickImage: () async =>
                  const PickedMediaFile(fileName: 'a.jpg', bytes: [1, 2, 3]),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Completar pasos 1–4 y subir 1 foto en paso 5
        await tester.enterText(find.byType(TextField).at(0), 'Valeria Ríos');
        await tester.enterText(find.byType(TextField).at(1), 'Cochabamba');
        await tester.enterText(find.byType(TextField).at(2), '7');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Fuerza'));
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Coach de fuerza.');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel('Subir foto 1'));
        await tester.pumpAndSettle();

        final removeBtn = find.byTooltip('Quitar foto 1');
        expect(removeBtn, findsOneWidget);
        final size = tester.getSize(removeBtn);
        expect(size.width, greaterThanOrEqualTo(AppSpacing.minTouch));
        expect(size.height, greaterThanOrEqualTo(AppSpacing.minTouch));
      },
    );

    testWidgets(
      'galería en Mi perfil ofrece agarre >=44 y permite intercambiar posiciones intermedias',
      (tester) async {
        final auth = MockAuthRepository(latency: Duration.zero);
        addTearDown(auth.dispose);
        await auth.signInWithEmail(
          email: 'coach.carlos@correo.com',
          password: 'Password123',
        );
        final deps = AppDependencies.forTesting();
        final gallery4 = [
          'local://media/p1.jpg',
          'local://media/p2.jpg',
          'local://media/p3.jpg',
          'local://media/p4.jpg',
        ];
        await tester.runAsync(() async {
          final initialProfile = await deps.getCoachProfile(kMockCoachId);
          expect(initialProfile, isNotNull);
          await deps.updateCoachProfile(
            initialProfile!.copyWith(gallery: gallery4),
          );
        });

        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_wrap(deps, auth, const CoachProfileTab()));
        await tester.pumpAndSettle();

        final handle = tester.ensureSemantics();

        await tester.scrollUntilVisible(
          find.byTooltip('Bajar foto 2 a posición 3'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        final dragHandle = find.bySemanticsLabel(
          'Arrastrar foto 2 de 4 para reordenar',
        );
        expect(dragHandle, findsOneWidget);
        final dragSize = tester.getSize(dragHandle);
        expect(dragSize.width, greaterThanOrEqualTo(AppSpacing.minTouch));
        expect(dragSize.height, greaterThanOrEqualTo(AppSpacing.minTouch));
        handle.dispose();

        // Bajar foto 2 a posición 3 (intercambia índices 1 y 2)
        final moveDown2 = find.byTooltip('Bajar foto 2 a posición 3');
        await tester.ensureVisible(moveDown2);
        await tester.pumpAndSettle();
        final btnSize = tester.getSize(moveDown2);
        expect(btnSize.width, greaterThanOrEqualTo(AppSpacing.minTouch));
        expect(btnSize.height, greaterThanOrEqualTo(AppSpacing.minTouch));

        await tester.tap(moveDown2);
        await tester.pumpAndSettle();

        final updated = await tester.runAsync(
          () => deps.getCoachProfile(kMockCoachId),
        );
        expect(updated!.gallery, [
          'local://media/p1.jpg',
          'local://media/p3.jpg',
          'local://media/p2.jpg',
          'local://media/p4.jpg',
        ]);
      },
    );
  });
}
