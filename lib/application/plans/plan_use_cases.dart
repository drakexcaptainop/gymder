import '../../domain/models/plan.dart';
import '../../domain/repositories/plan_repository.dart';

/// Planes activos de un coach, ordenados para mostrar al estudiante (§7.4).
class GetCoachPlans {
  final PlanRepository _repository;

  const GetCoachPlans(this._repository);

  Future<List<Plan>> call(String coachId) => _repository.getCoachPlans(coachId);
}

/// Todos los planes del coach (activos e inactivos) para el editor (§8.4).
class GetAllCoachPlans {
  final PlanRepository _repository;

  const GetAllCoachPlans(this._repository);

  Future<List<Plan>> call(String coachId) =>
      _repository.getAllCoachPlans(coachId);
}

/// Detalle de un plan por ID (§7.4).
class GetPlanDetail {
  final PlanRepository _repository;

  const GetPlanDetail(this._repository);

  Future<Plan?> call(String planId) => _repository.getPlanById(planId);
}

/// Crea un nuevo plan para el coach (máximo 5 activos, un solo popular).
class CreateCoachPlan {
  final PlanRepository _repository;

  const CreateCoachPlan(this._repository);

  Future<Plan> call(Plan plan) => _repository.createPlan(plan);
}

/// Edita un plan existente del coach.
class UpdateCoachPlan {
  final PlanRepository _repository;

  const UpdateCoachPlan(this._repository);

  Future<Plan> call(Plan plan) => _repository.updatePlan(plan);
}

/// Activa o desactiva un plan (valida máximo 5 planes activos).
class SetPlanActive {
  final PlanRepository _repository;

  const SetPlanActive(this._repository);

  Future<Plan> call({
    required String coachId,
    required String planId,
    required bool isActive,
  }) => _repository.setPlanActive(
    coachId: coachId,
    planId: planId,
    isActive: isActive,
  );
}

/// Marca un plan del coach como "Más popular" (desmarca automáticamente el resto).
class SetPopularPlan {
  final PlanRepository _repository;

  const SetPopularPlan(this._repository);

  Future<Plan> call({required String coachId, required String planId}) =>
      _repository.setPopularPlan(coachId: coachId, planId: planId);
}

/// Cambia el orden de los planes del coach.
class ReorderCoachPlans {
  final PlanRepository _repository;

  const ReorderCoachPlans(this._repository);

  Future<void> call({
    required String coachId,
    required List<String> orderedPlanIds,
  }) => _repository.reorderPlans(
    coachId: coachId,
    orderedPlanIds: orderedPlanIds,
  );
}

/// Elimina un plan del coach.
class DeleteCoachPlan {
  final PlanRepository _repository;

  const DeleteCoachPlan(this._repository);

  Future<void> call({required String coachId, required String planId}) =>
      _repository.deletePlan(coachId: coachId, planId: planId);
}
