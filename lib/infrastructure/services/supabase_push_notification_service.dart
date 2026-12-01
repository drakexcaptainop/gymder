import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/services/push_notification_service.dart';
import '../supabase_chat_support.dart';

class SupabasePushNotificationService implements PushNotificationService {
  final SupabaseClient client;
  SupabasePushNotificationService(this.client);
  @override
  Future<void> registerToken({
    required String userId,
    required String token,
    required PushPlatform platform,
  }) => chatRequest(() async {
    chatActor(client, userId);
    token = token.trim();
    if (token.isEmpty) throw ArgumentError('Token obligatorio');
    await client.from('device_push_tokens').upsert({
      'user_id': userId,
      'token': token,
      'platform': platform.name,
    }, onConflict: 'user_id,token');
  });
  @override
  Future<void> unregisterToken({
    required String userId,
    required String token,
  }) => chatRequest(() async {
    chatActor(client, userId);
    await client
        .from('device_push_tokens')
        .delete()
        .eq('user_id', userId)
        .eq('token', token);
  });
  @override
  Future<String?> getRegisteredToken(String userId) => chatRequest(() async {
    chatActor(client, userId);
    final rows = await client
        .from('device_push_tokens')
        .select('token')
        .eq('user_id', userId)
        .order('updated_at', ascending: false)
        .order('token', ascending: true)
        .limit(1);
    return rows.isEmpty ? null : rows.first['token'] as String;
  });
}
