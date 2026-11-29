/// Plataforma del token de notificaciones push.
enum PushPlatform { ios, android }

typedef DevicePushToken = ({String token, PushPlatform platform});

/// Adaptador del dispositivo que obtiene el token de APNs o FCM.
abstract interface class DevicePushTokenSource {
  Future<DevicePushToken?> currentToken();
}

/// Puerto de registro de tokens push (APNs en iOS / FCM en Android).
/// Supabase: tabla `device_push_tokens` (UPSERT / DELETE por `user_id`, `token`)
/// + Edge Function de envío hacia APNs / FCM.
abstract class PushNotificationService {
  /// Registra o renueva el token de notificaciones push del dispositivo.
  Future<void> registerToken({
    required String userId,
    required String token,
    required PushPlatform platform,
  });

  /// Revoca el token (por ejemplo, al cerrar sesión).
  Future<void> unregisterToken({required String userId, required String token});

  /// Devuelve el último token registrado para [userId], si existe.
  Future<String?> getRegisteredToken(String userId);
}
