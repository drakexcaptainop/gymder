import '../../domain/models/plan.dart';
import '../../domain/repositories/plan_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';

class AwsPlanRepository implements PlanRepository {
  AwsPlanRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<List<Plan>> getCoachPlans(String coachId) async {
    return awsList(
      await _api.call('plans', 'getCoachPlans', {'coachId': coachId}),
      decodePlan,
    );
  }

  @override
  Future<List<Plan>> getAllCoachPlans(String coachId) async {
    return awsList(
      await _api.call('plans', 'getAllCoachPlans', {'coachId': coachId}),
      decodePlan,
    );
  }

  @override
  Future<Plan?> getPlanById(String planId) async {
    return awsNullable(
      await _api.call('plans', 'getPlanById', {'planId': planId}),
      decodePlan,
    );
  }

  @override
  Future<Plan> createPlan(Plan plan) async {
    _validatePlan(plan);
    return decodePlan(
      await _api.call('plans', 'createPlan', {'plan': encodePlan(plan)}),
    );
  }

  @override
  Future<Plan> updatePlan(Plan plan) async {
    _validatePlan(plan);
    return decodePlan(
      await _api.call('plans', 'updatePlan', {'plan': encodePlan(plan)}),
    );
  }

  @override
  Future<Plan> setPlanActive({
    required String coachId,
    required String planId,
    required bool isActive,
  }) async {
    return decodePlan(
      await _api.call('plans', 'setPlanActive', {
        'coachId': coachId,
        'planId': planId,
        'isActive': isActive,
      }),
    );
  }

  @override
  Future<Plan> setPopularPlan({
    required String coachId,
    required String planId,
  }) async {
    return decodePlan(
      await _api.call('plans', 'setPopularPlan', {
        'coachId': coachId,
        'planId': planId,
      }),
    );
  }

  @override
  Future<void> reorderPlans({
    required String coachId,
    required List<String> orderedPlanIds,
  }) async {
    await _api.call('plans', 'reorderPlans', {
      'coachId': coachId,
      'orderedPlanIds': orderedPlanIds,
    });
  }

  @override
  Future<void> deletePlan({
    required String coachId,
    required String planId,
  }) async {
    await _api.call('plans', 'deletePlan', {
      'coachId': coachId,
      'planId': planId,
    });
  }

  @override
  Future<void> deleteAllCoachPlans(String coachId) async {
    await _api.call('plans', 'deleteAllCoachPlans', {'coachId': coachId});
  }

  void _validatePlan(Plan plan) {
    if (plan.title.trim().isEmpty ||
        !plan.price.isFinite ||
        plan.price < 0 ||
        (plan.durationWeeks != null && plan.durationWeeks! <= 0) ||
        (plan.sessionsPerWeek != null && plan.sessionsPerWeek! < 0)) {
      throw ArgumentError('Plan inválido');
    }
  }
}
