import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/app/session_controller.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/features/coach/controllers/coach_onboarding_controller.dart';
import 'package:gymder/features/coach/pages/coach_onboarding_page.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';
import 'package:gymder/features/student/profile/student_profile_form.dart';
import 'package:gymder/features/student/student_support.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/infrastructure/services/mock_media_storage.dart';
import 'package:provider/provider.dart';

final _photo = PickedMediaFile(
  fileName: 'perfil.png',
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgYGAAAAAEAAH2FzhVAAAAAElFTkSuQmCC',
  ),
);

class _RetryStorage extends MockMediaStorage {
  final uploads = <({String owner, String folder, String name})>[];

  @override
  Future<MediaUploadResult> uploadMedia({
    required String ownerId,
    required String fileName,
    required MediaType mediaType,
    required List<int> bytes,
    String folder = 'general',
  }) async {
    expect(bytes, _photo.bytes);
    uploads.add((owner: ownerId, folder: folder, name: fileName));
    if (uploads.length == 1) throw StateError('Conexión interrumpida');
    return super.uploadMedia(
      ownerId: ownerId,
      fileName: fileName,
      mediaType: mediaType,
      bytes: bytes,
      folder: folder,
    );
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _mount(
  WidgetTester tester,
  MockAuthRepository auth,
  AppDependencies deps,
  Widget page,
) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AppDependencies>.value(value: deps),
        Provider<AuthRepository>.value(value: auth),
        ChangeNotifierProvider(create: (_) => SessionController(auth)),
        ChangeNotifierProvider(create: (_) => StudentActivity()),
      ],
      child: MaterialApp(theme: buildAppTheme(), home: page),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('estudiante recupera selector y subida con vista previa', (
    tester,
  ) async {
    final auth = MockAuthRepository(latency: Duration.zero);
    addTearDown(auth.dispose);
    await auth.signUp(
      role: UserRole.student,
      name: 'Elena Pérez',
      email: 'elena@example.org',
      password: 'Prueba123!',
    );
    await auth.verifyEmailCode(email: 'elena@example.org', code: '123456');
    final user = (await auth.currentUser)!;
    final storage = _RetryStorage();
    final deps = AppDependencies.forTesting(mediaStorage: storage);
    var picks = 0;
    await _mount(
      tester,
      auth,
      deps,
      StudentProfileForm(
        onboarding: true,
        pickImage: () async {
          if (++picks == 1) throw StateError('Selector sin acceso');
          return _photo;
        },
      ),
    );

    await _tap(tester, 'Fuerza');
    await _tap(tester, 'Continuar');
    await _tap(tester, 'Continuar');
    await tester.enterText(find.byType(TextField), 'La Paz');
    await _tap(tester, 'Continuar');
    await _tap(tester, 'Elegir foto');
    expect(find.textContaining('No pudimos abrir el selector'), findsOneWidget);
    await _tap(tester, 'Reintentar selector');
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .any((image) => image.image is MemoryImage),
      isTrue,
    );
    await _tap(tester, 'Empezar a descubrir');
    expect(
      find.text('No pudimos subir tu foto. Intenta de nuevo.'),
      findsOneWidget,
    );
    expect((await auth.currentUser)?.onboardingCompleted, isFalse);
    await _tap(tester, 'Reintentar');

    expect(
      storage.uploads,
      List.filled(2, (
        owner: user.id,
        folder: 'avatars',
        name: _photo.fileName,
      )),
    );
    final saved = await tester.runAsync(() => deps.getStudentProfile(user.id));
    expect(saved?.photoUrl, contains('perfil.png'));
    expect((await auth.currentUser)?.onboardingCompleted, isTrue);
    expect(picks, 2);
  });

  testWidgets('coach reintenta subir el avatar con la misma selección', (
    tester,
  ) async {
    final auth = MockAuthRepository(latency: Duration.zero);
    addTearDown(auth.dispose);
    await auth.signInWithEmail(
      email: 'coach.carlos@correo.com',
      password: 'Prueba123!',
    );
    final user = (await auth.currentUser)!;
    final storage = _RetryStorage();
    final deps = AppDependencies.forTesting(mediaStorage: storage);
    var picks = 0;
    await _mount(
      tester,
      auth,
      deps,
      CoachOnboardingPage(
        profileId: user.id,
        pickImage: () async {
          picks++;
          return _photo;
        },
      ),
    );

    final select = find.textContaining('foto de perfil');
    await tester.ensureVisible(select.first);
    await tester.tap(select.first);
    await tester.pumpAndSettle();
    expect(find.text('No pudimos subir tu foto de perfil.'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Vista previa de la foto seleccionada'),
      findsOneWidget,
    );
    await _tap(tester, 'Reintentar foto');

    expect(
      storage.uploads,
      List.filled(2, (
        owner: user.id,
        folder: 'avatars',
        name: _photo.fileName,
      )),
    );
    expect(picks, 1);
    expect(find.text('Reintentar foto'), findsNothing);
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .any((image) => image.image is MemoryImage),
      isTrue,
    );
  });

  testWidgets('la galería conserva la selección y reintenta con sus bytes', (
    tester,
  ) async {
    final auth = MockAuthRepository(latency: Duration.zero);
    addTearDown(auth.dispose);
    await auth.signInWithEmail(
      email: 'coach.carlos@correo.com',
      password: 'Prueba123!',
    );
    final user = (await auth.currentUser)!;
    final storage = _RetryStorage();
    final prefs = InMemoryAppPreferences();
    await prefs.setString(
      PrefKeys.coachOnboardingDraftFor(user.id),
      jsonEncode(const CoachOnboardingDraft(step: 5).toJson()),
    );
    final deps = AppDependencies.forTesting(
      mediaStorage: storage,
      preferences: prefs,
    );
    await _mount(
      tester,
      auth,
      deps,
      CoachOnboardingPage(profileId: user.id, pickImage: () async => _photo),
    );

    final select = find.bySemanticsLabel('Subir foto 1');
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(
      find.text('No pudimos subir la foto. Intenta nuevamente.'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Vista previa de la foto seleccionada'),
      findsOneWidget,
    );
    await _tap(tester, 'Reintentar foto');
    expect(find.byTooltip('Quitar foto 1'), findsOneWidget);
    expect(storage.uploads.map((value) => value.folder), [
      'coach-gallery',
      'coach-gallery',
    ]);
  });
}
