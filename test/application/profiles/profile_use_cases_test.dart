import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/coach_profile/coach_profile_use_cases.dart';
import 'package:gymder/application/student_profile/student_profile_use_cases.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/student_profile.dart';

import '../../support/fixtures.dart';

void main() {
  late Fixture f;

  setUp(() => f = Fixture());

  group('StudentProfile use cases', () {
    test('obtiene y actualiza preferencias del estudiante', () async {
      final initial = await GetStudentProfile(f.studentProfiles)(jorge);
      expect(initial, isNotNull);
      expect(initial!.goals, contains('Fuerza'));

      final updated = await UpdateStudentProfile(f.studentProfiles)(
        initial.copyWith(
          goals: ['Fuerza', 'Resistencia'],
          level: StudentLevel.advanced,
          radiusKm: 15,
          budgetMin: 120,
          budgetMax: 260,
          age: 29,
          adFree: true,
        ),
      );
      expect(updated.level, StudentLevel.advanced);
      expect(updated.radiusKm, 15);
      expect(updated.adFree, isTrue);

      final fetched = await GetStudentProfile(f.studentProfiles)(jorge);
      expect(fetched!.goals, ['Fuerza', 'Resistencia']);
    });

    test('rechaza presupuesto o radio inválidos', () async {
      final initial = (await GetStudentProfile(f.studentProfiles)(jorge))!;
      await expectLater(
        UpdateStudentProfile(f.studentProfiles)(
          initial.copyWith(radiusKm: 0),
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        UpdateStudentProfile(f.studentProfiles)(
          initial.copyWith(budgetMin: 300, budgetMax: 100),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('CoachProfile use cases y regla de elegibilidad en el feed', () {
    test('valida bio <= 300 caracteres y máximo 5 especialidades', () async {
      final profile = (await GetCoachProfile(f.coachProfiles)(carlosCoach))!;

      await expectLater(
        UpdateCoachProfile(f.coachProfiles)(
          profile.copyWith(bio: 'a' * 301),
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        UpdateCoachProfile(f.coachProfiles)(
          profile.copyWith(
            specialties: ['Uno', 'Dos', 'Tres', 'Cuatro', 'Cinco', 'Seis'],
          ),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test(
      'no entra al feed hasta completar pasos 1–3 y tener al menos 3 fotos',
      () async {
        // Diego comienza incompleto (0 fotos) -> no elegible y fuera del feed.
        final diegoCompletion = await GetCoachProfileCompletion(
          f.coachProfiles,
        )(diegoCoach);
        expect(diegoCompletion.isEligibleForFeed, isFalse);
        expect(diegoCompletion.pendingItems, contains('Sube 3 fotos más'));

        final diego = (await GetCoachProfile(f.coachProfiles)(diegoCoach))!;
        // Sube solo 2 fotos y pone visible=true -> todavía NO entra al feed.
        await UpdateCoachProfile(f.coachProfiles)(
          diego.copyWith(
            visible: true,
            gallery: ['foto1.jpg', 'foto2.jpg'],
          ),
        );
        expect(
          (await f.coaches.getDiscoveryCoaches()).any(
            (c) => c.id == diegoCoach,
          ),
          isFalse,
        );

        // Sube la 3.ª foto -> ahora sí cumple pasos 1–3 + >=3 fotos y entra al feed.
        await UpdateCoachProfile(f.coachProfiles)(
          diego.copyWith(
            visible: true,
            gallery: ['foto1.jpg', 'foto2.jpg', 'foto3.jpg'],
          ),
        );
        final after = await GetCoachProfileCompletion(
          f.coachProfiles,
        )(diegoCoach);
        expect(after.isEligibleForFeed, isTrue);
        expect(
          (await f.coaches.getDiscoveryCoaches()).any(
            (c) => c.id == diegoCoach,
          ),
          isTrue,
        );
      },
    );

    test(
      'reordenar galería actualiza portada; pausar/ocultar quita del feed; verificación pasa a inReview',
      () async {
        final reordered = await ReorderCoachGallery(f.coachProfiles)(
          coachId: carlosCoach,
          orderedUrls: const ['nueva-portada.jpg', 'foto-2.jpg', 'foto-3.jpg'],
        );
        expect(reordered.coverPhotoUrl, 'nueva-portada.jpg');
        expect((await f.coaches.getCoachById(carlosCoach))!.coverPhoto, 'nueva-portada.jpg');

        await SetCoachPaused(f.coachProfiles)(
          coachId: carlosCoach,
          isPaused: true,
        );
        expect(
          (await f.coaches.getDiscoveryCoaches()).any(
            (c) => c.id == carlosCoach,
          ),
          isFalse,
        );

        await SetCoachPaused(f.coachProfiles)(
          coachId: carlosCoach,
          isPaused: false,
        );
        await SetCoachVisibility(f.coachProfiles)(
          coachId: carlosCoach,
          visible: false,
        );
        expect(
          (await f.coaches.getDiscoveryCoaches()).any(
            (c) => c.id == carlosCoach,
          ),
          isFalse,
        );

        final verified = await SubmitCoachVerification(f.coachProfiles)(
          coachId: diegoCoach,
          idDocumentUrl: 'local://docs/id.jpg',
          certificationDocumentUrl: 'local://docs/cert.pdf',
        );
        expect(verified.verificationStatus, VerificationStatus.inReview);
      },
    );
  });
}
