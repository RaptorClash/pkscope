import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abstraction over OS-backed encrypted credential storage (Android Keystore,
/// Windows DPAPI, macOS Keychain, Linux libsecret).
abstract interface class SecureSecretStore {
  /// Reads the value associated with [key], or returns `null` if absent or unreadable.
  Future<String?> read(String key);

  /// Persists [value] under [key]. Returns `true` on success and `false` if
  /// the underlying platform storage failed.
  Future<bool> write(String key, String value);

  /// Deletes any value stored under [key].
  Future<void> delete(String key);
}

/// Production [SecureSecretStore] backed by [FlutterSecureStorage].
///
/// All platform exceptions (e.g. missing Linux keyring daemon, corrupted
/// keystore after backup restore, or unmocked widget tests) are caught so
/// app startup and background sync never crash.
class FlutterSecureSecretStore implements SecureSecretStore {
  final FlutterSecureStorage _storage;

  const FlutterSecureSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      debugPrint('SecureSecretStore.read($key) failed: $e');
      return null;
    }
  }

  @override
  Future<bool> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      return true;
    } catch (e) {
      debugPrint('SecureSecretStore.write($key) failed: $e');
      return false;
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      debugPrint('SecureSecretStore.delete($key) failed: $e');
    }
  }
}

/// Deterministic in-memory [SecureSecretStore] for unit and integration tests.
class InMemorySecureSecretStore implements SecureSecretStore {
  final Map<String, String> _data = {};

  final bool simulateReadFailure;
  final bool simulateWriteFailure;
  final bool simulateDeleteFailure;

  InMemorySecureSecretStore({
    this.simulateReadFailure = false,
    this.simulateWriteFailure = false,
    this.simulateDeleteFailure = false,
  });

  /// Read-only snapshot of currently stored key/value pairs.
  Map<String, String> get snapshot => Map.unmodifiable(_data);

  @override
  Future<String?> read(String key) async {
    if (simulateReadFailure) return null;
    return _data[key];
  }

  @override
  Future<bool> write(String key, String value) async {
    if (simulateWriteFailure) return false;
    _data[key] = value;
    return true;
  }

  @override
  Future<void> delete(String key) async {
    if (simulateDeleteFailure) return;
    _data.remove(key);
  }
}

/// Central holder for the active [SecureSecretStore] and legacy migration logic.
class SecretStorage {
  SecretStorage._();

  static SecureSecretStore _instance = const FlutterSecureSecretStore();

  /// Active global [SecureSecretStore] instance.
  static SecureSecretStore get instance => _instance;

  /// Replaces the global [SecureSecretStore] instance for testing.
  @visibleForTesting
  static void setInstanceForTesting(SecureSecretStore store) {
    _instance = store;
  }

  /// Restores the default [FlutterSecureSecretStore] instance.
  @visibleForTesting
  static void resetForTesting() {
    _instance = const FlutterSecureSecretStore();
  }

  /// Reads [key] from [store] (defaulting to [instance]), seamlessly migrating
  /// any legacy plaintext value found in [prefs].
  ///
  /// The legacy key in [prefs] is only removed once the encrypted write succeeds
  /// (or when a non-empty encrypted value already exists).
  static Future<String?> readWithLegacyMigration({
    required String key,
    required SharedPreferences prefs,
    SecureSecretStore? store,
  }) async {
    final effectiveStore = store ?? _instance;

    final secureValue = await effectiveStore.read(key);
    if (secureValue != null && secureValue.isNotEmpty) {
      if (prefs.containsKey(key)) {
        await prefs.remove(key);
      }
      return secureValue;
    }

    final legacyRaw = prefs.get(key);
    if (legacyRaw == null) return null;

    final legacyValue = legacyRaw.toString();
    if (legacyValue.isEmpty) {
      await prefs.remove(key);
      return null;
    }

    final saved = await effectiveStore.write(key, legacyValue);
    if (saved) {
      await prefs.remove(key);
    }
    return legacyValue;
  }
}
