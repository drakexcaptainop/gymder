import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/coach.dart';
import '../../domain/models/plan.dart';
import '../../domain/repositories/plan_repository.dart';
import '../supabase_coach_support.dart';

class SupabasePlanRepository implements PlanRepository {
  SupabasePlanRepository(this._client);
  final SupabaseClient _client;
  Plan _map(Map<String, dynamic> r) => Plan(
    id: r['id'],
    coachId: r['coach_id'],
    tier: PlanTier.values.byName(r['tier']),
    title: r['title'],
    description: r['description'],
    price: (r['price'] as num).toDouble(),
    currencyCode: r['currency_code'],
    durationWeeks: r['duration_weeks'],
    billingPeriod: PlanBillingPeriod.values.byName(r['billing_period']),
    modality: r['modality'] == null
        ? null
        : CoachModality.values.byName(
            r['modality'] == 'in_person' ? 'inPerson' : r['modality'],
          ),
    sessionsPerWeek: r['sessions_per_week'],
    includes: List<String>.from(r['includes'] ?? []),
    targetAudience: r['target_audience'],
    requirements: r['requirements'],
    cancellationPolicy: r['cancellation_policy'],
    isPopular: r['is_popular'],
    sortOrder: r['sort_order'],
    isActive: r['status'] == 'active',
  );
  Map<String, dynamic> _payload(Plan p) => {
    'tier': p.tier.name,
    'title': p.title.trim(),
    'description': p.description?.trim(),
    'price': p.price,
    'currency_code': p.currencyCode,
    'status': p.isActive ? 'active' : 'inactive',
    'is_popular': p.isPopular,
    'duration_weeks': p.durationWeeks,
    'billing_period': p.billingPeriod.name,
    'modality': p.modality == null ? null : coachSnake(p.modality!.name),
    'sessions_per_week': p.sessionsPerWeek,
    'includes': p.includes,
    'target_audience': p.targetAudience?.trim(),
    'requirements': p.requirements?.trim(),
    'cancellation_policy': p.cancellationPolicy?.trim(),
    'sort_order': p.sortOrder,
  };
  Future<List<Plan>> _list(String id, bool active) => coachGuard(() async {
    final rows = <Plan>[];
    var offset = 0;
    while (true) {
      var q = _client.from('plans').select().eq('coach_id', id);
      if (active) q = q.eq('status', 'active');
      final page = await q
          .order('sort_order', ascending: true)
          .order('tier', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + 999);
      rows.addAll(page.map(_map));
      if (page.length < 1000) return rows;
      offset += page.length;
    }
  });
  @override
  Future<List<Plan>> getCoachPlans(String coachId) => _list(coachId, true);
  @override
  Future<List<Plan>> getAllCoachPlans(String coachId) => _list(coachId, false);
  @override
  Future<Plan?> getPlanById(String planId) => coachGuard(() async {
    final r = await _client
        .from('plans')
        .select()
        .eq('id', planId)
        .maybeSingle();
    return r == null ? null : _map(r);
  });
  Future<Plan> _save(Plan p, String? id) => coachGuard(() async {
    if (p.title.trim().isEmpty ||
        p.price < 0 ||
        (p.durationWeeks != null && p.durationWeeks! <= 0) ||
        (p.sessionsPerWeek != null && p.sessionsPerWeek! < 0))
      throw ArgumentError('Plan inválido');
    final r = await _client.rpc(
      'save_plan',
      params: {'p_coach_id': p.coachId, 'p_plan': _payload(p), 'p_plan_id': id},
    );
    if (r == null) throw StateError('Plan no encontrado');
    return _map(Map<String, dynamic>.from(r));
  });
  @override
  Future<Plan> createPlan(Plan plan) => _save(plan, null);
  @override
  Future<Plan> updatePlan(Plan plan) => _save(plan, plan.id);
  @override
  Future<Plan> setPlanActive({
    required String coachId,
    required String planId,
    required bool isActive,
  }) => coachGuard(() async {
    final r = await _client
        .from('plans')
        .update({'status': isActive ? 'active' : 'inactive'})
        .eq('id', planId)
        .eq('coach_id', coachId)
        .select()
        .maybeSingle();
    if (r == null) throw StateError('Plan no encontrado');
    return _map(r);
  });
  @override
  Future<Plan> setPopularPlan({
    required String coachId,
    required String planId,
  }) => coachGuard(() async {
    final r = await _client.rpc(
      'set_popular_plan',
      params: {'p_coach_id': coachId, 'p_plan_id': planId},
    );
    if (r == null) throw StateError('Plan no encontrado');
    return _map(Map<String, dynamic>.from(r));
  });
  @override
  Future<void> reorderPlans({
    required String coachId,
    required List<String> orderedPlanIds,
  }) => coachGuard(() async {
    for (var i = 0; i < orderedPlanIds.length; i++) {
      await _client
          .from('plans')
          .update({'sort_order': i})
          .eq('id', orderedPlanIds[i])
          .eq('coach_id', coachId);
    }
  });
  @override
  Future<void> deletePlan({required String coachId, required String planId}) =>
      coachGuard(() async {
        final r = await _client
            .from('plans')
            .delete()
            .eq('id', planId)
            .eq('coach_id', coachId)
            .select('id');
        if (r.isEmpty) throw StateError('Plan no encontrado');
      });
  @override
  Future<void> deleteAllCoachPlans(String coachId) => coachGuard(() async {
    await _client.from('plans').delete().eq('coach_id', coachId);
  });
}
