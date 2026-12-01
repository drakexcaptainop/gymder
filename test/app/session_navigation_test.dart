import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:go_router/go_router.dart';
import 'package:gymder/app/app_routes.dart';
import 'package:gymder/app/auth/auth_callback_page.dart';
import 'package:gymder/app/auth/welcome_page.dart';
import 'package:gymder/app/coach_shell.dart';
import 'package:gymder/app/its_gymtastic_app.dart';
import 'package:gymder/app/student_shell.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/ui/ui.dart';

void main() {
  late MockAuthRepository auth;
  late InMemoryAppPreferences preferences;

  setUp(() {
    auth = MockAuthRepository(latency: Duration.zero);
    preferences = InMemoryAppPreferences();
  });
  tearDown(() => auth.dispose());

  testWidgets(
    'sin sesión muestra bienvenida, coach abre Panel y estudiante Descubrir',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await preferences.setBool(PrefKeys.swipeTutorialSeen, true);
      await tester.pumpWidget(
        ItsGymtasticApp(authRepository: auth, preferences: preferences),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WelcomePage), findsOneWidget);

      final login = find.widgetWithText(SecondaryButton, 'Iniciar sesión');
      await tester.ensureVisible(login);
      await tester.tap(login);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).at(0),
        'coach.carlos@correo.com',
      );
      await tester.enterText(find.byType(TextField).at(1), 'error');
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Correo o contraseña incorrectos. Inténtalo de nuevo.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).at(1), 'demo');
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.byType(CoachShell), findsOneWidget);
      expect(
        tester.widget<AppBottomNav>(find.byType(AppBottomNav)).currentIndex,
        0,
      );

      final router = GoRouter.of(tester.element(find.byType(CoachShell)));
      router.goNamed(AppRoutes.studentFavorites);
      await tester.pumpAndSettle();
      expect(find.byType(CoachShell), findsOneWidget);
      expect(find.byType(StudentShell), findsNothing);

      await tester.tap(find.text('Mi perfil'));
      await tester.pumpAndSettle();
      expect(find.byType(CoachProfileTab), findsOneWidget);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(WelcomePage), findsOneWidget);
      await auth.signInWithEmail(email: 'jorge@correo.com', password: 'demo');
      await tester.pumpAndSettle();
      expect(find.byType(StudentShell), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      final explore = find.text('Seguir explorando');
      if (explore.evaluate().isNotEmpty) {
        await tester.tap(explore);
        await tester.pumpAndSettle();
      }
      expect(
        tester.widget<AppBottomNav>(find.byType(AppBottomNav)).currentIndex,
        0,
      );

      await tester.tap(find.text('Favoritos'));
      await tester.pumpAndSettle();
      final favorites = find.widgetWithText(AppBar, 'Favoritos');
      final tab = tester.element(favorites);
      await tester.tap(find.text('Mensajes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favoritos'));
      await tester.pumpAndSettle();
      expect(tester.element(favorites), same(tab));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
    },
  );

  testWidgets(
    'el enlace de recuperación conserva los parámetros y permite cambiar la clave',
    (tester) async {
      final recoveryAuth = _CapturingAuth();
      addTearDown(recoveryAuth.dispose);
      const email = 'recuperar@example.org';
      const oldPassword = 'Original123!';
      const newPassword = 'Recuperada123!';
      await recoveryAuth.signUp(
        role: UserRole.student,
        name: 'Ana Recuperación',
        email: email,
        password: oldPassword,
      );
      await recoveryAuth.verifyEmailCode(email: email, code: '123456');
      await recoveryAuth.markOnboardingCompleted();
      await recoveryAuth.signOut();
      await recoveryAuth.sendPasswordReset(email: email);

      final callback = Uri.parse(
        '${AppRoutes.oauthCallbackUri}?type=recovery&state=a%2Bb#code=mock-recovery',
      );
      tester.binding.platformDispatcher.defaultRouteNameTestValue = callback
          .toString();
      addTearDown(
        tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
      );
      await tester.pumpWidget(
        ItsGymtasticApp(authRepository: recoveryAuth, preferences: preferences),
      );
      await tester.pumpAndSettle();
      expect(recoveryAuth.callbacks, [callback]);
      expect(find.byType(NewPasswordPage), findsOneWidget);
      final router = GoRouter.of(tester.element(find.byType(NewPasswordPage)));
      expect(
        router.routeInformationProvider.value.uri.toString(),
        '/auth/nueva-contrasena',
      );

      await tester.enterText(find.byType(TextField), newPassword);
      await tester.tap(find.text('Guardar contraseña'));
      await tester.pumpAndSettle();
      expect(find.byType(NewPasswordPage), findsNothing);
      expect((await recoveryAuth.currentUser)?.email, email);
      await recoveryAuth.signOut();
      await expectLater(
        recoveryAuth.signInWithEmail(email: email, password: oldPassword),
        throwsA(isA<AuthFailure>()),
      );
      await recoveryAuth.signInWithEmail(email: email, password: newPassword);
      await tester.pumpAndSettle();
      expect((await recoveryAuth.currentUser)?.email, email);
    },
  );

  testWidgets('el registro valida el código y abre el onboarding elegido', (
    tester,
  ) async {
    await tester.pumpWidget(
      ItsGymtasticApp(authRepository: auth, preferences: preferences),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Crear cuenta'));
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Soy estudiante, busco coach'));
    await tester.pump();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Ana Pérez');
    await tester.enterText(find.byType(TextField).at(1), 'ana@correo.com');
    await tester.enterText(find.byType(TextField).at(2), 'Prueba123!');
    final terms = find.byType(CheckboxListTile);
    await tester.ensureVisible(terms);
    await tester.tap(terms);
    await tester.pump();
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 3 de 3'), findsOneWidget);
    expect(find.text('Reenviar código en 30 s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    await tester.tap(find.text('Reenviar código'));
    await tester.pumpAndSettle();
    expect(find.text('Reenviar código en 30 s'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '012345');
    await tester.tap(find.text('Verificar'));
    await tester.pumpAndSettle();
    expect(
      find.text('El código no es válido. Inténtalo de nuevo.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verificar'));
    await tester.pumpAndSettle();
    expect(find.text('Paso 1 de 4'), findsOneWidget);
    expect((await auth.currentUser)?.role, UserRole.student);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'una cuenta en incorporación solo puede acceder a la ruta de su rol',
    (tester) async {
      const email = 'nuevo@correo.com';
      await auth.signUp(
        role: UserRole.coach,
        name: 'Coach nuevo',
        email: email,
        password: 'demo1234',
      );
      await auth.verifyEmailCode(email: email, code: '123456');
      await tester.pumpWidget(ItsGymtasticApp(authRepository: auth));
      await tester.pumpAndSettle();
      expect(find.byType(CoachOnboardingPage), findsOneWidget);
      final router = GoRouter.of(tester.element(find.byType(StepProgress)));
      router.goNamed(AppRoutes.studentOnboarding);
      await tester.pumpAndSettle();
      expect(find.byType(CoachOnboardingPage), findsOneWidget);
      expect(find.byType(CoachShell), findsNothing);
      await auth.markOnboardingCompleted();
      await tester.pumpAndSettle();
      expect(find.byType(CoachShell), findsOneWidget);
    },
  );

  testWidgets(
    'el callback de arranque muestra el fallo y el callback en caliente abre sesión',
    (tester) async {
      tester.binding.platformDispatcher.defaultRouteNameTestValue =
          '${AppRoutes.oauthCallbackUri}?code=demo';
      addTearDown(
        tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
      );
      await tester.pumpWidget(ItsGymtasticApp(authRepository: auth));
      await tester.pumpAndSettle();
      expect(find.text('No pudimos verificar el enlace'), findsOneWidget);
      final router = GoRouter.of(tester.element(find.byType(ErrorState)));
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomePage), findsOneWidget);
      router.go('${AppRoutes.oauthCallbackUri}?code=mock-google');
      await tester.pumpAndSettle();
      expect(find.byType(StudentShell), findsOneWidget);
      expect((await auth.currentUser)?.email, 'jorge.google@correo.com');
      expect(
        router.routeInformationProvider.value.uri.toString(),
        '/estudiante/descubrir',
      );
    },
  );

  testWidgets(
    'Términos y Privacidad abren documentos distintos desde bienvenida',
    (tester) async {
      await tester.pumpWidget(
        ItsGymtasticApp(authRepository: auth, preferences: preferences),
      );
      await tester.pumpAndSettle();
      final terms = find.text('Términos y condiciones');
      await tester.ensureVisible(terms);
      await tester.tap(terms);
      await tester.pumpAndSettle();
      expect(find.text('Coaches, servicios y pagos'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      final privacy = find.text('Política de privacidad');
      await tester.ensureVisible(privacy);
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      expect(find.text('Datos que recogemos'), findsOneWidget);
    },
  );
}

class _CapturingAuth extends MockAuthRepository {
  _CapturingAuth() : super(latency: Duration.zero);
  final callbacks = <Uri>[];

  @override
  Future<AuthCallbackResult> handleAuthCallback(Uri uri) {
    callbacks.add(uri);
    return super.handleAuthCallback(uri);
  }
}
