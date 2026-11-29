import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gymder/app/app_routes.dart';
import 'package:gymder/app/its_gymtastic_app.dart';
import 'package:gymder/app/session_controller.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/models/ad.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/domain/services/ad_feed_inserter.dart';
import 'package:gymder/features/messages/messages.dart';
import 'package:gymder/features/student/discovery/discovery_cards.dart';
import 'package:gymder/features/student/discovery/discovery_controller.dart';
import 'package:gymder/features/student/discovery/discovery_page.dart';
import 'package:gymder/features/student/profile/student_profile_form.dart';
import 'package:gymder/features/student/student_support.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_ad_repository.dart';
import 'package:gymder/ui/ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> setPhoneSurface(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Future<void> closeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  group('Router, Chat y Sesión', () {
    testWidgets(
      'un estudiante registrado puede enviar mensajes y ver su bandeja',
      (tester) async {
        await setPhoneSurface(tester);
        final auth = MockAuthRepository(latency: Duration.zero);
        final preferences = InMemoryAppPreferences();
        addTearDown(auth.dispose);

        const email = 'nuevo.chat@example.org';
        await auth.signUp(
          role: UserRole.student,
          name: 'Lucía Nueva',
          email: email,
          password: 'Password123!',
        );
        await auth.verifyEmailCode(email: email, code: '123456');
        await auth.markOnboardingCompleted();
        await preferences.setBool(PrefKeys.swipeTutorialSeen, true);

        final user = (await auth.currentUser)!;
        expect(user.id, isNot(AppDependencies().currentStudentId));

        // El estudiante envía solicitud y el coach la acepta (crea conversación real).
        final deps = AppDependencies.forTesting(preferences: preferences);
        final coaches = await tester.runAsync(() => deps.getDiscoveryCoaches());
        final coach = coaches!.first;
        final request = await tester.runAsync(
          () => deps.requestContact(studentId: user.id, coachId: coach.id),
        );
        await tester.runAsync(
          () => deps.resolveContactRequest(
            requestId: request!.id,
            coachId: coach.id,
            status: ContactRequestStatus.accepted,
          ),
        );
        final conv = await tester.runAsync(
          () => deps.findConversationBetween(
            studentId: user.id,
            coachId: coach.id,
          ),
        );
        expect(conv, isNotNull);

        await tester.pumpWidget(
          ItsGymtasticApp(authRepository: auth, dependencies: deps),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        // StudentMatchWatcher abre la pantalla de Match recién aceptado.
        expect(find.text('¡Es un match!'), findsOneWidget);

        await tester.tap(find.text('Enviar mensaje'));
        await tester.pumpAndSettle();
        final chatWidget = tester.widget<ChatPage>(find.byType(ChatPage));
        expect(chatWidget.profileId, user.id);
        expect(chatWidget.preferences, same(preferences));
        expect(find.text(coach.name), findsOneWidget);
        final entendido = find.text('Entendido');
        if (entendido.evaluate().isNotEmpty) {
          await tester.tap(entendido);
          await tester.pumpAndSettle();
        }
        await tester.enterText(find.byType(TextField).last, 'Hola coach');
        await tester.pump();
        await tester.tap(find.byTooltip('Enviar mensaje'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(find.text('Hola coach'), findsOneWidget);

        final router = GoRouter.of(tester.element(find.byType(ChatPage)));
        router.pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mensajes'));
        await tester.pumpAndSettle();
        final messagesWidget = tester.widget<MessagesTab>(
          find.byType(MessagesTab),
        );
        expect(messagesWidget.profileId, user.id);
        expect(messagesWidget.preferences, same(preferences));
        expect(find.text(coach.name), findsOneWidget);

        await closeApp(tester);
      },
    );

    testWidgets(
      'Contactar abre una conversación con un coach de mensajes abiertos',
      (tester) async {
        await setPhoneSurface(tester);
        final auth = MockAuthRepository(latency: Duration.zero);
        final preferences = InMemoryAppPreferences();
        addTearDown(auth.dispose);
        await auth.signUp(
          role: UserRole.student,
          name: 'Sofía Abierta',
          email: 'sofia.open@example.org',
          password: 'Password123!',
        );
        await auth.verifyEmailCode(
          email: 'sofia.open@example.org',
          code: '123456',
        );
        await auth.markOnboardingCompleted();
        await preferences.setBool(PrefKeys.swipeTutorialSeen, true);

        final deps = AppDependencies.forTesting(preferences: preferences);
        final coaches = await tester.runAsync(deps.getDiscoveryCoaches.call);
        final coach = coaches!.firstWhere((coach) => coach.openMessages);
        final user = (await auth.currentUser)!;
        await tester.pumpWidget(
          ItsGymtasticApp(authRepository: auth, dependencies: deps),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        final router = GoRouter.of(tester.element(find.byType(DiscoveryPage)));
        unawaited(
          router.pushNamed<void>(
            AppRoutes.studentCoachDetail,
            pathParameters: {'coachId': coach.id},
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Contactar'));
        await tester.pumpAndSettle();
        final chat = tester.widget<ChatPage>(find.byType(ChatPage));
        final conversation = await tester.runAsync(
          () => deps.findConversationBetween(
            studentId: user.id,
            coachId: coach.id,
          ),
        );
        expect(chat.conversationId, conversation?.id);
        expect(chat.profileId, user.id);
        expect(find.text(coach.name), findsOneWidget);
        final plans = await tester.runAsync(() => deps.getCoachPlans(coach.id));
        final plan = plans!.firstWhere((plan) => plan.isPopular);
        router.pop();
        await tester.pumpAndSettle();
        unawaited(
          router.pushNamed<void>(
            AppRoutes.studentPlanDetail,
            pathParameters: {'planId': plan.id},
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<AppCard>(
                find.byWidgetPredicate(
                  (widget) =>
                      widget is AppCard &&
                      widget.backgroundColor == AppColors.navy,
                ),
              )
              .backgroundColor,
          AppColors.navy,
        );
        await tester.tap(find.text('Consultar este plan'));
        await tester.pumpAndSettle();
        final planChat = tester.widget<ChatPage>(find.byType(ChatPage));
        expect(planChat.conversationId, chat.conversationId);
        expect(planChat.inquiredPlanTitle, plan.title);
        expect(planChat.initialDraft, contains(plan.title));
        expect(
          await tester.runAsync(() => deps.getMyContactRequests(user.id)),
          isEmpty,
        );

        await closeApp(tester);
      },
    );

    test(
      'la cuenta y sus credenciales sobreviven al reinicio y al cierre de sesión',
      () async {
        final storage = _FakePreferences();
        final firstRun = MockAuthRepository(
          latency: Duration.zero,
          preferences: storage,
        );
        addTearDown(firstRun.dispose);

        await firstRun.signUp(
          role: UserRole.coach,
          name: 'Elena Coach',
          email: 'elena@correo.com',
          password: 'Password123!',
        );
        await firstRun.verifyEmailCode(
          email: 'elena@correo.com',
          code: '123456',
        );
        final originalUser = (await firstRun.currentUser)!;
        expect(originalUser.role, UserRole.coach);

        // Simula reinicio en frío: nuevo MockAuthRepository sobre el mismo storage.
        final secondRun = MockAuthRepository(
          latency: Duration.zero,
          preferences: storage,
        );
        addTearDown(secondRun.dispose);
        expect((await secondRun.currentUser)?.id, originalUser.id);

        await secondRun.signOut();
        await secondRun.signInWithEmail(
          email: 'elena@correo.com',
          password: 'Password123!',
        );
        final relogged = (await secondRun.currentUser)!;
        expect(relogged.id, originalUser.id);
        expect(relogged.role, UserRole.coach);
        expect(relogged.name, 'Elena Coach');
        await expectLater(
          secondRun.changePassword(
            password: 'OtraClave123!',
            currentPassword: 'incorrecta',
          ),
          throwsA(isA<AuthFailure>()),
        );
      },
    );
  });

  group('Swipe, Anuncios y Feed', () {
    testWidgets('Continuar espera los tres segundos antes de omitir un anuncio', (
      tester,
    ) async {
      await setPhoneSurface(tester);
      final auth = MockAuthRepository(latency: Duration.zero);
      final preferences = InMemoryAppPreferences();
      addTearDown(auth.dispose);
      await auth.signUp(
        role: UserRole.student,
        name: 'Mateo Ads',
        email: 'mateo.ads@example.org',
        password: 'Password123!',
      );
      await auth.verifyEmailCode(
        email: 'mateo.ads@example.org',
        code: '123456',
      );
      await auth.markOnboardingCompleted();
      await preferences.setBool(PrefKeys.swipeTutorialSeen, true);

      final session = SessionController(auth);
      await session.restore();
      final activity = StudentActivity()..bind(session);
      addTearDown(session.dispose);
      addTearDown(activity.dispose);

      final deps = AppDependencies.forTesting();
      final adsRepo = deps.adRepository as MockAdRepository;
      final beforeEvents = adsRepo.trackedEvents.length;

      // Alimenta 1 anuncio directo tras cargar para observar t = 0 s sin esperar 7 swipes.
      final coaches = await tester.runAsync(() => deps.getDiscoveryCoaches());
      final adItem = AdFeedItem<RankedCoach>(
        ad: AdFeedInserter.defaultHouseAd,
        feedPosition: 7,
      );
      final nextCoach = CoachFeedItem<RankedCoach>(
        coach: RankedCoach(
          coach: coaches!.first,
          compatibility: (await tester.runAsync(
            () => deps.getDiscoveryFeed(
              studentId: session.user!.id,
              sessionId: activity.sessionId,
            ),
          ))!.first.compatibility,
        ),
        coachIndex: 8,
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AppDependencies>.value(value: deps),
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
                  }) async => [adItem, nextCoach],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // La tarjeta muestra cuenta regresiva de 3 s (aún no aparece "Omitir").
      expect(find.byType(DiscoveryAdCard), findsOneWidget);
      expect(find.textContaining('Omitir en'), findsOneWidget);
      expect(find.text('Omitir'), findsNothing);

      final continuar = find.widgetWithText(DarkButton, 'Continuar');
      expect(tester.widget<DarkButton>(continuar).enabled, isFalse);
      await tester.tap(continuar);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(DiscoveryAdCard), findsOneWidget);
      expect(tester.widget<DarkButton>(continuar).enabled, isFalse);

      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<DarkButton>(continuar).enabled, isTrue);
      await tester.tap(continuar);
      await tester.pumpAndSettle();

      expect(find.byType(DiscoveryAdCard), findsNothing);
      expect(find.byType(DiscoveryCoachCard), findsOneWidget);
      final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip));
      expect(
        tooltips.map((tooltip) => tooltip.message),
        containsAll([
          startsWith('Deshacer. 1 por sesión'),
          'Super interés. 1 por día',
        ]),
      );

      final events = adsRepo.trackedEvents.skip(beforeEvents).toList();
      final skipped = events.where((e) => e.type == AdEventType.skipped);
      expect(skipped, hasLength(1));
      expect(skipped.single.viewedSeconds, greaterThanOrEqualTo(3));

      await closeApp(tester);
    });

    test('los intereses de otras sesiones se excluyen de Descubrir', () async {
      final deps = AppDependencies.forTesting();
      const studentId = 'audit-like-reappear-student';

      final s1 = DiscoveryController(
        dependencies: deps,
        studentId: studentId,
        sessionId: 'session-1',
      );
      addTearDown(s1.dispose);
      await s1.load();
      final likedCoachId =
          (s1.current as CoachFeedItem<RankedCoach>).coach.coach.id;
      await s1.swipe(SwipeType.like);

      // Nueva sesión (p. ej. tras reiniciar app o reingresar).
      final s2 = DiscoveryController(
        dependencies: deps,
        studentId: studentId,
        sessionId: 'session-2',
      );
      addTearDown(s2.dispose);
      await s2.load();

      final s2Ids = <String>[];
      for (var i = 0; i < 25; i++) {
        final item = s2.itemAt(i);
        if (item == null) break;
        if (item is CoachFeedItem<RankedCoach>) {
          s2Ids.add(item.coach.coach.id);
        }
      }
      expect(s2Ids, isNot(contains(likedCoachId)));
    });

    test(
      'los swipes desde un detalle avanzan la cadencia publicitaria',
      () async {
        final deps = AppDependencies.forTesting();
        const studentId = 'audit-external-swipe-student';
        const sessionId = 'audit-external-session';

        final controller = DiscoveryController(
          dependencies: deps,
          studentId: studentId,
          sessionId: sessionId,
        );
        addTearDown(controller.dispose);
        await controller.load();

        // Simula 7 likes hechos desde StudentCoachDetailPage / StudentPlanDetailPage.
        for (var i = 0; i < 7; i++) {
          final coach =
              (controller.current as CoachFeedItem<RankedCoach>).coach.coach;
          await deps.recordSwipe(
            studentId: studentId,
            coachId: coach.id,
            type: SwipeType.like,
            sessionId: sessionId,
          );
          await controller.load();
        }

        expect(controller.currentAd?.feedPosition, 7);
        controller.dismissAd(gesture: true);
        await controller.load();
        expect(controller.current, isA<CoachFeedItem<RankedCoach>>());
      },
    );
  });

  group('Registro y Onboarding', () {
    testWidgets(
      'Volver permite corregir el registro y verificar desde el teclado',
      (tester) async {
        await setPhoneSurface(tester);
        final auth = MockAuthRepository(latency: Duration.zero);
        addTearDown(auth.dispose);
        await tester.pumpWidget(
          ItsGymtasticApp(
            authRepository: auth,
            preferences: InMemoryAppPreferences(),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> tap(String label) async {
          final target = find.text(label);
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        await tap('Crear cuenta');
        await tap('Soy estudiante, busco coach');
        await tap('Continuar');
        await tester.enterText(find.byType(TextField).at(0), 'Ana García');
        await tester.enterText(
          find.byType(TextField).at(1),
          'corregir@example.org',
        );
        await tester.enterText(find.byType(TextField).at(2), 'Password123!');
        await tester.tap(find.byType(Checkbox));
        await tap('Continuar');
        expect(find.text('Verifica tu correo'), findsOneWidget);
        expect(find.text('Demo: usa el código 123456.'), findsNothing);
        await tester.tap(find.byTooltip('Volver'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'Ana Gutiérrez');
        await tap('Continuar');
        expect(find.text('Verifica tu correo'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '123456');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect((await auth.currentUser)?.name, 'Ana Gutiérrez');
        expect(find.byType(StudentProfileForm), findsOneWidget);
      },
    );

    testWidgets('un error de red del proveedor de login se puede reintentar', (
      tester,
    ) async {
      await setPhoneSurface(tester);
      final auth = _UnreliableAuthRepository();
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        ItsGymtasticApp(
          authRepository: auth,
          preferences: InMemoryAppPreferences(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Iniciar sesión'));
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'coach@correo.com');
      await tester.enterText(find.byType(TextField).at(1), 'Password123!');
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin conexión'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect((await auth.currentUser)?.role, UserRole.coach);
    });
    testWidgets('una contraseña corta se muestra como débil', (tester) async {
      await setPhoneSurface(tester);
      final auth = MockAuthRepository(latency: Duration.zero);
      final preferences = InMemoryAppPreferences();
      addTearDown(auth.dispose);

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

      await tester.enterText(find.byType(TextField).at(2), 'A1!');
      await tester.pump();

      expect(find.text('Débil'), findsOneWidget);
      expect(find.text('Buena'), findsNothing);

      await closeApp(tester);
    });

    testWidgets(
      'un estudiante con nombre corto puede saltar el paso opcional',
      (tester) async {
        await setPhoneSurface(tester);
        final auth = _ShortNameAuthRepository();
        final preferences = InMemoryAppPreferences();
        addTearDown(auth.dispose);

        await tester.pumpWidget(
          ItsGymtasticApp(authRepository: auth, preferences: preferences),
        );
        await tester.pumpAndSettle();

        expect(find.byType(StudentProfileForm), findsOneWidget);
        expect(find.text('Paso 1 de 4'), findsOneWidget);

        await tester.tap(find.text('Fuerza'));
        await tester.pump();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Online'));
        await tester.pump();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        expect(find.text('Paso 4 de 4'), findsOneWidget);
        expect(find.text('Nombre'), findsOneWidget);
        await tester.ensureVisible(find.text('Saltar'));
        await tester.tap(find.text('Saltar'));
        await tester.pumpAndSettle();
        expect(find.text('Tus datos y tu privacidad'), findsOneWidget);

        await closeApp(tester);
      },
    );
  });
}

class _FakePreferences implements SharedPreferencesAsync {
  final values = <String, String>{};

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnreliableAuthRepository extends MockAuthRepository {
  _UnreliableAuthRepository() : super(latency: Duration.zero);

  bool _failed = false;

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) {
    if (!_failed) {
      _failed = true;
      throw TimeoutException('Tiempo de espera agotado');
    }
    return super.signInWithEmail(email: email, password: password);
  }
}

class _ShortNameAuthRepository implements AuthRepository {
  final _changes = StreamController<AppUser?>.broadcast();
  AppUser? _user = AppUser(
    id: 'oauth-short-name-user',
    role: UserRole.student,
    name: 'Li',
    email: 'li@privaterelay.appleid.com',
    onboardingCompleted: false,
    createdAt: DateTime.utc(2026, 11, 1),
  );

  @override
  Future<AppUser?> get currentUser async => _user;

  @override
  Stream<AppUser?> get authStateChanges => _changes.stream;

  @override
  Future<void> markOnboardingCompleted() async {
    _user = _user?.completeOnboarding();
    _changes.add(_user);
  }

  void dispose() => unawaited(_changes.close());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
