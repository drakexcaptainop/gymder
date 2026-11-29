import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

import '../../support/fixtures.dart';

void main() {
  testWidgets(
    'I8: cerrar la hoja de verificación con picker pendiente no lanza setState after dispose',
    (tester) async {
      final deps = AppDependencies.forTesting();
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      final completers = <Completer<PickedMediaFile?>>[];
      Future<PickedMediaFile?> pendingPicker() {
        final c = Completer<PickedMediaFile?>();
        completers.add(c);
        return c.future;
      }

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AppDependencies>.value(value: deps),
            Provider<AuthRepository>.value(value: auth),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: CoachProfileTab(
              coachId: diegoCoach,
              coachProfileId: '10000000-0000-4000-8000-000000000004',
              pickImage: pendingPicker,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Subir documentos'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Subir documentos'));
      await tester.pumpAndSettle();

      // Tocar identidad -> deja picker pendiente y deshabilita el otro botón
      await tester.tap(find.text('Subir documento de identidad'));
      await tester.pump();
      expect(completers, hasLength(1));

      // Cerrar la hoja mientras el picker sigue pendiente
      Navigator.of(tester.element(find.text('Verificación de coach'))).pop();
      await tester.pumpAndSettle();

      // Resolver el picker después de cerrada la hoja: no debe lanzar excepción
      completers.first.complete(
        const PickedMediaFile(fileName: 'ci.jpg', bytes: [1, 2, 3]),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
