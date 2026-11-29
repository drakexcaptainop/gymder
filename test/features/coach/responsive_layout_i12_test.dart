import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

Widget _scaledApp(
  AppDependencies deps,
  AuthRepository auth,
  Widget child,
) {
  return MultiProvider(
    providers: [
      Provider<AppDependencies>.value(value: deps),
      Provider<AuthRepository>.value(value: auth),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.5),
          disableAnimations: true,
        ),
        child: inner!,
      ),
      home: child,
    ),
  );
}

void main() {
  group('I12: sin desbordes a 320 px y 390 px con texto 1.5x', () {
    for (final width in const [320.0, 390.0]) {
      testWidgets('Panel sin overflow a ${width.toInt()}x780 y 1.5x', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final deps = AppDependencies.forTesting();
        final auth = MockAuthRepository(latency: Duration.zero);
        addTearDown(auth.dispose);

        await tester.pumpWidget(
          _scaledApp(deps, auth, const CoachDashboardTab()),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Consultas de planes'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Consultas de planes'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Mi perfil sin overflow a ${width.toInt()}x780 y 1.5x', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final deps = AppDependencies.forTesting();
        final auth = MockAuthRepository(latency: Duration.zero);
        addTearDown(auth.dispose);

        await tester.pumpWidget(
          _scaledApp(deps, auth, const CoachProfileTab()),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        expect(find.text('Mi perfil'), findsOneWidget);
        expect(find.text('Ver como estudiante'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('Ajustes'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Ajustes'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
