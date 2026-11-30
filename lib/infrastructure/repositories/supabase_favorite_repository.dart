import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/coach.dart';
import '../../domain/repositories/coach_repository.dart';
import '../../domain/repositories/favorite_repository.dart';
import '../supabase_catalog_support.dart';

class SupabaseFavoriteRepository implements FavoriteRepository {
  final SupabaseClient _client;
  final CoachRepository _coaches;
  SupabaseFavoriteRepository(this._client, this._coaches);
  @override
  Future<void> addFavorite({
    required String studentId,
    required String coachId,
  }) => catalogErrors(() async {
    final actor = catalogActor(_client, studentId);
    await _client
        .from('favorites')
        .upsert(
          {'profile_id': actor, 'coach_id': coachId},
          onConflict: 'profile_id,coach_id',
          ignoreDuplicates: true,
        );
  });
  @override
  Future<void> removeFavorite({
    required String studentId,
    required String coachId,
  }) => catalogErrors(() async {
    final actor = catalogActor(_client, studentId);
    await _client
        .from('favorites')
        .delete()
        .eq('profile_id', actor)
        .eq('coach_id', coachId);
  });
  @override
  Future<bool> isFavorite({
    required String studentId,
    required String coachId,
  }) => catalogErrors(() async {
    final actor = catalogActor(_client, studentId);
    return await _client
            .from('favorites')
            .select('coach_id')
            .eq('profile_id', actor)
            .eq('coach_id', coachId)
            .maybeSingle() !=
        null;
  });
  @override
  Future<List<Coach>> getFavoriteCoaches(String studentId) =>
      catalogErrors(() async {
        final actor = catalogActor(_client, studentId);
        final rows = await catalogPages(
          (from, to) async => await _client
              .from('favorites')
              .select('coach_id')
              .eq('profile_id', actor)
              .order('created_at', ascending: false)
              .order('coach_id', ascending: true)
              .range(from, to),
        );
        final result = <Coach>[];
        for (final row in rows) {
          final coach = await _coaches.getCoachById(row['coach_id'] as String);
          if (coach != null) result.add(coach);
        }
        return result;
      });
}
