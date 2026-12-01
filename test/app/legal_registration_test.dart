import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gymder/app/its_gymtastic_app.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/services/consent_service.dart';
import 'package:gymder/features/legal/legal_content.dart';
import 'package:gymder/features/legal/legal_page.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/infrastructure/services/mock_consent_service.dart';

class _RegistrationAuth extends MockAuthRepository {
  _RegistrationAuth({this.immediate = false}) : super(latency: Duration.zero);

  final bool immediate;
  int submissions = 0;
  int verifications = 0;

  @override
  Future<void> signUp({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  }) async {
    submissions++;
    await super.signUp(
      role: role,
      name: name,
      email: email,
      password: password,
    );
    if (immediate) await verifyEmailCode(email: email, code: '123456');
  }

  @override
  Future<void> verifyEmailCode({
    required String email,
    required String code,
  }) async {
    verifications++;
    await super.verifyEmailCode(email: email, code: code);
  }
}

class _Consent extends MockConsentService {
  bool unavailable = false;

  @override
  Future<UserConsent> updateConsent({
    required String userId,
    bool? dataProcessingAccepted,
    bool? personalizedAdsAccepted,
    TrackingAuthorizationStatus? trackingStatus,
    String? policyVersion,
  }) async {
    if (unavailable) throw StateError('Conexión interrumpida');
    return super.updateConsent(
      userId: userId,
      dataProcessingAccepted: dataProcessingAccepted,
      personalizedAdsAccepted: personalizedAdsAccepted,
      trackingStatus: trackingStatus,
      policyVersion: policyVersion,
    );
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _fillAccount(WidgetTester tester, {bool coach = false}) async {
  await _tap(tester, 'Crear cuenta');
  await _tap(
    tester,
    coach
        ? 'Soy coach, quiero conseguir estudiantes'
        : 'Soy estudiante, busco coach',
  );
  await _tap(tester, 'Continuar');
  await tester.enterText(find.byType(TextField).at(0), 'Elena Pérez');
  await tester.enterText(find.byType(TextField).at(1), 'elena@example.org');
  await tester.enterText(find.byType(TextField).at(2), 'Prueba123!');
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'ambos documentos públicos se abren a 320 px con texto al 150 %',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.binding.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
      );
      final auth = _RegistrationAuth();
      addTearDown(auth.dispose);
      await tester.pumpWidget(ItsGymtasticApp(authRepository: auth));
      await tester.pumpAndSettle();

      await _tap(tester, 'Términos y condiciones');
      final terms = find.byType(TermsPage);
      expect(terms, findsOneWidget);
      expect(
        GoRouterState.of(tester.element(terms)).uri.path,
        '/legal/terminos',
      );
      await _tap(tester, 'Servicio y aceptación');
      expect(find.textContaining('[RAZÓN SOCIAL]'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await _tap(tester, 'Política de privacidad');
      final privacy = find.byType(PrivacyPolicyPage);
      expect(privacy, findsOneWidget);
      expect(
        GoRouterState.of(tester.element(privacy)).uri.path,
        '/legal/privacidad',
      );
      expect(find.textContaining(legalEffectiveDate), findsOneWidget);
      await _tap(tester, 'Responsable y contacto');
      expect(find.textContaining('[CORREO-DE-CONTACTO]'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'la casilla bloquea el alta y el OTP se usa una vez si falla el consentimiento',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.binding.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
      );
      final auth = _RegistrationAuth();
      addTearDown(auth.dispose);
      final consent = _Consent()..unavailable = true;
      await tester.pumpWidget(
        ItsGymtasticApp(
          authRepository: auth,
          dependencies: AppDependencies.forTesting(consentService: consent),
        ),
      );
      await tester.pumpAndSettle();
      await _fillAccount(tester);

      await _tap(tester, 'Continuar');
      expect(auth.submissions, 0);
      expect(find.textContaining('Confirma tu edad'), findsOneWidget);
      await _tap(tester, 'Política de privacidad');
      expect(find.byType(PrivacyPolicyPage), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      final checkbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(checkbox);
      await tester.pump();
      await tester.tap(checkbox);
      await tester.pump();
      await _tap(tester, 'Continuar');
      expect(auth.submissions, 1);
      await tester.enterText(find.byType(TextField), '123456');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _tap(tester, 'Verificar');
      expect(
        find.textContaining('No pudimos guardar tu aceptación'),
        findsOneWidget,
      );
      expect(find.text('Paso 1 de 4'), findsNothing);

      consent.unavailable = false;
      await _tap(tester, 'Reintentar');
      expect(auth.verifications, 1);
      expect(find.text('Paso 1 de 4'), findsOneWidget);
      final stored = await consent.getConsent((await auth.currentUser)!.id);
      expect(stored.policyVersion, legalPolicyVersion);
      expect(stored.personalizedAdsAccepted, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'una sesión inmediata guarda aceptación y abre el onboarding del coach',
    (tester) async {
      final auth = _RegistrationAuth(immediate: true);
      addTearDown(auth.dispose);
      final consent = _Consent();
      await tester.pumpWidget(
        ItsGymtasticApp(
          authRepository: auth,
          dependencies: AppDependencies.forTesting(consentService: consent),
        ),
      );
      await tester.pumpAndSettle();
      await _fillAccount(tester, coach: true);
      final checkbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pump();
      await _tap(tester, 'Continuar');
      expect(find.text('Tu identidad'), findsOneWidget);
      expect(find.text('Verifica tu correo'), findsNothing);
      expect(
        (await consent.getConsent((await auth.currentUser)!.id)).policyVersion,
        legalPolicyVersion,
      );
    },
  );
}
