import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small choices kept on this device: the language, whether the first-time
/// guide was seen, and where notifications stand.
///
/// They share the storage the session uses (see `session_store.dart`)
/// because the app already has it, not because they are secret. Reading or
/// writing never throws: a choice that cannot be kept is only asked again.
class AppPreferences {
  const AppPreferences();

  static const language = 'kubo.language';

  /// Set once the app has asked to send notifications; see
  /// `PushNotifications`.
  static const pushAsked = 'kubo.push_asked';

  /// 'yes' while the server may be notifying this phone.
  static const pushRegistered = 'kubo.push_registered';

  /// Set once an account has seen the guide; see `GuidePage`.
  static String guideSeen(int userId) => 'kubo.guide_seen.$userId';

  /// Tests replace it with a [MemoryPreferences].
  static AppPreferences instance = const AppPreferences();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key).timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('Could not read $key: $error');
      return null;
    }
  }

  /// Whether [key] was never written. False when storage cannot be read:
  /// better not to show a first-time screen than to show it on every launch.
  Future<bool> isUnset(String key) async {
    try {
      return await _storage.read(key: key).timeout(const Duration(seconds: 3)) == null;
    } catch (error) {
      debugPrint('Could not read $key: $error');
      return false;
    }
  }

  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (error) {
      debugPrint('Could not save $key: $error');
    }
  }
}

/// Choices kept only for the life of the process.
class MemoryPreferences extends AppPreferences {
  MemoryPreferences([Map<String, String>? values]) : values = {...?values};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<bool> isUnset(String key) async => !values.containsKey(key);

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}
