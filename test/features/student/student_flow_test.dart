import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/features/messages/messages.dart';
import 'package:go_router/go_router.dart';
import 'package:gymder/app/app_routes.dart';
import 'package:gymder/app/its_gymtastic_app.dart';
import 'package:gymder/app/session_controller.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/models/app_notification.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/models/student_profile.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/domain/services/ad_feed_inserter.dart';
import 'package:gymder/features/student/discovery/discovery_page.dart';
import 'package:gymder/features/student/coach/student_coach_detail.dart';
import 'package:gymder/features/student/coach/student_plan_detail.dart';
import 'package:gymder/features/student/student_actions.dart';
import 'package:gymder/features/student/student_support.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/ui/ui.dart';
import 'package:provider/provider.dart';

void main() {
  late MockAuthRepository auth;
  late InMemoryAppPreferences preferences;
  late AppDependencies dependencies;

  setUp(() {
    auth = MockAuthRepository(latency: Duration.zero);
    preferences = InMemoryAppPreferences();
    dependencies = AppDependencies.forTesting(preferences: preferences);
  });
  tearDown(() => auth.dispose());

  Future<void> tap(WidgetTester tester, String label) async {
    final control = find.text(label);
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  Future<void> surface(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Future<void> closeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  test(
    'agregar un favorito avisa al coach y quitarlo cancela la solicitud pendiente',
    () async {
      await auth.signUp(
        role: UserRole.student,
        name: 'Ana Nueva',
        email: 'favorito-perfil@example.org',
        password: 'Demostracion123!',
      );
      await auth.verifyEmailCode(
        email: 'favorito-perfil@example.org',
        code: '123456',
      );
      final user = (await auth.currentUser)!;
      final activity = StudentActivity();
      addTearDown(activity.dispose);
      final coach = (await dependencies.getDiscoveryCoaches()).first;
      final detail = StudentCoachDetailController(
        dependencies,
        user,
        activity,
        coach.id,
      );
      addTearDown(detail.dispose);
      await detail.load();

      expect(await detail.toggleSaved(), isTrue);
      final request = (await dependencies.getMyContactRequests(user.id)).single;
      expect(request.status, ContactRequestStatus.pending);
      expect(await detail.toggleSaved(), isFalse);
      expect(
        await dependencies.isFavorite(studentId: user.id, coachId: coach.id),
        isFalse,
      );
      expect(
        (await dependencies.getMyContactRequests(user.id)).single.status,
        ContactRequestStatus.cancelled,
      );
      expect(request.coachId, coach.id);
      final notices = await dependencies.getNotifications(coach.profileId);
      expect(
        notices.where(
          (notice) =>
              notice.type == NotificationType.contactRequestCreated &&
              notice.contactRequestId == request.id,
        ),
        hasLength(1),
      );
    },
  );

  test(
    'una consulta posterior conserva el borrador de la solicitud pendiente',
    () async {
      const studentId = 'consulta-previa';
      final activity = StudentActivity();
      addTearDown(activity.dispose);
      final coaches = await dependencies.getDiscoveryCoaches();
      final plan = (await Future.wait([
        for (final coach in coaches.where((coach) => !coach.openMessages))
          dependencies.getCoachPlans(coach.id),
      ])).expand((plans) => plans).first;
      final pending = await dependencies.requestContact(
        studentId: studentId,
        coachId: plan.coachId,
      );
      final controller = StudentPlanController(
        dependencies,
        studentId,
        activity,
        plan.id,
      );
      addTearDown(controller.dispose);
      String? confirmation;
      await controller.load();
      await controller.inquire(
        open: (_) => fail('La solicitud sigue pendiente'),
        showMessage: (message) => confirmation = message,
      );
      expect(confirmation, contains('Consulta guardada'));
      final draft = await readPendingPlanDraft(dependencies, pending.id);
      expect(draft?.title, plan.title);
      expect(draft?.draft, contains(plan.title));
      expect(
        await dependencies.getSessionSwipes(
          studentId: studentId,
          sessionId: activity.sessionId,
        ),
        isEmpty,
      );
    },
  );

  testWidgets(
    'login de estudiante, onboarding, consentimiento y tutorial llevan a Descubrir',
    (tester) async {
      await surface(tester);
      const email = 'ana.nueva@example.org';
      const password = 'Demostracion123!';
      await auth.signUp(
        role: UserRole.student,
        name: 'Ana Nueva',
        email: email,
        password: password,
      );
      await auth.verifyEmailCode(email: email, code: '123456');
      await auth.signOut();
      await tester.pumpWidget(
        ItsGymtasticApp(authRepository: auth, dependencies: dependencies),
      );
      await tester.pumpAndSettle();

      await tap(tester, 'Iniciar sesión');
      await tester.enterText(find.byType(TextField).at(0), email);
      await tester.enterText(find.byType(TextField).at(1), password);
      await tap(tester, 'Entrar');
      expect(find.text('Paso 1 de 4'), findsOneWidget);
      await tap(tester, 'Fuerza');
      await tap(tester, 'Ganar músculo');
      await tap(tester, 'Continuar');
      await tap(tester, 'Intermedio');
      await tap(tester, 'Continuar');
      await tester.enterText(find.byType(TextField), 'La Paz');
      await tap(tester, 'Continuar');
      expect(find.text('Tu foto y datos'), findsOneWidget);
      await tap(tester, 'Saltar');

      expect(find.text('Tus datos y tu privacidad'), findsOneWidget);
      expect(find.byType(DiscoveryPage), findsNothing);
      await tap(tester, 'Continuar');
      expect(find.text('Desliza a la derecha'), findsOneWidget);
      await tap(tester, 'Siguiente');
      expect(find.text('Desliza a la izquierda'), findsOneWidget);
      await tap(tester, 'Siguiente');
      expect(find.text('Deshaz tu última acción'), findsOneWidget);
      await tap(tester, 'Entendido');
      expect(find.byType(DiscoveryPage), findsOneWidget);
      expect(find.byType(CompatPill), findsOneWidget);
      expect(await preferences.getBool(PrefKeys.swipeTutorialSeen), isTrue);

      final user = (await auth.currentUser)!;
      expect(user.onboardingCompleted, isTrue);
      final profile = await tester.runAsync(
        () => dependencies.getStudentProfile(user.id),
      );
      expect(profile?.city, 'La Paz');
      expect(profile?.goals, ['Fuerza', 'Ganar músculo']);
      expect(profile?.level, StudentLevel.intermediate);
      expect(profile?.modality, CoachModality.hybrid);
      final consent = await dependencies.consentService.getConsent(user.id);
      expect(consent.canServePersonalizedAds, isFalse);

      await tester.tap(find.byTooltip('Filtros'));
      await tester.pumpAndSettle();
      final apply = find.byWidgetPredicate(
        (widget) =>
            widget is PrimaryButton && widget.label.startsWith('Aplicar ('),
      );
      expect(apply, findsOneWidget);
      await tap(tester, 'Online');
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Filtros activos'), findsOneWidget);

      await tap(tester, 'Favoritos');
      expect(find.text('Todavía no tienes coaches favoritos'), findsOneWidget);
      await tap(tester, 'Ir a Descubrir');
      expect(find.byType(DiscoveryPage), findsOneWidget);
      expect(find.text('Desliza a la derecha'), findsNothing);
      await closeApp(tester);
    },
  );

  testWidgets(
    'Descubrir muestra esqueleto, error, sin conexión y vacío con reintento',
    (tester) async {
      await surface(tester);
      await auth.signInWithEmail(
        email: 'estudiante.pruebas@example.org',
        password: 'demo',
      );
      final session = SessionController(auth);
      await session.restore();
      final activity = StudentActivity()..bind(session);
      addTearDown(session.dispose);
      addTearDown(activity.dispose);

      final first = Completer<List<FeedItem<RankedCoach>>>();
      var loads = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AppDependencies>.value(value: dependencies),
            Provider<AppPreferences>.value(value: preferences),
            ChangeNotifierProvider<SessionController>.value(value: session),
            ChangeNotifierProvider<StudentActivity>.value(value: activity),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: DiscoveryPage(
              loadFeed:
                  ({
                    required String studentId,
                    required String sessionId,
                    DiscoveryFilter filter = const DiscoveryFilter(),
                    int previouslySeenCoaches = 0,
                  }) {
                    loads++;
                    return switch (loads) {
                      1 => first.future,
                      2 => Future.error(
                        const AuthFailure(AuthFailureCode.sinConexion),
                      ),
                      _ => Future.value(const []),
                    };
                  },
            ),
          ),
        ),
      );
      expect(find.byType(StudentSkeleton), findsOneWidget);
      first.completeError(StateError('fallo de carga'));
      await tester.pumpAndSettle();
      expect(find.text('Algo salió mal'), findsOneWidget);
      await tap(tester, 'Reintentar');
      expect(find.text('Sin conexión'), findsOneWidget);
      await tap(tester, 'Reintentar');
      expect(
        find.text('Ya viste todos los coaches de tu zona'),
        findsOneWidget,
      );
      expect(find.text('Ampliar distancia'), findsOneWidget);
      expect(find.text('Revisar los que pasaste'), findsOneWidget);
      await tap(tester, 'Revisar los que pasaste');
      expect(find.textContaining('No hay perfiles pasados'), findsOneWidget);
      await closeApp(tester);
    },
  );

  testWidgets(
    'la consulta de un plan sin match guarda el mensaje y confirma la solicitud',
    (tester) async {
      await surface(tester);
      await auth.signUp(
        role: UserRole.student,
        name: 'Alba Vega',
        email: 'alba@example.org',
        password: 'Demo1234',
      );
      await auth.verifyEmailCode(email: 'alba@example.org', code: '123456');
      await auth.markOnboardingCompleted();
      await preferences.setBool(PrefKeys.swipeTutorialSeen, true);
      await tester.pumpWidget(
        ItsGymtasticApp(authRepository: auth, dependencies: dependencies),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Continuar');

      final router = GoRouter.of(tester.element(find.byType(DiscoveryPage)));
      final plan = (await tester.runAsync(() async {
        final coaches = await dependencies.getDiscoveryCoaches();
        for (final coach in coaches.where((coach) => !coach.openMessages)) {
          final plans = await dependencies.getCoachPlans(coach.id);
          if (plans.isNotEmpty) return plans.first;
        }
        throw StateError('Falta un plan de un coach con mensajes cerrados.');
      }))!;
      unawaited(
        router.pushNamed<void>(
          AppRoutes.studentCoachDetail,
          pathParameters: {'coachId': plan.coachId},
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(StudentSkeleton), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Sobre mí'), findsOneWidget);
      final viewPlan = find.byKey(ValueKey(plan.id)).hitTestable();
      await tester.scrollUntilVisible(
        viewPlan,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(viewPlan);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('El pago se acuerda directamente con el coach.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(tester, 'Consultar este plan');

      expect(find.byType(ChatPage), findsNothing);
      expect(find.textContaining('Consulta enviada'), findsOneWidget);
      final user = (await auth.currentUser)!;
      final requests = await tester.runAsync(
        () => dependencies.getMyContactRequests(user.id),
      );
      expect(requests!.single.inquiredPlanId, plan.id);
      expect(requests.single.message, contains(plan.title));
      await tester.runAsync(
        () => dependencies.resolveContactRequest(
          requestId: requests.single.id,
          coachId: plan.coachId,
          status: ContactRequestStatus.accepted,
        ),
      );
      router.pop();
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.text('¡Es un match!'), findsOneWidget);
      await tap(tester, 'Enviar mensaje');
      final accepted = tester.widget<ChatPage>(find.byType(ChatPage));
      expect(accepted.conversationId, startsWith('conv_'));
      await closeApp(tester);
    },
  );

  testWidgets(
    'un match recibido con notificaciones silenciadas se procesa sin abrir un aviso',
    (tester) async {
      await surface(tester);
      const email = 'silencio@example.org';
      await auth.signUp(
        role: UserRole.student,
        name: 'Marta Vega',
        email: email,
        password: 'Password123!',
      );
      await auth.verifyEmailCode(email: email, code: '123456');
      await auth.markOnboardingCompleted();
      final user = (await auth.currentUser)!;
      await preferences.setBool(PrefKeys.swipeTutorialSeen, true);
      await preferences.setBool(
        '${PrefKeys.notificationsEnabled}_${user.id}',
        false,
      );
      await tester.runAsync(() async {
        final coach = (await dependencies.getDiscoveryCoaches()).first;
        final request = await dependencies.requestContact(
          studentId: user.id,
          coachId: coach.id,
        );
        await dependencies.resolveContactRequest(
          requestId: request.id,
          coachId: coach.id,
          status: ContactRequestStatus.accepted,
        );
      });
      await tester.pumpWidget(
        ItsGymtasticApp(authRepository: auth, dependencies: dependencies),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Continuar');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('¡Es un match!'), findsNothing);
      final notices = await tester.runAsync(
        () => dependencies.getNotifications(user.id),
      );
      expect(notices!.single.isRead, isTrue);
      await closeApp(tester);
    },
  );

  testWidgets(
    'eliminar cuenta permite cancelar y pide confirmación antes de borrar',
    (tester) async {
      await surface(tester);
      await auth.signUp(
        role: UserRole.student,
        name: 'Lía Arce',
        email: 'lia@example.org',
        password: 'Demo1234',
      );
      await auth.verifyEmailCode(email: 'lia@example.org', code: '123456');
      await auth.markOnboardingCompleted();
      await preferences.setBool(PrefKeys.swipeTutorialSeen, true);
      await tester.pumpWidget(
        ItsGymtasticApp(authRepository: auth, dependencies: dependencies),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Continuar');
      await tap(tester, 'Perfil');
      final remove = find.text('Eliminar cuenta');
      await tester.scrollUntilVisible(
        remove,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tap(tester, 'Cancelar');
      expect(await auth.currentUser, isNotNull);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextButton, 'Eliminar cuenta'),
        ),
      );
      await tester.pumpAndSettle();
      expect(await auth.currentUser, isNull);
      expect(find.text('Encuentra al coach que va contigo'), findsOneWidget);
      await closeApp(tester);
    },
  );
}
