import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/coach_profile/coach_profile_use_cases.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

import '../../support/fixtures.dart';

class _FailingWritePreferences extends InMemoryAppPreferences {
  bool failWrites = false;

  @override
  Future<void> setString(String key, String value) async {
    if (failWrites) throw StateError('Error de disco');
    return super.setString(key, value);
  }
}

class _FailingCompleteAuth extends MockAuthRepository {
  bool failComplete = false;
  _FailingCompleteAuth() : super(latency: Duration.zero);

  @override
  Future<void> markOnboardingCompleted() async {
    if (failComplete) throw StateError('Error de sesión');
    return super.markOnboardingCompleted();
  }
}

class _ControllableMediaStorage implements MediaStorage {
  final Completer<MediaUploadResult> pendingUpload = Completer();

  @override
  Future<MediaUploadResult> uploadMedia({
    required String ownerId,
    required String fileName,
    required MediaType mediaType,
    required List<int> bytes,
    String folder = 'general',
  }) => pendingUpload.future;

  @override
  Future<void> deleteMedia(String storagePath) async {}

  @override
  List<int>? resolveLocalBytes(String url) => null;

  @override
  Future<String?> resolveDisplayUrl(String url) async => url;
}

void main() {
  group('I4: borrador de onboarding por profileId, Terminar después y reanudación', () {
    test('Terminar después conserva paso 5 y priceMax=150 aislados por profileId', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      await auth.signUp(
        role: UserRole.coach,
        name: 'Valeria Ríos',
        email: 'valeria.i4@coach.com',
        password: 'Password123',
      );
      await auth.verifyEmailCode(email: 'valeria.i4@coach.com', code: '123456');
      final user = (await auth.currentUser)!;

      final ctrl = CoachOnboardingController(
        profileId: user.id,
        ensureCoachProfile: EnsureCoachProfile(f.coachProfiles),
        getCoachProfile: GetCoachProfile(f.coachProfiles),
        updateCoachProfile: UpdateCoachProfile(f.coachProfiles),
        mediaStorage: f.mediaStorage,
        analyticsService: f.analytics,
        authRepository: auth,
        preferences: prefs,
      );
      await ctrl.init();
      ctrl.updateIdentity(publicName: 'Valeria Ríos', city: 'La Paz', experienceYears: '5');
      expect(ctrl.nextStep(), isTrue);
      ctrl.toggleSpecialty('Fuerza');
      expect(ctrl.nextStep(), isTrue);
      ctrl.updateBio('Entreno fuerza y movilidad.');
      expect(ctrl.nextStep(), isTrue);
      ctrl.updateModalityAndRates(
        modality: CoachModality.hybrid,
        zone: 'Sopocachi',
        priceMin: '50',
        priceMax: '150',
      );
      expect(ctrl.nextStep(), isTrue);
      expect(ctrl.step, 5);

      // Terminar después conserva el borrador con priceMax y paso 5
      expect(await ctrl.finish(publishNow: false), isTrue);
      expect(
        await prefs.getString(PrefKeys.coachOnboardingDraftFor(user.id)),
        isNotNull,
      );
      // Otro perfil no ve el borrador de Valeria
      expect(
        await prefs.getString(PrefKeys.coachOnboardingDraftFor('otro-perfil')),
        isNull,
      );
      ctrl.dispose();

      // Reabrir onboarding restaura paso 5 y priceMax=150
      final resumed = CoachOnboardingController(
        profileId: user.id,
        ensureCoachProfile: EnsureCoachProfile(f.coachProfiles),
        getCoachProfile: GetCoachProfile(f.coachProfiles),
        updateCoachProfile: UpdateCoachProfile(f.coachProfiles),
        mediaStorage: f.mediaStorage,
        analyticsService: f.analytics,
        authRepository: auth,
        preferences: prefs,
      );
      await resumed.init();
      expect(resumed.draftRestored, isTrue);
      expect(resumed.step, 5);
      expect(resumed.draft.priceMin, '50');
      expect(resumed.draft.priceMax, '150');
      resumed.dispose();
    });

    test('fallo de preferencias informa DraftSaveStatus.error y fallo de sesión preserva borrador', () async {
      final f = Fixture();
      final prefs = _FailingWritePreferences();
      final auth = _FailingCompleteAuth();
      addTearDown(auth.dispose);

      await auth.signUp(
        role: UserRole.coach,
        name: 'Camila Paz',
        email: 'camila.i4@coach.com',
        password: 'Password123',
      );
      await auth.verifyEmailCode(email: 'camila.i4@coach.com', code: '123456');
      final user = (await auth.currentUser)!;

      final ctrl = CoachOnboardingController(
        profileId: user.id,
        ensureCoachProfile: EnsureCoachProfile(f.coachProfiles),
        getCoachProfile: GetCoachProfile(f.coachProfiles),
        updateCoachProfile: UpdateCoachProfile(f.coachProfiles),
        mediaStorage: f.mediaStorage,
        analyticsService: f.analytics,
        authRepository: auth,
        preferences: prefs,
      );
      await ctrl.init();

      prefs.failWrites = true;
      ctrl.updateIdentity(publicName: 'Camila Paz', city: 'Sucre', experienceYears: '4');
      await ctrl.flushPendingDraft();
      expect(ctrl.draftSaveStatus, DraftSaveStatus.error);

      prefs.failWrites = false;
      ctrl.nextStep();
      ctrl.toggleSpecialty('Yoga');
      ctrl.nextStep();
      ctrl.updateBio('Yoga para todos.');
      ctrl.nextStep();
      ctrl.nextStep();
      for (var i = 0; i < 3; i++) {
        await ctrl.addGalleryPhoto(PickedMediaFile(fileName: 'f$i.jpg', bytes: [1, 2]));
      }
      await ctrl.flushPendingDraft();
      expect(ctrl.draftSaveStatus, DraftSaveStatus.saved);

      // Si falla markOnboardingCompleted, el borrador NO se elimina
      auth.failComplete = true;
      expect(await ctrl.finish(publishNow: true), isFalse);
      expect(
        await prefs.getString(PrefKeys.coachOnboardingDraftFor(user.id)),
        isNotNull,
      );

      // Cuando markOnboardingCompleted funciona, se limpia el borrador
      auth.failComplete = false;
      expect(await ctrl.finish(publishNow: true), isTrue);
      expect(
        await prefs.getString(PrefKeys.coachOnboardingDraftFor(user.id)),
        isNull,
      );
      ctrl.dispose();
    });

    test('Terminar después espera a que termine una subida activa antes de guardar', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();
      final auth = MockAuthRepository(latency: Duration.zero);
      final storage = _ControllableMediaStorage();
      addTearDown(auth.dispose);

      await auth.signUp(
        role: UserRole.coach,
        name: 'Luis Mena',
        email: 'luis.i4@coach.com',
        password: 'Password123',
      );
      await auth.verifyEmailCode(email: 'luis.i4@coach.com', code: '123456');
      final user = (await auth.currentUser)!;

      final ctrl = CoachOnboardingController(
        profileId: user.id,
        ensureCoachProfile: EnsureCoachProfile(f.coachProfiles),
        getCoachProfile: GetCoachProfile(f.coachProfiles),
        updateCoachProfile: UpdateCoachProfile(f.coachProfiles),
        mediaStorage: storage,
        analyticsService: f.analytics,
        authRepository: auth,
        preferences: prefs,
      );
      await ctrl.init();

      final uploadFuture = ctrl.addGalleryPhoto(
        const PickedMediaFile(fileName: 'slow.jpg', bytes: [9, 8, 7]),
      );
      var finished = false;
      final finishFuture = ctrl.finish(publishNow: false).then((ok) {
        finished = ok;
        return ok;
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(finished, isFalse);

      storage.pendingUpload.complete(
        const MediaUploadResult(
          url: 'local://media/coach-gallery/slow.jpg',
          storagePath: 'coach-gallery/slow.jpg',
          mediaType: MediaType.image,
          sizeBytes: 3,
        ),
      );
      await uploadFuture;
      expect(await finishFuture, isTrue);
      final saved = await f.coachProfiles.getCoachProfile(ctrl.coachId);
      expect(saved?.gallery, contains('local://media/coach-gallery/slow.jpg'));
      ctrl.dispose();
    });

    testWidgets('Panel muestra Continuar registro cuando existe un borrador guardado', (tester) async {
      final prefs = InMemoryAppPreferences();
      final deps = AppDependencies.forTesting(preferences: prefs);
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      await auth.signUp(
        role: UserRole.coach,
        name: 'Elena Cruz',
        email: 'elena.i4@coach.com',
        password: 'Password123',
      );
      await auth.verifyEmailCode(email: 'elena.i4@coach.com', code: '123456');
      final user = (await auth.currentUser)!;
      final coachId = await tester.runAsync(
        () => deps.ensureCoachProfile(profileId: user.id, displayName: user.name),
      );
      await prefs.setString(
        PrefKeys.coachOnboardingDraftFor(user.id),
        '{"step":5,"publicName":"Elena Cruz","priceMin":"50","priceMax":"150"}',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AppDependencies>.value(value: deps),
            Provider<AuthRepository>.value(value: auth),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: CoachDashboardTab(
              coachId: coachId,
              coachProfileId: user.id,
              preferences: prefs,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continuar registro'), findsOneWidget);
      await tester.tap(find.text('Continuar registro'));
      await tester.pumpAndSettle();
      expect(find.text('Galería'), findsOneWidget);
    });
  });
}
