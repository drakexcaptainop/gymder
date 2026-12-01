import '../../domain/models/review.dart';
import '../../domain/repositories/review_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsReviewRepository implements ReviewRepository {
  AwsReviewRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<List<Review>> getCoachReviews(String coachId) async {
    return awsList(
      await _api.call('reviews', 'getCoachReviews', {'coachId': coachId}),
      decodeReview,
    );
  }

  @override
  Future<Review> createReview({
    required String studentId,
    required String coachId,
    required int rating,
    String? comment,
  }) async {
    await requireAwsActor(_api, studentId);
    if (rating < 1 || rating > 5) throw ArgumentError('Calificación inválida');
    return decodeReview(
      await _api.call('reviews', 'createReview', {
        'studentId': studentId,
        'coachId': coachId,
        'rating': rating,
        'comment': awsOptionalText(comment),
      }),
    );
  }

  @override
  Future<Review> replyToReview({
    required String reviewId,
    required String coachId,
    required String reply,
  }) async {
    final trimmed = reply.trim();
    if (trimmed.isEmpty || trimmed.length > 1000) {
      throw ArgumentError('Respuesta inválida');
    }
    return decodeReview(
      await _api.call('reviews', 'replyToReview', {
        'reviewId': reviewId,
        'coachId': coachId,
        'reply': trimmed,
      }),
    );
  }
}
