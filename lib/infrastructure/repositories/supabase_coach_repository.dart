import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/coach.dart';
import '../../domain/repositories/coach_repository.dart';
import '../supabase_catalog_support.dart';
import '../supabase_catalog_coach_loader.dart';

class SupabaseCoachRepository implements CoachRepository {
  final SupabaseClient _client;
  SupabaseCoachRepository(this._client);

  @override
  Future<List<Coach>> getDiscoveryCoaches() => catalogErrors(() async {
    final rows = await catalogPages(
      (from, to) async => await _client
          .from('coaches')
          .select()
          .eq('status', 'active')
          .eq('visible', true)
          .eq('is_paused', false)
          .order('id', ascending: true)
          .range(from, to),
    );
    return CatalogCoachLoader(_client).load(rows);
  });

  @override
  Future<Coach?> getCoachById(String id) => catalogErrors(() async {
    final row = await _client
        .from('coaches')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null
        ? null
        : (await CatalogCoachLoader(
            _client,
          ).load([row], requireProfile: true)).single;
  });

  @override
  Future<List<Coach>> getCoachesBySpecialty(String specialty) async {
    final query = specialty.toLowerCase();
    return (await getDiscoveryCoaches())
        .where(
          (c) =>
              (c.specialty ?? '').toLowerCase().contains(query) ||
              c.specialties.any((s) => s.toLowerCase().contains(query)),
        )
        .toList();
  }
}
