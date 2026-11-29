import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/models/coach_dashboard.dart';
import 'package:gymder/domain/models/coach_profile.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/repositories/coach_analytics_repository.dart';
import 'package:gymder/domain/repositories/coach_profile_repository.dart';
import 'package:gymder/domain/repositories/contact_request_repository.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/ui/ui.dart';
import 'package:provider/provider.dart';

class _StubAnalyticsRepo implements CoachAnalyticsRepository {
  final Future<CoachDashboardMetrics> Function() onMetrics;
  _StubAnalyticsRepo(this.onMetrics);

  @override
  Future<CoachDashboardMetrics> getDashboardMetrics({
    required String coachId,
    required DashboardRange range,
  }) => onMetrics();

  @override
  Future<void> recordProfileView({required String coachId, String? viewerId}) async {}
}

class _StubContactRepo implements ContactRequestRepository {
  final Future<List<ContactRequest>> Function() onCoachRequests;
  _StubContactRepo(this.onCoachRequests);

  @override
  Future<List<ContactRequest>> getCoachRequests(String coachId) =>
      onCoachRequests();

  @override
  Future<ContactRequest> cancelRequest(String requestId) =>
      throw UnimplementedError();

  @override
  Future<ContactRequest> createRequest({
    required String studentId,
    required String coachId,
    String? message,
    bool isSuperInterest = false,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? studentGoal,
  }) => throw UnimplementedError();

  @override
  Future<List<ContactRequest>> getStudentRequests(String studentId) async =>
      const [];

