import 'package:shared_preferences/shared_preferences.dart';

abstract interface class AwsAuthStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class AwsPreferencesAuthStore implements AwsAuthStore {
  late final _preferences = SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _preferences.getString(key);

  @override
  Future<void> write(String key, String? value) => value == null
      ? _preferences.remove(key)
      : _preferences.setString(key, value);
}
