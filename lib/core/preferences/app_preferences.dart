import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias locales de UI del dispositivo (tutorial visto, avisos ya
/// mostrados, ajustes simples). No es estado de negocio: eso vive en los
/// repositorios. Con backend remoto este puerto puede seguir siendo local.
abstract class AppPreferences {
  Future<bool> getBool(String key, {bool defaultValue = false});
  Future<void> setBool(String key, bool value);
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
}

/// Implementación persistente sobre `shared_preferences`.
class SharedAppPreferences implements AppPreferences {
  SharedAppPreferences([SharedPreferencesAsync? store]) : _store = store ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _store;

  @override
  Future<bool> getBool(String key, {bool defaultValue = false}) async => await _store.getBool(key) ?? defaultValue;

  @override
  Future<void> setBool(String key, bool value) => _store.setBool(key, value);

  @override
  Future<String?> getString(String key) => _store.getString(key);

  @override
  Future<void> setString(String key, String value) => _store.setString(key, value);

  @override
  Future<void> remove(String key) => _store.remove(key);
}

/// Implementación en memoria para tests.
class InMemoryAppPreferences implements AppPreferences {
  final Map<String, Object> _values = {};

  @override
  Future<bool> getBool(String key, {bool defaultValue = false}) async => _values[key] as bool? ?? defaultValue;

  @override
  Future<void> setBool(String key, bool value) async => _values[key] = value;

  @override
  Future<String?> getString(String key) async => _values[key] as String?;

  @override
  Future<void> setString(String key, String value) async => _values[key] = value;

  @override
  Future<void> remove(String key) async => _values.remove(key);
}

/// Claves conocidas, para no repetir literales.
abstract final class PrefKeys {
  static const swipeTutorialSeen = 'swipe_tutorial_seen';
  static const chatSafetyNoticeSeen = 'chat_safety_notice_seen';
  static const notificationsEnabled = 'notifications_enabled';
  static const messagePrivacy = 'message_privacy';
  static const coachOnboardingDraft = 'coach_onboarding_draft';

  /// Clave de borrador de onboarding aislada por cuenta de coach (`profiles.id`).
  static String coachOnboardingDraftFor(String profileId) =>
      '${coachOnboardingDraft}_$profileId';
}
