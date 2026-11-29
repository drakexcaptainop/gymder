import '../models/plan.dart';

/// Puerto de planes de entrenamiento del coach (§7.4, §8.4).
/// Supabase: tabla `plans` (SELECT, INSERT, UPDATE, DELETE filtrado por `coach_id`).
abstract class PlanRepository {
  static const int maxActivePlansPerCoach = 5;

  /// Planes activos del coach, ordenados por `sortOrder` y luego `tier`.
  Future<List<Plan>> getCoachPlans(String coachId);

  /// Todos los planes del coach (activos e inactivos) para el editor del coach.
  Future<List<Plan>> getAllCoachPlans(String coachId);

  /// Obtiene un plan específico por ID.
  Future<Plan?> getPlanById(String planId);

  /// Crea un plan nuevo. Lanza `ArgumentError` si el título está vacío o el
  /// precio es negativo, y `StateError` si el coach supera 5 planes activos.
  /// Si `isPopular == true`, desmarca cualquier otro plan popular del coach.
  Future<Plan> createPlan(Plan plan);

  /// Actualiza un plan existente respetando máximo 5 activos y un solo popular.
  Future<Plan> updatePlan(Plan plan);

  /// Activa o desactiva un plan (máximo 5 activos por coach).
  Future<Plan> setPlanActive({
    required String coachId,
    required String planId,
    required bool isActive,
  });

  /// Marca un único plan del coach como "Más popular" (desmarca el resto).
  Future<Plan> setPopularPlan({
    required String coachId,
    required String planId,
  });

  /// Actualiza el orden de visualización de los planes del coach.
  Future<void> reorderPlans({
    required String coachId,
    required List<String> orderedPlanIds,
  });

  /// Elimina un plan del coach.
  Future<void> deletePlan({required String coachId, required String planId});

  /// Elimina de forma idempotente todos los planes asociados a un coach.
  Future<void> deleteAllCoachPlans(String coachId);
}
