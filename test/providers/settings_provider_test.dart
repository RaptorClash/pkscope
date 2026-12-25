import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/services/secure_secret_store.dart';
import 'package:pkscope/i18n/strings.g.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsProvider Unit Tests', () {
    late InMemorySecureSecretStore secretStore;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      secretStore = InMemorySecureSecretStore();
      SecretStorage.setInstanceForTesting(secretStore);
    });

    tearDown(() {
      SecretStorage.resetForTesting();
    });

    test('Initialisiert mit Standardwerten wenn SharedPreferences leer sind', () async {
      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(provider.googleClientId, isEmpty);
      expect(provider.googleClientSecret, isEmpty);
      expect(provider.autoSyncEnabled, isFalse);
      expect(provider.themeMode, equals(ThemeMode.system));
      expect(provider.currentLanguage, isIn(['de', 'en']));
    });

    test('Liest existierende Werte aus SharedPreferences und SecureSecretStore korrekt aus', () async {
      await secretStore.write('googleClientSecret', 'test_secret_456');
      SharedPreferences.setMockInitialValues({
        'googleClientId': 'test_client_id_123',
        'autoSyncEnabled': true,
        'language': 'de',
        'themeMode': 'dark',
      });

      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(provider.googleClientId, equals('test_client_id_123'));
      expect(provider.googleClientSecret, equals('test_secret_456'));
      expect(provider.autoSyncEnabled, isTrue);
      expect(provider.currentLanguage, equals('de'));
      expect(LocaleSettings.currentLocale, equals(AppLocale.de));
      expect(provider.themeMode, equals(ThemeMode.dark));
    });

    test('Migriert altes Klartext-googleClientSecret automatisch in SecureSecretStore', () async {
      SharedPreferences.setMockInitialValues({
        'googleClientId': 'test_client_id_123',
        'googleClientSecret': 'legacy_secret_789',
      });

      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(provider.googleClientSecret, equals('legacy_secret_789'));
      expect(await secretStore.read('googleClientSecret'), equals('legacy_secret_789'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('googleClientSecret'), isFalse);
    });

    test('Storage-Fehler beim Laden crasht SettingsProvider nicht', () async {
      final failingStore = InMemorySecureSecretStore(
        simulateReadFailure: true,
        simulateWriteFailure: true,
      );
      SecretStorage.setInstanceForTesting(failingStore);
      SharedPreferences.setMockInitialValues({});

      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(provider.googleClientSecret, isEmpty);
    });

    test('Liest altes int-basiertes themeMode Format (1=light, 2=dark)', () async {
      SharedPreferences.setMockInitialValues({
        'themeMode': 1,
      });

      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(provider.themeMode, equals(ThemeMode.light));
    });

    test('setGoogleClientId speichert Wert und benachrichtigt Listener', () async {
      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      bool notified = false;
      provider.addListener(() => notified = true);

      await provider.setGoogleClientId('new_id');
      expect(provider.googleClientId, equals('new_id'));
      expect(notified, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('googleClientId'), equals('new_id'));
    });

    test('setAutoSyncEnabled speichert Wert und benachrichtigt Listener', () async {
      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      bool notified = false;
      provider.addListener(() => notified = true);

      await provider.setAutoSyncEnabled(true);
      expect(provider.autoSyncEnabled, isTrue);
      expect(notified, isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('autoSyncEnabled'), isTrue);
    });

    test('setGoogleClientSecret speichert in SecureSecretStore und nicht in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'googleClientSecret': 'old_plain',
      });
      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      bool notified = false;
      provider.addListener(() => notified = true);

      await provider.setGoogleClientSecret('secret_xyz');
      expect(provider.googleClientSecret, equals('secret_xyz'));
      expect(notified, isTrue);

      expect(await secretStore.read('googleClientSecret'), equals('secret_xyz'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('googleClientSecret'), isFalse);
    });

    test('setGoogleClientSecret mit leerem String löscht Wert aus SecureSecretStore', () async {
      await secretStore.write('googleClientSecret', 'to_delete');
      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      await provider.setGoogleClientSecret('');
      expect(provider.googleClientSecret, isEmpty);
      expect(await secretStore.read('googleClientSecret'), isNull);
    });

    test('setLanguage aktualisiert currentLanguage und LocaleSettings', () async {
      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      provider.setLanguage('de');
      await Future.delayed(const Duration(milliseconds: 50));
      expect(provider.currentLanguage, equals('de'));
      expect(LocaleSettings.currentLocale, equals(AppLocale.de));

      provider.setLanguage('en');
      await Future.delayed(const Duration(milliseconds: 50));
      expect(provider.currentLanguage, equals('en'));
      expect(LocaleSettings.currentLocale, equals(AppLocale.en));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('language'), equals('en'));
    });

    test('toggleTheme schaltet zwischen dark und light Mode um', () async {
      SharedPreferences.setMockInitialValues({'themeMode': 'dark'});
      final provider = SettingsProvider();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(provider.themeMode, equals(ThemeMode.dark));

      provider.toggleTheme();
      await Future.delayed(const Duration(milliseconds: 50));
      expect(provider.themeMode, equals(ThemeMode.light));

      provider.toggleTheme();
      await Future.delayed(const Duration(milliseconds: 50));
      expect(provider.themeMode, equals(ThemeMode.dark));
    });
  });
}
