import '../../domain/models/app_notification.dart';
import '../../domain/repositories/notification_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsNotificationRepository implements NotificationRepository {
  AwsNotificationRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<List<AppNotification>> getNotifications(String recipientId) async {
    await requireAwsActor(_api, recipientId);
    return awsList(
      await _api.call('notifications', 'getNotifications', {
        'recipientId': recipientId,
      }),
      decodeAppNotification,
    );
  }

  @override
  Future<int> getUnreadCount(String recipientId) async {
    await requireAwsActor(_api, recipientId);
    return awsInt(
      await _api.call('notifications', 'getUnreadCount', {
        'recipientId': recipientId,
      }),
    );
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await requireAwsActor(_api);
    await _api.call('notifications', 'markAsRead', {
      'notificationId': notificationId,
    });
  }
}
