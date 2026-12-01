import '../../domain/services/push_notification_service.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsPushNotificationService implements PushNotificationService {
  AwsPushNotificationService(this._api);

  final AwsApiClient _api;

  @override
  Future<void> registerToken({
    required String userId,
    required String token,
    required PushPlatform platform,
  }) async {
    await requireAwsActor(_api, userId);
    if (token.trim().isEmpty) throw ArgumentError('Token obligatorio');
    await _api.call('push', 'registerToken', {
      'userId': userId,
      'token': token.trim(),
      'platform': platform.name,
    });
  }

  @override
  Future<void> unregisterToken({
    required String userId,
    required String token,
  }) async {
    await requireAwsActor(_api, userId);
    await _api.call('push', 'unregisterToken', {
      'userId': userId,
      'token': token,
    });
  }

  @override
  Future<String?> getRegisteredToken(String userId) async {
    await requireAwsActor(_api, userId);
    return awsNullable(
      await _api.call('push', 'getRegisteredToken', {'userId': userId}),
      awsString,
    );
  }
}
