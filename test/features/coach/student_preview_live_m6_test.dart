import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/models/coach_profile.dart';
import 'package:gymder/features/coach/coach.dart';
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
  group('M6: vista previa como estudiante refleja cambios en edición y video', () {
    testWidgets(
      'editar la bio sin guardar aparece inmediatamente en Ver como estudiante',
      (tester) async {
        final auth = MockAuthRepository(latency: Duration.zero);
        addTearDown(auth.dispose);
        await auth.signInWithEmail(
          email: 'coach.carlos@correo.com',
          password: 'Password123',
        );
        final deps = AppDependencies.forTesting();

        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_wrap(deps, auth, const CoachProfileTab()));
        await tester.pumpAndSettle();

        const draftBio = 'Bio editada en vivo sin pulsar Guardar todavía.';
        await tester.scrollUntilVisible(
          find.text('Bio'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final bioField = find.byType(TextField).at(1);
        await tester.enterText(bioField, draftBio);
        await tester.pump();

        // Subir hasta el botón "Ver como estudiante" SIN guardar
        await tester.scrollUntilVisible(
          find.text('Ver como estudiante'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ver como estudiante'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Perfil público'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(draftBio),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(draftBio), findsOneWidget);
      },
    );

    testWidgets(
      'muestra indicador y diapositiva de video corto cuando el perfil incluye shortVideoUrl',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final deps = AppDependencies.forTesting();
        const profileWithVideo = CoachProfile(
          coachId: kMockCoachId,
          profileId: kMockCoachProfileId,
          publicName: 'Carlos Video',
          city: 'La Paz',
          experienceYears: 6,
          bio: 'Entreno fuerza.',
          specialties: ['Fuerza'],
          languages: ['Español'],
          gallery: ['local://media/p1.jpg'],
          shortVideoUrl: 'local://media/intro.mp4',
        );

        await tester.pumpWidget(
          Provider<AppDependencies>.value(
            value: deps,
            child: MaterialApp(
              theme: buildAppTheme(),
              home: const CoachStudentPreviewPage(
                profile: profileWithVideo,
                plans: [],
                reviews: [],
                rating: 4.9,
                reviewsCount: 3,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // En tarjeta de swipe aparece badge "Video corto" y al avanzar a la segunda diapositiva el reproductor previo
        expect(find.text('Video corto'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Foto siguiente'));
        await tester.pumpAndSettle();
        expect(find.text('Video corto de presentación'), findsOneWidget);

        // En Perfil público también incluye la diapositiva de video en la galería
        await tester.tap(find.text('Perfil público'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(PageView), const Offset(-300, 0));
        await tester.pumpAndSettle();
        expect(find.text('Video corto de presentación'), findsOneWidget);
      },
    );
  });
}
