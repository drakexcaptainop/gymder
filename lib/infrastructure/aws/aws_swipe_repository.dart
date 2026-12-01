import '../../domain/models/coach.dart';
import '../../domain/models/swipe.dart';
import '../../domain/repositories/swipe_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsSwipeRepository implements SwipeRepository {
  AwsSwipeRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<SwipeResult> recordSwipe({
    required String studentId,
    required String coachId,
    required SwipeType type,
    required String sessionId,
    String? message,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) async {
    await requireAwsActor(_api, studentId);
    final swipeType = switch (type.name) {
      'like' || 'favorite' => 'favorite',
      'pass' => 'pass',
      _ => throw ArgumentError('Tipo de swipe inválido'),
    };
    return decodeSwipeResult(
      await _api.call('swipes', 'recordSwipe', {
        'studentId': studentId,
        'coachId': coachId,
        'type': swipeType,
        'sessionId': sessionId,
        'message': message,
        'inquiredPlanId': inquiredPlanId,
        'inquiredPlanTitle': inquiredPlanTitle,
      }),
    );
  }

  @override
  Future<Swipe?> undoLastSwipe({
    required String studentId,
    required String sessionId,
  }) async {
    await requireAwsActor(_api, studentId);
    return awsNullable(
      await _api.call('swipes', 'undoLastSwipe', {
        'studentId': studentId,
        'sessionId': sessionId,
      }),
      decodeSwipe,
    );
  }

  @override
  Future<List<Swipe>> getSessionSwipes({
    required String studentId,
    required String sessionId,
  }) async {
    await requireAwsActor(_api, studentId);
    return awsList(
      await _api.call('swipes', 'getSessionSwipes', {
        'studentId': studentId,
        'sessionId': sessionId,
      }),
      decodeSwipe,
    );
  }

  @override
  Future<Set<String>> getSeenCoachIds({
    required String studentId,
    required String sessionId,
  }) async {
    await requireAwsActor(_api, studentId);
    return awsList(
      await _api.call('swipes', 'getSeenCoachIds', {
        'studentId': studentId,
        'sessionId': sessionId,
      }),
      awsString,
    ).toSet();
  }

  @override
  Future<List<Coach>> getPassedCoaches(String studentId) async {
    await requireAwsActor(_api, studentId);
    return awsList(
      await _api.call('swipes', 'getPassedCoaches', {'studentId': studentId}),
      decodeCoach,
    );
  }

  @override
  Future<void> resetPassedCoaches({
    required String studentId,
    required String sessionId,
  }) async {
    await requireAwsActor(_api, studentId);
    await _api.call('swipes', 'resetPassedCoaches', {
      'studentId': studentId,
      'sessionId': sessionId,
    });
  }

  @override
  Future<SwipeLimits> getSwipeLimits({
    required String studentId,
    required String sessionId,
  }) async {
    await requireAwsActor(_api, studentId);
    return decodeSwipeLimits(
      await _api.call('swipes', 'getSwipeLimits', {
        'studentId': studentId,
        'sessionId': sessionId,
      }),
    );
  }
}
