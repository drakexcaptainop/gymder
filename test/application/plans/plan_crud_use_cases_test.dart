import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/plans/plan_use_cases.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/plan.dart';

import '../../support/fixtures.dart';

void main() {
  late Fixture f;
  late CreateCoachPlan createPlan;
  late UpdateCoachPlan updatePlan;
  late SetPlanActive setPlanActive;
  late SetPopularPlan setPopularPlan;
  late ReorderCoachPlans reorderPlans;
  late DeleteCoachPlan deletePlan;

  setUp(() {
    f = Fixture();
    createPlan = CreateCoachPlan(f.plans);
    updatePlan = UpdateCoachPlan(f.plans);
    setPlanActive = SetPlanActive(f.plans);
    setPopularPlan = SetPopularPlan(f.plans);
    reorderPlans = ReorderCoachPlans(f.plans);
    deletePlan = DeleteCoachPlan(f.plans);
  });

  group('Planes CRUD del coach', () {
    test('permite crear, editar y eliminar planes con campos de §7.4 y §8.4', () async {
      final created = await createPlan(
        const Plan(
          id: '',
          coachId: carlosCoach,
          title: 'Plan Definición 8 semanas',
          description: 'Entrenamiento enfocado en composición corporal.',
          durationWeeks: 8,
          price: 380,
          currencyCode: 'BOB',
          billingPeriod: PlanBillingPeriod.monthly,
          modality: CoachModality.hybrid,
          sessionsPerWeek: 3,
          includes: ['3 sesiones/semana', 'Seguimiento por chat'],
          targetAudience: 'Intermedios',
          requirements: 'Mancuernas o gimnasio',
          cancellationPolicy: 'Aviso 7 días antes',
        ),
      );

      expect(created.id, isNotEmpty);
      expect(created.durationWeeks, 8);
      expect(created.includes, hasLength(2));

      final edited = await updatePlan(
        created.copyWith(title: 'Plan Definición Pro', price: 410),
      );
      expect(edited.title, 'Plan Definición Pro');
      expect(edited.price, 410);

      await deletePlan(coachId: carlosCoach, planId: created.id);
      expect(await GetPlanDetail(f.plans)(created.id), isNull);
    });

    test('impone un máximo de 5 planes activos por coach', () async {
      // Carlos ya tiene 3 planes activos en el seed; puede agregar 2 más (total 5).
      await createPlan(
        const Plan(
          id: 'p-extra-4',
          coachId: carlosCoach,
          title: 'Plan 4',
          price: 300,
          currencyCode: 'BOB',
        ),
      );
      await createPlan(
        const Plan(
          id: 'p-extra-5',
          coachId: carlosCoach,
          title: 'Plan 5',
          price: 350,
          currencyCode: 'BOB',
        ),
      );
      expect(await GetCoachPlans(f.plans)(carlosCoach), hasLength(5));

      // El 6.º activo debe rechazarse.
      await expectLater(
        createPlan(
          const Plan(
            id: 'p-extra-6',
            coachId: carlosCoach,
            title: 'Plan 6',
            price: 400,
            currencyCode: 'BOB',
          ),
        ),
        throwsA(isA<StateError>()),
      );

      // Puede crearse inactivo, pero activarlo con 5 activos también falla.
      final draft = await createPlan(
        const Plan(
          id: 'p-draft-6',
          coachId: carlosCoach,
          title: 'Borrador 6',
          price: 400,
          currencyCode: 'BOB',
          isActive: false,
        ),
      );
      await expectLater(
        setPlanActive(coachId: carlosCoach, planId: draft.id, isActive: true),
        throwsA(isA<StateError>()),
      );

      // Si desactiva uno, ahora sí puede activar el borrador.
      await setPlanActive(
        coachId: carlosCoach,
        planId: 'p-extra-5',
        isActive: false,
      );
      final activated = await setPlanActive(
        coachId: carlosCoach,
        planId: draft.id,
        isActive: true,
      );
      expect(activated.isActive, isTrue);
      expect(await GetCoachPlans(f.plans)(carlosCoach), hasLength(5));
    });

    test('solo puede haber un plan "Más popular" por coach', () async {
      await setPopularPlan(
        coachId: carlosCoach,
        planId: '30000000-0000-4000-8000-000000000003',
      );
      final plans = await GetAllCoachPlans(f.plans)(carlosCoach);
      final popular = plans.where((p) => p.isPopular).toList();
      expect(popular, hasLength(1));
      expect(popular.single.id, '30000000-0000-4000-8000-000000000003');

      // Crear un nuevo plan marcado popular desmarca el anterior.
      final newPopular = await createPlan(
        const Plan(
          id: 'p-pop-new',
          coachId: carlosCoach,
          title: 'Plan Estrella',
          price: 520,
          currencyCode: 'BOB',
          isPopular: true,
        ),
      );
      final afterCreate = await GetAllCoachPlans(f.plans)(carlosCoach);
      expect(
        afterCreate.where((p) => p.isPopular).map((p) => p.id),
        [newPopular.id],
      );
    });

    test('permite reordenar planes y valida campos obligatorios', () async {
      await reorderPlans(
        coachId: carlosCoach,
        orderedPlanIds: const [
          '30000000-0000-4000-8000-000000000003',
          '30000000-0000-4000-8000-000000000001',
          '30000000-0000-4000-8000-000000000002',
        ],
      );
      final ordered = await GetCoachPlans(f.plans)(carlosCoach);
      expect(ordered.first.id, '30000000-0000-4000-8000-000000000003');

      await expectLater(
        createPlan(
          const Plan(
            id: 'bad-title',
            coachId: carlosCoach,
            title: '   ',
            price: 100,
            currencyCode: 'BOB',
          ),
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        createPlan(
          const Plan(
            id: 'bad-price',
            coachId: carlosCoach,
            title: 'Plan negativo',
            price: -10,
            currencyCode: 'BOB',
          ),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
