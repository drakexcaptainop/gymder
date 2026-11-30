import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/review.dart';
import '../../domain/repositories/review_repository.dart';
import '../supabase_catalog_support.dart';

class SupabaseReviewRepository implements ReviewRepository {
  final SupabaseClient _client;
  SupabaseReviewRepository(this._client);
  Future<Review> _map(Map<String, dynamic> row) async {
    final profile = await _client
        .from('profiles')
        .select('full_name')
        .eq('id', row['student_id'])
        .maybeSingle();
    if (profile == null) throw StateError('Perfil de reseña no visible');
    return Review(
      id: row['id'] as String,
      coachId: row['coach_id'] as String,
      studentId: row['student_id'] as String,
      studentName: profile['full_name'] as String,
      rating: row['rating'] as int,
      comment: row['comment'] as String?,
      coachReply: row['coach_reply'] as String?,
      repliedAt: row['replied_at'] == null
          ? null
          : DateTime.parse(row['replied_at'] as String).toUtc(),
      createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
    );
  }

  @override
  Future<List<Review>> getCoachReviews(String coachId) =>
      catalogErrors(() async {
        final rows = await catalogPages(
          (from, to) async => await _client
              .from('reviews')
              .select()
              .eq('coach_id', coachId)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .range(from, to),
        );
        final result = <Review>[];
        for (final row in rows) {
          result.add(await _map(row));
        }
        return result;
      });
  @override
  Future<Review> createReview({
    required String studentId,
    required String coachId,
    required int rating,
    String? comment,
  }) => catalogErrors(() async {
    final actor = catalogActor(_client, studentId);
    if (rating < 1 || rating > 5) throw ArgumentError('Calificación inválida');
    final trimmed = comment?.trim();
    final row = await _client.from('reviews').insert({
      'student_id': actor,
      'coach_id': coachId,
      'rating': rating,
      'comment': trimmed == null || trimmed.isEmpty ? null : trimmed,
    }).select();
    if (row.isEmpty) throw StateError('Reseña no creada');
    return _map(row.single);
  });
  @override
  Future<Review> replyToReview({
    required String reviewId,
    required String coachId,
    required String reply,
  }) => catalogErrors(() async {
    final trimmed = reply.trim();
    if (trimmed.isEmpty || trimmed.length > 1000)
      throw ArgumentError('Respuesta inválida');
    final data = await _client.rpc(
      'reply_to_review',
      params: {'p_review_id': reviewId, 'p_reply': trimmed},
    );
    if (data == null) throw StateError('Reseña no encontrada');
    final row = Map<String, dynamic>.from(data as Map);
    if (row['coach_id'] != coachId)
      throw StateError('La reseña no pertenece a este coach');
    return _map(row);
  });
}
