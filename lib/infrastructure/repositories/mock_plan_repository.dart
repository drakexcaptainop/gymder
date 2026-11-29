import '../../domain/models/plan.dart';
import '../../domain/repositories/plan_repository.dart';
import '../datasources/mock/mock_catalog_data.dart';

class MockPlanRepository implements PlanRepository {
  final List<Plan> _plans = List.of(kMockPlans);
  int _sequence = 100;

  int _comparePlans(Plan a, Plan b) {
    final orderDiff = a.sortOrder.compareTo(b.sortOrder);
    if (orderDiff != 0) return orderDiff;
    return a.tier.index.compareTo(b.tier.index);
  }

  void _validatePlanFields(Plan plan) {
    if (plan.title.trim().isEmpty) {
      throw ArgumentError('El nombre del plan es obligatorio');
    }
    if (plan.price < 0) {
      throw ArgumentError('El precio del plan no puede ser negativo');
    }
    if (plan.durationWeeks != null && plan.durationWeeks! <= 0) {
      throw ArgumentError('La duración en semanas debe ser mayor a cero');
    }
    if (plan.sessionsPerWeek != null && plan.sessionsPerWeek! < 0) {
      throw ArgumentError('Las sesiones por semana no pueden ser negativas');
    }
  }

  void _ensureMaxActive(String coachId, {String? excludingPlanId}) {
    final activeCount = _plans
        .where(
          (p) =>
              p.coachId == coachId &&
              p.isActive &&
              (excludingPlanId == null || p.id != excludingPlanId),
        )
        .length;
    if (activeCount >= PlanRepository.maxActivePlansPerCoach) {
      throw StateError(
        'Máximo ${PlanRepository.maxActivePlansPerCoach} planes activos por coach',
      );
    }
  }

  void _clearOtherPopular(String coachId, String keepPlanId) {
    for (var i = 0; i < _plans.length; i++) {
      final p = _plans[i];
      if (p.coachId == coachId && p.id != keepPlanId && p.isPopular) {
        _plans[i] = p.copyWith(isPopular: false);
      }
    }
  }

  @override
  Future<List<Plan>> getCoachPlans(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final plans = _plans
        .where((p) => p.coachId == coachId && p.isActive)
        .toList();
    plans.sort(_comparePlans);
    return plans;
  }

  @override
  Future<List<Plan>> getAllCoachPlans(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final plans = _plans.where((p) => p.coachId == coachId).toList();
    plans.sort(_comparePlans);
    return plans;
  }

  @override
  Future<Plan?> getPlanById(String planId) async {
    await Future.delayed(const Duration(milliseconds: 25));
    for (final plan in _plans) {
      if (plan.id == planId) return plan;
    }
    return null;
  }

  @override
  Future<Plan> createPlan(Plan plan) async {
    await Future.delayed(const Duration(milliseconds: 50));
    _validatePlanFields(plan);
    if (plan.isActive) {
      _ensureMaxActive(plan.coachId);
    }

    _sequence++;
    final assignedId = plan.id.trim().isEmpty ? 'plan_$_sequence' : plan.id;
    if (_plans.any((p) => p.id == assignedId)) {
      throw StateError('Ya existe un plan con el identificador $assignedId');
    }

    final existingForCoach = _plans.where((p) => p.coachId == plan.coachId);
    final nextSortOrder = plan.sortOrder != 0 || existingForCoach.isEmpty
        ? plan.sortOrder
        : existingForCoach
                  .map((p) => p.sortOrder)
                  .reduce((a, b) => a > b ? a : b) +
              1;

    final created = Plan(
      id: assignedId,
      coachId: plan.coachId,
      tier: plan.tier,
      title: plan.title.trim(),
      description: plan.description?.trim(),
      durationWeeks: plan.durationWeeks,
      price: plan.price,
      currencyCode: plan.currencyCode,
      billingPeriod: plan.billingPeriod,
      modality: plan.modality,
      sessionsPerWeek: plan.sessionsPerWeek,
      includes: List.unmodifiable(plan.includes),
      targetAudience: plan.targetAudience?.trim(),
      requirements: plan.requirements?.trim(),
      cancellationPolicy: plan.cancellationPolicy?.trim(),
      isPopular: plan.isPopular,
      sortOrder: nextSortOrder,
      isActive: plan.isActive,
    );

    if (created.isPopular) {
      _clearOtherPopular(created.coachId, created.id);
    }
    _plans.add(created);
    return created;
  }

  @override
  Future<Plan> updatePlan(Plan plan) async {
    await Future.delayed(const Duration(milliseconds: 50));
    _validatePlanFields(plan);

    final index = _plans.indexWhere((p) => p.id == plan.id);
    if (index == -1) {
      throw StateError('Plan no encontrado');
    }
    if (_plans[index].coachId != plan.coachId) {
      throw StateError('El plan no pertenece a este coach');
    }
    if (plan.isActive) {
      _ensureMaxActive(plan.coachId, excludingPlanId: plan.id);
    }

    final updated = plan.copyWith(
      title: plan.title.trim(),
      description: plan.description?.trim(),
      includes: List.unmodifiable(plan.includes),
      targetAudience: plan.targetAudience?.trim(),
      requirements: plan.requirements?.trim(),
      cancellationPolicy: plan.cancellationPolicy?.trim(),
    );

    if (updated.isPopular) {
      _clearOtherPopular(updated.coachId, updated.id);
    }
    _plans[index] = updated;
    return updated;
  }

  @override
  Future<Plan> setPlanActive({
    required String coachId,
    required String planId,
    required bool isActive,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final index = _plans.indexWhere((p) => p.id == planId);
    if (index == -1) throw StateError('Plan no encontrado');
    final current = _plans[index];
    if (current.coachId != coachId) {
      throw StateError('El plan no pertenece a este coach');
    }
    if (isActive && !current.isActive) {
      _ensureMaxActive(coachId, excludingPlanId: planId);
    }
    final updated = current.copyWith(isActive: isActive);
    _plans[index] = updated;
    return updated;
  }

  @override
  Future<Plan> setPopularPlan({
    required String coachId,
    required String planId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final index = _plans.indexWhere((p) => p.id == planId);
    if (index == -1) throw StateError('Plan no encontrado');
    final current = _plans[index];
    if (current.coachId != coachId) {
      throw StateError('El plan no pertenece a este coach');
    }
    _clearOtherPopular(coachId, planId);
    final updated = current.copyWith(isPopular: true);
    _plans[index] = updated;
    return updated;
  }

  @override
  Future<void> reorderPlans({
    required String coachId,
    required List<String> orderedPlanIds,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    for (var order = 0; order < orderedPlanIds.length; order++) {
      final id = orderedPlanIds[order];
      final index = _plans.indexWhere(
        (p) => p.id == id && p.coachId == coachId,
      );
      if (index != -1) {
        _plans[index] = _plans[index].copyWith(sortOrder: order);
      }
    }
  }

  @override
  Future<void> deletePlan({
    required String coachId,
    required String planId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final index = _plans.indexWhere((p) => p.id == planId);
    if (index == -1) throw StateError('Plan no encontrado');
    if (_plans[index].coachId != coachId) {
      throw StateError('El plan no pertenece a este coach');
    }
    _plans.removeAt(index);
  }

  @override
  Future<void> deleteAllCoachPlans(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _plans.removeWhere((p) => p.coachId == coachId);
  }
}
