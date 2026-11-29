import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/coach_profile/coach_profile_use_cases.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/services/analytics_service.dart';
import 'package:gymder/features/coach/controllers/coach_onboarding_controller.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';

import '../../support/fixtures.dart';

void main() {
  late Fixture f;
  late InMemoryAppPreferences prefs;
  late MockAuthRepository auth;

  setUp(() async {
    f = Fixture();
    prefs = InMemoryAppPreferences();
    auth = MockAuthRepository(latency: Duration.zero);
    await auth.signUp(
      role: UserRole.coach,
      name: 'Valeria Ríos',
      email: 'valeria@coach.com',
      password: 'Password123',
    );
    await auth.verifyEmailCode(email: 'valeria@coach.com', code: '123456');
  });

  tearDown(() => auth.dispose());

  CoachOnboardingController buildController() => CoachOnboardingController(
    coachId: diegoCoach,
    profileId: '10000000-0000-4000-8000-000000000004',
    getCoachProfile: GetCoachProfile(f.coachProfiles),
    updateCoachProfile: UpdateCoachProfile(f.coachProfiles),
    mediaStorage: f.mediaStorage,
    analyticsService: f.analytics,
    authRepository: auth,
    preferences: prefs,
  );

  group('CoachOnboardingController', () {
    test('guarda y restaura el borrador al salir y volver', () async {
      final ctrl1 = buildController();
      await ctrl1.init();

      ctrl1.updateIdentity(
        publicName: 'Valeria Ríos',
        city: 'Cochabamba',
        experienceYears: '7',
      );
      expect(ctrl1.nextStep(), isTrue);
      expect(ctrl1.step, 2);

      ctrl1.toggleSpecialty('Fuerza');
      ctrl1.toggleSpecialty('Hipertrofia');
      expect(ctrl1.nextStep(), isTrue);
      expect(ctrl1.step, 3);

      ctrl1.updateBio('Entreno fuerza con técnica limpia.');
      ctrl1.dispose();

      // Reabrir en un controlador nuevo: debe retomar paso 3 y campos.
      final ctrl2 = buildController();
      await ctrl2.init();
      expect(ctrl2.draftRestored, isTrue);
      expect(ctrl2.step, 3);
      expect(ctrl2.draft.publicName, 'Valeria Ríos');
      expect(ctrl2.draft.city, 'Cochabamba');
      expect(ctrl2.draft.specialties, ['Fuerza', 'Hipertrofia']);
      expect(ctrl2.draft.bio, 'Entreno fuerza con técnica limpia.');
      ctrl2.dispose();
    });

    test('limita especialidades a 5 y bio a 300 caracteres', () async {
      final ctrl = buildController();
      await ctrl.init();

      for (final s in const [
        'Fuerza',
        'Hipertrofia',
        'Funcional',
        'Crossfit',
        'Running',
        'Yoga',
      ]) {
        ctrl.toggleSpecialty(s);
      }
      expect(ctrl.draft.specialties, hasLength(5));
      expect(ctrl.draft.specialties, isNot(contains('Yoga')));

      ctrl.updateBio('a' * 350);
      expect(ctrl.draft.bio.length, 300);
      ctrl.dispose();
    });

    test(
      'impide publicar con menos de 3 fotos pero permite terminar después oculto',
      () async {
        final ctrl = buildController();
        await ctrl.init();

        ctrl.updateIdentity(
          publicName: 'Valeria Ríos',
          city: 'Cochabamba',
          experienceYears: '6',
        );
        expect(ctrl.nextStep(), isTrue); // paso 2
        ctrl.toggleSpecialty('Fuerza');
        expect(ctrl.nextStep(), isTrue); // paso 3
        ctrl.updateBio('Coach certificada de fuerza.');
        expect(ctrl.nextStep(), isTrue); // paso 4
        ctrl.updateModalityAndRates(
          modality: CoachModality.inPerson,
          zone: 'Cala Cala',
          priceMin: '180',
        );
        expect(ctrl.nextStep(), isTrue); // paso 5

        // Solo 2 fotos: no elegible aún
        await ctrl.addGalleryPhoto(
          const PickedMediaFile(fileName: 'f1.jpg', bytes: [1, 2]),
        );
        await ctrl.addGalleryPhoto(
          const PickedMediaFile(fileName: 'f2.jpg', bytes: [3, 4]),
        );
        expect(ctrl.isEligibleForFeed, isFalse);
        expect(await ctrl.finish(publishNow: true), isFalse);
        expect(ctrl.stepValidationError, isNotNull);

        // Terminar después guarda el perfil oculto y marca onboarding completo
        expect(await ctrl.finish(publishNow: false), isTrue);
        final saved = await f.coachProfiles.getCoachProfile(diegoCoach);
        expect(saved?.isLiveInFeed, isFalse);
        expect((await auth.currentUser)?.onboardingCompleted, isTrue);
        ctrl.dispose();
      },
    );

    test(
      'publicar con pasos 1–3 y >=3 fotos activa el perfil, limpia borrador y registra analítica',
      () async {
        final ctrl = buildController();
        await ctrl.init();

        ctrl.updateIdentity(
          publicName: 'Valeria Ríos',
          city: 'Cochabamba',
          experienceYears: '8',
        );
        ctrl.nextStep();
        ctrl.toggleSpecialty('Fuerza');
        ctrl.nextStep();
        ctrl.updateBio('Fuerza e hipertrofia progresiva.');
        ctrl.nextStep();
        ctrl.updateModalityAndRates(
          modality: CoachModality.hybrid,
          zone: 'Centro',
          priceMin: '200',
        );
        ctrl.nextStep();

        for (var i = 1; i <= 3; i++) {
          await ctrl.addGalleryPhoto(
            PickedMediaFile(fileName: 'p$i.jpg', bytes: [i, i + 1]),
          );
        }
        expect(ctrl.isEligibleForFeed, isTrue);

        expect(await ctrl.finish(publishNow: true), isTrue);
        final saved = await f.coachProfiles.getCoachProfile(diegoCoach);
        expect(saved?.isLiveInFeed, isTrue);
        expect(
          await prefs.getString(PrefKeys.coachOnboardingDraft),
          isNull,
        );
        expect((await auth.currentUser)?.onboardingCompleted, isTrue);
        final events = await f.analytics.getTrackedEvents();
        expect(
          events.any((e) => e.name == AnalyticsEventName.onboardingCompleted),
          isTrue,
        );
        ctrl.dispose();
      },
    );
  });
}
