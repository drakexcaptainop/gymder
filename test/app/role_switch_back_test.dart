import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/app/session_controller.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/features/coach/pages/coach_onboarding_page.dart';
import 'package:gymder/features/student/profile/student_consent.dart';
import 'package:gymder/features/student/profile/student_profile_form.dart';
import 'package:gymder/features/student/student_support.dart';
import 'package:gymder/infrastructure/aws/aws_auth_repository.dart';
import 'package:gymder/infrastructure/aws/aws_config.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

const _config = AwsConfig(
  apiUrl: 'https://api.example.test',
  region: 'us-east-1',
  userPoolId: 'us-east-1_Test',
  userPoolClientId: 'publicClient',
  cognitoDomain: 'https://login.example.test',
);

void main() {
  // Solo importa que la composición admita cambiar de rol; las pantallas
  // usan los puertos de prueba.
  Future<void> pump(WidgetTester tester, Widget page) async {
    final auth = MockAuthRepository(latency: Duration.zero);
    await auth.signInWithEmail(email: 'jorge@correo.com', password: 'demo1234');
    final session = SessionController(auth);
    final aws = AwsAuthRepository(
      _config,
      httpClient: MockClient((_) async => http.Response('{}', 500)),
    );
    addTearDown(session.dispose);
    addTearDown(aws.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDependencies>.value(
            value: AppDependencies.aws(_config, auth: aws),
          ),
          Provider<AuthRepository>.value(value: auth),
          Provider<AppPreferences>.value(value: InMemoryAppPreferences()),
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider(create: (_) => StudentActivity()),
        ],
        child: MaterialApp(home: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('el onboarding de estudiante permite volver a coach', (t) async {
    await pump(t, const StudentProfileForm(onboarding: true));
    expect(find.text('Cambiar a coach'), findsOneWidget);
  });

  testWidgets('el consentimiento de estudiante permite volver a coach', (
    t,
  ) async {
    await pump(t, const StudentConsentGate(child: SizedBox()));
    expect(find.text('Cambiar a coach'), findsOneWidget);
  });

  testWidgets('el onboarding de coach permite volver a estudiante', (t) async {
    await pump(
      t,
      CoachOnboardingPage(
        profileId: '10000000-0000-4000-8000-000000000001',
        displayName: 'Carlos',
        preferences: InMemoryAppPreferences(),
      ),
    );
    expect(find.text('Cambiar a estudiante'), findsOneWidget);
  });
}
