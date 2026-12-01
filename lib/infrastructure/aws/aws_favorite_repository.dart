import '../../domain/models/coach.dart';
import '../../domain/repositories/favorite_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsFavoriteRepository implements FavoriteRepository {
  AwsFavoriteRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<void> addFavorite({
    required String studentId,
    required String coachId,
  }) async {
    await requireAwsActor(_api, studentId);
    await _api.call('favorites', 'addFavorite', {
      'studentId': studentId,
      'coachId': coachId,
    });
  }

  @override
  Future<void> removeFavorite({
    required String studentId,
    required String coachId,
  }) async {
    await requireAwsActor(_api, studentId);
    await _api.call('favorites', 'removeFavorite', {
      'studentId': studentId,
      'coachId': coachId,
    });
  }

  @override
  Future<bool> isFavorite({
    required String studentId,
    required String coachId,
  }) async {
    await requireAwsActor(_api, studentId);
    return awsBool(
      await _api.call('favorites', 'isFavorite', {
        'studentId': studentId,
        'coachId': coachId,
      }),
    );
  }

  @override
  Future<List<Coach>> getFavoriteCoaches(String studentId) async {
    await requireAwsActor(_api, studentId);
    return awsList(
      await _api.call('favorites', 'getFavoriteCoaches', {
        'studentId': studentId,
      }),
      decodeCoach,
    );
  }
}
