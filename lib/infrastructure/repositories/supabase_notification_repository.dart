import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/app_notification.dart';
import '../../domain/repositories/notification_repository.dart';
import '../supabase_chat_support.dart';

class SupabaseNotificationRepository implements NotificationRepository {
  final SupabaseClient client;
  final DateTime Function() clock;
  SupabaseNotificationRepository(this.client, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  AppNotification _map(Map<String, dynamic> r) => AppNotification(
    id: r['id'],
    recipientId: r['recipient_id'],
    type: NotificationType.values.firstWhere(
      (v) => chatSnake(v.name) == r['notification_type'],
    ),
    contactRequestId: r['contact_request_id'],
    reviewId: r['review_id'],
    createdAt: chatDate(r['created_at']),
    readAt: chatOptionalDate(r['read_at']),
  );
  @override
  Future<List<AppNotification>> getNotifications(String recipientId) =>
      chatRequest(() async {
        chatActor(client, recipientId);
        final rows = <Map<String, dynamic>>[];
        const size = 500;
        while (true) {
          final page = await client
              .from('notifications')
              .select()
              .eq('recipient_id', recipientId)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .range(rows.length, rows.length + size - 1);
          rows.addAll(page);
          if (page.length < size) break;
        }
        return rows.map(_map).toList();
      });
  @override
  Future<int> getUnreadCount(String recipientId) => chatRequest(() async {
    chatActor(client, recipientId);
    return await client
        .from('notifications')
        .count(CountOption.exact)
        .eq('recipient_id', recipientId)
        .isFilter('read_at', null);
  });
  @override
  Future<void> markAsRead(String notificationId) => chatRequest(() async {
    final id = chatActor(client);
    await client
        .from('notifications')
        .update({'read_at': clock().toUtc().toIso8601String()})
        .eq('id', notificationId)
        .eq('recipient_id', id)
        .isFilter('read_at', null);
  });
}