  @override
  Future<ContactRequest> resolveRequest({
    required String requestId,
    required String coachId,
    required ContactRequestStatus status,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteRequestsForCoach(String coachId) async {}
}

class _StubProfileRepo implements CoachProfileRepository {
  final Future<CoachProfile?> Function() onGet;
  _StubProfileRepo(this.onGet);

  @override
  Future<String?> getCoachIdForProfile(String profileId) async => null;

  @override
  Future<String> ensureCoachProfile({
    required String profileId,
    required String displayName,
    String? city,
  }) async => 'coach_$profileId';

  @override
  Future<CoachProfile?> getCoachProfile(String coachId) => onGet();

  @override
  Future<CoachProfileCompletion> getProfileCompletion(String coachId) =>
      throw UnimplementedError();

  @override
  Future<CoachProfile> reorderGallery({
    required String coachId,
    required List<String> orderedUrls,
  }) => throw UnimplementedError();

  @override
  Future<CoachProfile> setPaused({
    required String coachId,
    required bool isPaused,
  }) => throw UnimplementedError();

  @override
  Future<CoachProfile> setVisibility({
    required String coachId,
    required bool visible,
  }) => throw UnimplementedError();

  @override
  Future<CoachProfile> submitVerification({
    required String coachId,
    required String idDocumentUrl,
    required String certificationDocumentUrl,
  }) => throw UnimplementedError();

  @override
  Future<CoachProfile> updateCoachProfile(CoachProfile profile) =>
      throw UnimplementedError();

  @override
  Future<void> deleteCoachProfile(String coachId) async {}

  @override
  Stream<String> get onProfileChanged => const Stream<String>.empty();
}

Widget _wrapApp(
  AppDependencies deps,
  AuthRepository auth,
  Widget child,
) {
  return MultiProvider(
    providers: [
      Provider<AppDependencies>.value(value: deps),
      Provider<AuthRepository>.value(value: auth),
    ],
    child: MaterialApp(theme: buildAppTheme(), home: child),
  );
}

void main() {
  late MockAuthRepository auth;

  setUp(() {
    auth = MockAuthRepository(latency: Duration.zero);
  });

  tearDown(() => auth.dispose());

  Future<void> signInCoach() => auth.signInWithEmail(
    email: 'coach.carlos@correo.com',
    password: 'Password123',
  );

  group('CoachDashboardTab widget states', () {
    testWidgets('muestra esqueleto mientras carga', (tester) async {
      await signInCoach();
      final completer = Completer<CoachDashboardMetrics>();
      final depsLoading = AppDependencies.forTesting(
        coachAnalyticsRepository: _StubAnalyticsRepo(() => completer.future),
      );
      await tester.pumpWidget(
        _wrapApp(depsLoading, auth, const CoachDashboardTab()),
      );
      await tester.pump();
      expect(find.byType(SkeletonBox), findsWidgets);

      completer.complete(
        const CoachDashboardMetrics(
          range: DashboardRange.days7,
          profileViews: MetricWithDelta(currentValue: 10, previousValue: 8),
          interestsReceived: MetricWithDelta(currentValue: 2, previousValue: 1),
          matches: MetricWithDelta(currentValue: 1, previousValue: 1),
          planInquiries: MetricWithDelta(currentValue: 1, previousValue: 0),
          dailyInterest: [],
        ),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('muestra error con Reintentar si falla', (tester) async {
      await signInCoach();
      final depsError = AppDependencies.forTesting(
        coachAnalyticsRepository: _StubAnalyticsRepo(
          () async => throw Exception('sin red'),
        ),
      );
      await tester.pumpWidget(
        _wrapApp(depsError, auth, const CoachDashboardTab()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('muestra saludo, métricas, gráfica de barras e interruptor de visibilidad', (tester) async {
      await signInCoach();
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final deps = AppDependencies.forTesting();
      await tester.pumpWidget(_wrapApp(deps, auth, const CoachDashboardTab()));
      await tester.pumpAndSettle();

      expect(find.text('Hola, Carlos'), findsOneWidget);
      expect(find.text('Panel'), findsOneWidget);
      expect(find.text('Perfil visible en el feed'), findsOneWidget);
      expect(find.text('Visitas al perfil'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Interés por día'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Interés por día'), findsOneWidget);
      expect(find.byType(DailyInterestBarChart), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('30 días'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('30 días'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Interés por día'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Interés por día'), findsOneWidget);
    });
  });

  group('CoachInterestedTab widget states', () {
    testWidgets('muestra vacío con consejos cuando no hay interesados', (tester) async {
      await signInCoach();
      final deps = AppDependencies.forTesting(
        contactRequestRepository: _StubContactRepo(() async => const []),
      );
      await tester.pumpWidget(_wrapApp(deps, auth, const CoachInterestedTab()));
      await tester.pumpAndSettle();

      expect(find.text('Sin interesados por ahora'), findsOneWidget);
      expect(find.text('Sube al menos 5 fotos entrenando'), findsOneWidget);
    });

    testWidgets('muestra error con Reintentar si falla', (tester) async {
      await signInCoach();
      final deps = AppDependencies.forTesting(
        contactRequestRepository: _StubContactRepo(
          () async => throw Exception('fallo'),
        ),
      );
      await tester.pumpWidget(_wrapApp(deps, auth, const CoachInterestedTab()));
      await tester.pumpAndSettle();

      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('muestra tarjetas con Super interés arriba y hoja inferior de perfil', (tester) async {
      await signInCoach();
      final deps = AppDependencies.forTesting();
      await tester.pumpWidget(_wrapApp(deps, auth, const CoachInterestedTab()));
      await tester.pumpAndSettle();

      expect(find.text('Super interés'), findsWidgets);
      expect(find.textContaining('Martín Gutiérrez'), findsOneWidget);

      await tester.tap(find.text('Ver perfil').first);
      await tester.pumpAndSettle();
      expect(find.text('Objetivo'), findsOneWidget);
    });
  });

  group('CoachProfileTab widget states', () {
    testWidgets('muestra error con Reintentar si falla la carga', (tester) async {
      await signInCoach();
      final deps = AppDependencies.forTesting(
        coachProfileRepository: _StubProfileRepo(
          () async => throw Exception('sin red'),
        ),
      );
      await tester.pumpWidget(_wrapApp(deps, auth, const CoachProfileTab()));
      await tester.pumpAndSettle();

      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('muestra Mi perfil, vista previa como estudiante y diálogo de eliminar cuenta', (tester) async {
      await signInCoach();
      final deps = AppDependencies.forTesting();
      await tester.pumpWidget(_wrapApp(deps, auth, const CoachProfileTab()));
      await tester.pumpAndSettle();

      expect(find.text('Mi perfil'), findsOneWidget);
      expect(find.text('Ver como estudiante'), findsOneWidget);

      // Abrir vista previa como estudiante
      await tester.tap(find.text('Ver como estudiante'));
      await tester.pumpAndSettle();
      expect(find.byType(CoachStudentPreviewPage), findsOneWidget);
      expect(find.text('Tarjeta de swipe'), findsOneWidget);
      await tester.tap(find.text('Perfil público'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sobre mí'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Sobre mí'), findsOneWidget);

      // Volver a Mi perfil y verificar diálogo de confirmación de eliminar cuenta
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Eliminar cuenta'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Eliminar cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar cuenta'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No se puede deshacer'), findsOneWidget);
    });
  });

  group('CoachOnboardingPage widget', () {
    testWidgets('avanza 5 pasos con StepProgress y muestra regla de 3 fotos', (tester) async {
      await signInCoach();
      final prefs = InMemoryAppPreferences();
      final deps = AppDependencies.forTesting(preferences: prefs);
      var completedCalled = false;

      await tester.pumpWidget(
        _wrapApp(
          deps,
          auth,
          CoachOnboardingPage(
            preferences: prefs,
            pickImage: () async =>
                const PickedMediaFile(fileName: 'foto.jpg', bytes: [1, 2, 3]),
            onCompleted: () => completedCalled = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(StepProgress), findsOneWidget);
      expect(find.text('Tu identidad'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'Valeria Ríos');
      await tester.enterText(find.byType(TextField).at(1), 'Cochabamba');
      await tester.enterText(find.byType(TextField).at(2), '7');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.text('Especialidades'), findsOneWidget);
      await tester.tap(find.text('Fuerza'));
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.text('Bio y credenciales'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Coach de fuerza.');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.text('Modalidad y tarifas'), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.text('Galería'), findsOneWidget);
      expect(find.textContaining('al menos 3 fotos'), findsOneWidget);

      await tester.tap(find.text('Terminar después'));
      await tester.pumpAndSettle();
      expect(completedCalled, isTrue);
    });
  });
}
