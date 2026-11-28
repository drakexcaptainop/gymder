import '../../domain/services/push_notification_service.dart';

/// Implementación mock sin efectos externos de [PushNotificationService].
class MockPushNotificationService implements PushNotificationService {
  final Map<String, ({String token, PushPlatform platform})> _tokens = {};

  @override
  Future<void> registerToken({
    required String userId,
    required String token,
    required PushPlatform platform,
  }) async {
    final cleanUser = userId.trim();
    final cleanToken = token.trim();
    if (cleanUser.isEmpty || cleanToken.isEmpty) {
      throw ArgumentError('userId y token son obligatorios');
    }
    _tokens[cleanUser] = (token: cleanToken, platform: platform);
  }

  @override
  Future<void> unregisterToken({
    required String userId,
    required String token,
  }) async {
    final current = _tokens[userId];
    if (current != null && current.token == token) {
      _tokens.remove(userId);
    }
  }

  @override
  Future<String?> getRegisteredToken(String userId) async {
    return _tokens[userId]?.token;
  }
}
