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
import 'package:gymder/features/student/student_actions.dart';
import 'package:gymder/features/student/student_chat_placeholder.dart';
import 'package:gymder/features/student/student_support.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_ad_repository.dart';
import 'package:gymder/ui/ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tests de caracterización de la auditoría (Fase 3 · docs/REVISION_ESTUDIANTE.md).
/// Cada prueba documenta y reproduce un bug real encontrado sin modificar el
/// código auditado.
void main() {
  Future<void> setPhoneSurface(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Future<void> closeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  group('Caracterización de bugs · Router, Chat y Sesión', () {
    testWidgets(
      'BUG [Crítico]: estudiante recién registrado no puede escribir en su propio chat ni ve sus conversaciones en Mensajes',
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
        final deps = AppDependencies();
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
          ItsGymtasticApp(authRepository: auth, preferences: preferences),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        // StudentMatchWatcher abre la pantalla de Match recién aceptado.
        expect(find.text('¡Es un match!'), findsOneWidget);

        // 1) Al pulsar "Enviar mensaje" desde Match, abre ChatPage sin profileId
        // (ni preferences); ChatPage usa deps.currentStudentId (Jorge), que no
        // participa en la conversación de Lucía.
        await tester.tap(find.text('Enviar mensaje'));
        await tester.pumpAndSettle();
        final chatWidget = tester.widget<ChatPage>(find.byType(ChatPage));
        expect(chatWidget.profileId, isNull);
        expect(chatWidget.preferences, isNull);

        // Además, al usar deps.currentStudentId (Jorge), el título del chat no
        // resuelve el nombre del coach (queda en el fallback 'Conversación') y
        // el envío falla por participante inválido.
        expect(find.text('Conversación'), findsOneWidget);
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
        expect(
          find.text('No pudimos enviar el mensaje. Toca Reintentar.'),
          findsOneWidget,
        );

        // 2) Volver y abrir pestaña Mensajes: tampoco pasa profileId, por lo que
        // muestra las conversaciones de Jorge en lugar de las de Lucía.
        final router = GoRouter.of(tester.element(find.byType(ChatPage)));
        router.pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mensajes'));
        await tester.pumpAndSettle();
        final messagesWidget = tester.widget<MessagesTab>(
          find.byType(MessagesTab),
        );
        expect(messagesWidget.profileId, isNull);

        await closeApp(tester);
      },
    );

    testWidgets(
      'BUG [Crítico]: contactar a un coach con mensajes abiertos (openMessages) abre StudentChatPlaceholderPage en lugar de ChatPage',
      (tester) async {
        await setPhoneSurface(tester);
        final deps = AppDependencies();
        final coaches = await tester.runAsync(() => deps.getDiscoveryCoaches());
        final openCoach = coaches!.firstWhere((c) => c.openMessages);

        final intent = await tester.runAsync(
          () => studentChatIntent(
            dependencies: deps,
            studentId: 'audit-open-messages-student',
            coach: openCoach,
          ),
        );
        expect(intent, isNotNull);
        // Caracterización del bug: crea una solicitud pendiente con ID sintético
        // 'solicitud-...' que el router desvía a StudentChatPlaceholderPage.
        expect(intent!.conversationId, startsWith('solicitud-'));
        expect(intent.pendingRequestId, isNotNull);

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

        await tester.pumpWidget(
          ItsGymtasticApp(authRepository: auth, preferences: preferences),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        final router = GoRouter.of(tester.element(find.byType(DiscoveryPage)));
        unawaited(
          router.pushNamed<void>(
            AppRoutes.chat,
            pathParameters: {'conversationId': intent.conversationId},
            extra: intent,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(StudentChatPlaceholderPage), findsOneWidget);
        expect(find.byType(ChatPage), findsNothing);

        await closeApp(tester);
      },
    );

    test(
      'BUG [Importante]: tras reiniciar la app con sesión persistente, cerrar sesión y volver a entrar pierde la cuenta registrada y entra como Jorge',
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
        await firstRun.verifyEmailCode(email: 'elena@correo.com', code: '123456');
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
        // Caracterización del bug: _accounts no se persistió, por lo que cae a
        // _demoUser('elena@correo.com') -> Jorge Barahona (student).
        expect(relogged.id, isNot(originalUser.id));
        expect(relogged.role, UserRole.student);
        expect(relogged.name, 'Jorge Barahona');
      },
    );
  });

  group('Caracterización de bugs · Swipe, Anuncios y Feed', () {
    testWidgets(
      'BUG [Crítico]: el botón "Continuar" permite omitir el anuncio en t = 0 s burlando la cuenta regresiva de 3 s de "Omitir"',
      (tester) async {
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

        final deps = AppDependencies();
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
            ))!
                .first
                .compatibility,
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
                loadFeed: ({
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

        // Caracterización del bug: el CTA lima "Continuar" ya está habilitado en 0 s
        // y descarta el anuncio inmediatamente con viewedSeconds == 0.
        final continuar = find.widgetWithText(PrimaryButton, 'Continuar');
        expect(continuar, findsOneWidget);
        expect(tester.widget<PrimaryButton>(continuar).enabled, isTrue);

        await tester.tap(continuar);
        await tester.pumpAndSettle();

        expect(find.byType(DiscoveryAdCard), findsNothing);
        expect(find.byType(DiscoveryCoachCard), findsOneWidget);

        final events = adsRepo.trackedEvents.skip(beforeEvents).toList();
        final skipped = events.where((e) => e.type == AdEventType.skipped);
        expect(skipped, hasLength(1));
        expect(skipped.single.viewedSeconds, 0);

        await closeApp(tester);
      },
    );

    test(
      'BUG [Importante]: un coach al que se le dio "Me interesa" reaparece en Descubrir en la siguiente sesión',
      () async {
        final deps = AppDependencies();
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

        // Caracterización del bug: el coach ya marcado con like vuelve a salir en s2.
        final s2Ids = <String>[];
        for (var i = 0; i < 25; i++) {
          final item = s2.itemAt(i);
          if (item == null) break;
          if (item is CoachFeedItem<RankedCoach>) {
            s2Ids.add(item.coach.coach.id);
          }
        }
        expect(s2Ids, contains(likedCoachId));
      },
    );

    test(
      'BUG [Importante]: dar "Me interesa" desde detalle/plan (recordSwipe externo) no suma al contador de 7 coaches para anuncios',
      () async {
        final deps = AppDependencies();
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

        // Caracterización del bug: tras 7 coaches vistos con swipe en la sesión,
        // no aparece anuncio porque _seenCoaches en DiscoveryController sigue en 0.
        expect(controller.currentAd, isNull);
        expect(controller.current, isA<CoachFeedItem<RankedCoach>>());
      },
    );
  });

  group('Caracterización de bugs · Registro y Onboarding', () {
    testWidgets(
      'BUG [Importante]: indicador de fuerza de contraseña muestra "Buena" en lima para "A1!" (3 caracteres)',
      (tester) async {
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

        // Caracterización del bug: "A1!" tiene solo 3 caracteres (inválida) pero
        // se etiqueta como "Buena".
        expect(find.text('Buena'), findsOneWidget);

        await closeApp(tester);
      },
    );

    testWidgets(
      'BUG [Importante]: onboarding de estudiante bloquea a usuarios con nombre corto (<3 chars) incluso al pulsar "Saltar" sin mostrar campo de nombre',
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
        // No existe campo "Nombre" en el onboarding.
        expect(find.text('Nombre'), findsNothing);

        // Caracterización del bug: incluso pulsando "Saltar" falla con validación
        // de nombre sin forma de corregirlo en pantalla.
        await tester.tap(find.text('Saltar'));
        await tester.pumpAndSettle();
        expect(find.text('Escribe tu nombre.'), findsOneWidget);
        expect(find.text('Paso 4 de 4'), findsOneWidget);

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
