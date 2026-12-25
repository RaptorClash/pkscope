import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/services/secure_secret_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SecureSecretStore & SecretStorage', () {
    late InMemorySecureSecretStore store;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      store = InMemorySecureSecretStore();
      SecretStorage.setInstanceForTesting(store);
    });

    tearDown(() {
      SecretStorage.resetForTesting();
    });

    test('InMemorySecureSecretStore supports write, read, and delete', () async {
      expect(await store.read('k1'), isNull);
      expect(await store.write('k1', 'secret-value'), isTrue);
      expect(await store.read('k1'), equals('secret-value'));
      await store.delete('k1');
      expect(await store.read('k1'), isNull);
    });

    test('InMemorySecureSecretStore handles simulated failures without throwing', () async {
      final failingStore = InMemorySecureSecretStore(
        simulateReadFailure: true,
        simulateWriteFailure: true,
        simulateDeleteFailure: true,
      );

      expect(await failingStore.read('k1'), isNull);
      expect(await failingStore.write('k1', 'val'), isFalse);
      await failingStore.delete('k1');
    });

    test('readWithLegacyMigration returns secure value and deletes lingering legacy key', () async {
      await store.write('googleClientSecret', 'secure_secret');
      SharedPreferences.setMockInitialValues({
        'googleClientSecret': 'old_plaintext_secret',
      });
      final prefs = await SharedPreferences.getInstance();

      final result = await SecretStorage.readWithLegacyMigration(
        key: 'googleClientSecret',
        prefs: prefs,
      );

      expect(result, equals('secure_secret'));
      expect(prefs.containsKey('googleClientSecret'), isFalse);
      expect(await store.read('googleClientSecret'), equals('secure_secret'));
    });

    test('readWithLegacyMigration migrates legacy String value and removes plaintext key', () async {
      SharedPreferences.setMockInitialValues({
        'drive_access_token': 'legacy_access_tok',
      });
      final prefs = await SharedPreferences.getInstance();

      final result = await SecretStorage.readWithLegacyMigration(
        key: 'drive_access_token',
        prefs: prefs,
      );

      expect(result, equals('legacy_access_tok'));
      expect(await store.read('drive_access_token'), equals('legacy_access_tok'));
      expect(prefs.containsKey('drive_access_token'), isFalse);
    });

    test('readWithLegacyMigration migrates legacy int value (drive_expiry) and removes plaintext key', () async {
      SharedPreferences.setMockInitialValues({
        'drive_expiry': 1700000000000,
      });
      final prefs = await SharedPreferences.getInstance();

      final result = await SecretStorage.readWithLegacyMigration(
        key: 'drive_expiry',
        prefs: prefs,
      );

      expect(result, equals('1700000000000'));
      expect(await store.read('drive_expiry'), equals('1700000000000'));
      expect(prefs.containsKey('drive_expiry'), isFalse);
    });

    test('readWithLegacyMigration keeps legacy key when secure write fails', () async {
      final failingStore = InMemorySecureSecretStore(simulateWriteFailure: true);
      SharedPreferences.setMockInitialValues({
        'googleClientSecret': 'legacy_secret',
      });
      final prefs = await SharedPreferences.getInstance();

      final result = await SecretStorage.readWithLegacyMigration(
        key: 'googleClientSecret',
        prefs: prefs,
        store: failingStore,
      );

      expect(result, equals('legacy_secret'));
      expect(prefs.getString('googleClientSecret'), equals('legacy_secret'));
    });

    test('readWithLegacyMigration handles read failure without throwing', () async {
      final failingStore = InMemorySecureSecretStore(simulateReadFailure: true);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final result = await SecretStorage.readWithLegacyMigration(
        key: 'drive_access_token',
        prefs: prefs,
        store: failingStore,
      );

      expect(result, isNull);
    });
  });
}
