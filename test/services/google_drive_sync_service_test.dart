import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/services/google_drive_sync_service.dart';
import 'package:pkscope/services/secure_secret_store.dart';
import 'package:pkscope/utils/app_environment.dart';

class _ClosingTrackingAuthClient extends http.BaseClient
    implements AuthClient {
  int closeCalls = 0;

  @override
  AccessCredentials get credentials => AccessCredentials(
        AccessToken(
          'Bearer',
          'old_access',
          DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
        'old_refresh',
        [drive.DriveApi.driveAppdataScope],
      );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      throw UnimplementedError();

  @override
  void close() {
    closeCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GoogleDriveSyncService Tests', () {
    late GoogleDriveSyncService syncService;
    late InMemorySecureSecretStore secretStore;

    setUp(() {
      LocaleSettings.setLocaleSync(AppLocale.en);
      SharedPreferences.setMockInitialValues({});
      secretStore = InMemorySecureSecretStore();
      SecretStorage.setInstanceForTesting(secretStore);
      syncService = GoogleDriveSyncService.instance;
      syncService.resetForTesting();
      syncService.setSecretStoreForTesting(secretStore);
    });

    tearDown(() async {
      AppEnvironment.resetForTesting();
      await syncService.signOut();
      syncService.resetForTesting();
      SecretStorage.resetForTesting();
    });

    AuthClient buildMockAuthClient(
      Future<http.Response> Function(http.Request request) handler,
    ) {
      final creds = AccessCredentials(
        AccessToken(
          'Bearer',
          'dummy_access',
          DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
        'dummy_refresh',
        [drive.DriveApi.driveAppdataScope],
      );
      return authenticatedClient(MockClient(handler), creds);
    }

    Future<int> findFreePort() async {
      final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final port = s.port;
      await s.close(force: true);
      return port;
    }

    test('Initialzustand: Nicht eingeloggt', () {
      expect(syncService.isSignedIn, isFalse);
    });

    group('PKCE & OAuth2 State Helpers', () {
      test('deriveCodeChallenge matches RFC 7636 Appendix B test vector', () {
        const verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
        const expected = 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM';
        expect(
          GoogleDriveSyncService.deriveCodeChallenge(verifier),
          equals(expected),
        );
      });

      test('generateCodeVerifier returns 43-char URL-safe unpadded random strings', () {
        final v1 = GoogleDriveSyncService.generateCodeVerifier();
        final v2 = GoogleDriveSyncService.generateCodeVerifier();
        expect(v1.length, equals(43));
        expect(v1, matches(RegExp(r'^[A-Za-z0-9\-_]+$')));
        expect(v1, isNot(equals(v2)));
      });

      test('generateOAuthState returns 43-char URL-safe unpadded random strings', () {
        final s1 = GoogleDriveSyncService.generateOAuthState();
        final s2 = GoogleDriveSyncService.generateOAuthState();
        expect(s1.length, equals(43));
        expect(s1, matches(RegExp(r'^[A-Za-z0-9\-_]+$')));
        expect(s1, isNot(equals(s2)));
      });

      test('constantTimeEquals handles equal, unequal, length mismatch and empty', () {
        expect(GoogleDriveSyncService.constantTimeEquals('abc', 'abc'), isTrue);
        expect(GoogleDriveSyncService.constantTimeEquals('', ''), isTrue);
        expect(GoogleDriveSyncService.constantTimeEquals('abc', 'abd'), isFalse);
        expect(GoogleDriveSyncService.constantTimeEquals('abc', 'abcd'), isFalse);
        expect(GoogleDriveSyncService.constantTimeEquals('a', ''), isFalse);
      });
    });

    group('Hardened Loopback OAuth2 signIn', () {
      HttpOverrides? previousHttpOverrides;

      setUp(() {
        previousHttpOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
      });

      tearDown(() {
        HttpOverrides.global = previousHttpOverrides;
      });

      test('Happy path sends PKCE S256 & state, validates callback, serves HTML, stores encrypted tokens', () async {
        final port = await findFreePort();
        Uri? capturedAuthUri;
        http.Response? callbackResponse;
        Map<String, String>? tokenBody;

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((request) async {
            if (request.url.host == 'oauth2.googleapis.com' &&
                request.url.path == '/token') {
              tokenBody = Uri.splitQueryString(request.body);
              return http.Response(
                jsonEncode({
                  'access_token': 'acc_secure_123',
                  'refresh_token': 'ref_secure_456',
                  'expires_in': 3600,
                  'token_type': 'Bearer',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('unexpected', 500);
          }),
        );

        syncService.setLaunchUrlForTesting((uri) async {
          capturedAuthUri = uri;
          final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
          final state = uri.queryParameters['state']!;
          callbackResponse = await http.get(
            redirectUri.replace(queryParameters: {'code': 'auth_code_99', 'state': state}),
          );
          return true;
        });

        final result = await syncService.signIn(
          'client_id_abc',
          'client_secret_xyz',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 5),
        );

        expect(result, equals('OK'));
        expect(syncService.isSignedIn, isTrue);

        // Verify auth URL contains PKCE + state + exact loopback URI
        expect(capturedAuthUri, isNotNull);
        final params = capturedAuthUri!.queryParameters;
        expect(params['code_challenge_method'], equals('S256'));
        expect(params['code_challenge'], isNotEmpty);
        expect(params['state'], isNotEmpty);
        expect(params['redirect_uri'], equals('http://127.0.0.1:$port'));

        // Verify token exchange includes matching code_verifier & redirect_uri
        expect(tokenBody, isNotNull);
        expect(tokenBody!['code'], equals('auth_code_99'));
        expect(tokenBody!['client_id'], equals('client_id_abc'));
        expect(tokenBody!['client_secret'], equals('client_secret_xyz'));
        expect(tokenBody!['redirect_uri'], equals('http://127.0.0.1:$port'));
        expect(
          GoogleDriveSyncService.deriveCodeChallenge(tokenBody!['code_verifier']!),
          equals(params['code_challenge']),
        );

        // Verify localized UTF-8 HTML callback page
        expect(callbackResponse!.statusCode, equals(200));
        expect(callbackResponse!.headers['content-type'], contains('text/html'));
        expect(callbackResponse!.headers['content-type'], contains('utf-8'));
        expect(callbackResponse!.body, contains(t.oauth_callback_success_title));

        // Verify encrypted storage (NOT plaintext SharedPreferences)
        expect(await secretStore.read(GoogleDriveSyncService.accessTokenKey), equals('acc_secure_123'));
        expect(await secretStore.read(GoogleDriveSyncService.refreshTokenKey), equals('ref_secure_456'));
        expect(await secretStore.read(GoogleDriveSyncService.expiryKey), isNotNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.containsKey('drive_access_token'), isFalse);
        expect(prefs.containsKey('drive_refresh_token'), isFalse);
        expect(prefs.containsKey('drive_expiry'), isFalse);
      });

      test('ignores /favicon.ico (returns 404) without aborting callback flow', () async {
        final port = await findFreePort();
        http.Response? faviconResp;
        http.Response? callbackResp;

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((request) async {
            return http.Response(
              jsonEncode({
                'access_token': 'acc_fav',
                'refresh_token': 'ref_fav',
                'expires_in': 3600,
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );

        syncService.setLaunchUrlForTesting((uri) async {
          final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
          faviconResp = await http.get(redirectUri.replace(path: '/favicon.ico'));
          callbackResp = await http.get(
            redirectUri.replace(
              queryParameters: {
                'code': 'valid_after_favicon',
                'state': uri.queryParameters['state']!,
              },
            ),
          );
          return true;
        });

        final result = await syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 5),
        );

        expect(faviconResp!.statusCode, equals(404));
        expect(callbackResp!.statusCode, equals(200));
        expect(result, equals('OK'));
      });

      test('rejects invalid state with 400 HTML and never calls token endpoint', () async {
        final port = await findFreePort();
        bool tokenCalled = false;
        http.Response? callbackResp;

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((request) async {
            tokenCalled = true;
            return http.Response('{}', 200);
          }),
        );

        syncService.setLaunchUrlForTesting((uri) async {
          final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
          callbackResp = await http.get(
            redirectUri.replace(
              queryParameters: {'code': 'stolen_code', 'state': 'wrong_state'},
            ),
          );
          return true;
        });

        final result = await syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 5),
        );

        expect(tokenCalled, isFalse);
        expect(callbackResp!.statusCode, equals(400));
        expect(callbackResp!.body, contains(t.oauth_callback_state_error_title));
        expect(result, equals(t.oauth_state_mismatch));
        expect(syncService.isSignedIn, isFalse);
      });

      test('rejects missing state with 400 HTML and never calls token endpoint', () async {
        final port = await findFreePort();
        bool tokenCalled = false;
        http.Response? callbackResp;

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((request) async {
            tokenCalled = true;
            return http.Response('{}', 200);
          }),
        );

        syncService.setLaunchUrlForTesting((uri) async {
          final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
          callbackResp = await http.get(
            redirectUri.replace(queryParameters: {'code': 'stolen_code'}),
          );
          return true;
        });

        final result = await syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 5),
        );

        expect(tokenCalled, isFalse);
        expect(callbackResp!.statusCode, equals(400));
        expect(result, equals(t.oauth_state_mismatch));
      });

      test('handles OAuth error=access_denied with localized cancelled message', () async {
        final port = await findFreePort();
        bool tokenCalled = false;
        http.Response? callbackResp;

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((request) async {
            tokenCalled = true;
            return http.Response('{}', 200);
          }),
        );

        syncService.setLaunchUrlForTesting((uri) async {
          final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
          callbackResp = await http.get(
            redirectUri.replace(
              queryParameters: {
                'error': 'access_denied',
                'state': uri.queryParameters['state']!,
              },
            ),
          );
          return true;
        });

        final result = await syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 5),
        );

        expect(tokenCalled, isFalse);
        expect(callbackResp!.statusCode, equals(400));
        expect(callbackResp!.body, contains(t.oauth_callback_cancelled_title));
        expect(result, equals(t.oauth_cancelled));
      });

      test('handles non-cancel OAuth error with localized google_rejected message', () async {
        final port = await findFreePort();
        bool tokenCalled = false;
        http.Response? callbackResp;

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((request) async {
            tokenCalled = true;
            return http.Response('{}', 200);
          }),
        );

        syncService.setLaunchUrlForTesting((uri) async {
          final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
          callbackResp = await http.get(
            redirectUri.replace(
              queryParameters: {
                'error': 'redirect_uri_mismatch',
                'error_description': 'Bad redirect',
                'state': uri.queryParameters['state']!,
              },
            ),
          );
          return true;
        });

        final result = await syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 5),
        );

        expect(tokenCalled, isFalse);
        expect(callbackResp!.statusCode, equals(400));
        expect(callbackResp!.body, contains(t.oauth_callback_error_title));
        expect(result, equals(t.oauth_google_rejected(details: 'Bad redirect')));
      });

      test('rejects OAuth error callback with invalid state as state mismatch', () async {
        final port = await findFreePort();
        bool tokenCalled = false;
        http.Response? callbackResp;

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((request) async {
            tokenCalled = true;
            return http.Response('{}', 200);
          }),
        );

        syncService.setLaunchUrlForTesting((uri) async {
          final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
          callbackResp = await http.get(
            redirectUri.replace(
              queryParameters: {
                'error': 'access_denied',
                'state': 'wrong_state',
              },
            ),
          );
          return true;
        });

        final result = await syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 5),
        );

        expect(tokenCalled, isFalse);
        expect(callbackResp!.statusCode, equals(400));
        expect(callbackResp!.body, contains(t.oauth_callback_state_error_title));
        expect(result, equals(t.oauth_state_mismatch));
      });

      test('timeout closes loopback server and releases port immediately', () async {
        final port = await findFreePort();

        syncService.setLaunchUrlForTesting((uri) async {
          return true; // Simulate user closing browser without replying
        });

        final result = await syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(milliseconds: 150),
        );

        expect(result, equals(t.oauth_timeout));

        // Verify port is immediately re-bindable after timeout
        final rebound = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
        await rebound.close(force: true);
      });

      test('falls back to ephemeral port when preferredPort is occupied', () async {
        final blocker = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final occupiedPort = blocker.port;
        int? usedPort;
        String? tokenRedirectUri;

        try {
          syncService.setHttpClientFactoryForTesting(
            () => MockClient((request) async {
              final body = Uri.splitQueryString(request.body);
              tokenRedirectUri = body['redirect_uri'];
              return http.Response(
                jsonEncode({
                  'access_token': 'acc_fb',
                  'refresh_token': 'ref_fb',
                  'expires_in': 3600,
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }),
          );

          syncService.setLaunchUrlForTesting((uri) async {
            final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
            usedPort = redirectUri.port;
            await http.get(
              redirectUri.replace(
                queryParameters: {
                  'code': 'fallback_code',
                  'state': uri.queryParameters['state']!,
                },
              ),
            );
            return true;
          });

          final result = await syncService.signIn(
            'cid',
            'csec',
            preferredPort: occupiedPort,
            callbackTimeout: const Duration(seconds: 5),
          );

          expect(result, equals('OK'));
          expect(usedPort, isNotNull);
          expect(usedPort, isNot(equals(occupiedPort)));
          expect(tokenRedirectUri, equals('http://127.0.0.1:$usedPort'));
        } finally {
          await blocker.close(force: true);
        }
      });

      test('repeated signIn closes prior open loopback server cleanly', () async {
        final port = await findFreePort();
        final firstLaunched = Completer<void>();

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((request) async {
            return http.Response(
              jsonEncode({
                'access_token': 'acc_second',
                'refresh_token': 'ref_second',
                'expires_in': 3600,
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );

        int launchCount = 0;
        syncService.setLaunchUrlForTesting((uri) async {
          launchCount++;
          if (launchCount == 1) {
            firstLaunched.complete();
            return true;
          }
          final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
          await http.get(
            redirectUri.replace(
              queryParameters: {
                'code': 'second_code',
                'state': uri.queryParameters['state']!,
              },
            ),
          );
          return true;
        });

        final firstFuture = syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 10),
        );
        await firstLaunched.future;

        final secondResult = await syncService.signIn(
          'cid',
          'csec',
          preferredPort: port,
          callbackTimeout: const Duration(seconds: 5),
        );
        final firstResult = await firstFuture;

        expect(secondResult, equals('OK'));
        expect(firstResult, isNot(equals('OK')));
      });
    });

    test('restoreSignIn schlägt fehl, wenn keine Tokens gespeichert sind', () async {
      bool restored = await syncService.restoreSignIn(
        'test_client_id',
        'test_secret',
      );
      expect(restored, isFalse);
      expect(syncService.isSignedIn, isFalse);
    });

    test('restoreSignIn schlägt fehl bei fehlender Client-ID', () async {
      await secretStore.write('drive_access_token', 'dummy_access');
      await secretStore.write('drive_refresh_token', 'dummy_refresh');
      await secretStore.write(
        'drive_expiry',
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch.toString(),
      );

      bool restored = await syncService.restoreSignIn('', 'test_secret');
      expect(restored, isFalse);
    });

    test('restoreSignIn stellt Session aus SecureSecretStore erfolgreich wieder her', () async {
      await secretStore.write('drive_access_token', 'dummy_access');
      await secretStore.write('drive_refresh_token', 'dummy_refresh');
      await secretStore.write(
        'drive_expiry',
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch.toString(),
      );

      bool restored = await syncService.restoreSignIn(
        'test_client_id',
        'test_secret',
      );

      expect(restored, isTrue);
      expect(syncService.isSignedIn, isTrue);
    });

    test('restoreSignIn migriert legacy Tokens aus SharedPreferences in SecureSecretStore', () async {
      final expiry = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch;
      SharedPreferences.setMockInitialValues({
        'drive_access_token': 'legacy_acc',
        'drive_refresh_token': 'legacy_ref',
        'drive_expiry': expiry,
      });

      final restored = await syncService.restoreSignIn(
        'test_client_id',
        'test_secret',
      );

      expect(restored, isTrue);
      expect(syncService.isSignedIn, isTrue);
      expect(await secretStore.read('drive_access_token'), equals('legacy_acc'));
      expect(await secretStore.read('drive_refresh_token'), equals('legacy_ref'));
      expect(await secretStore.read('drive_expiry'), equals(expiry.toString()));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('drive_access_token'), isFalse);
      expect(prefs.containsKey('drive_refresh_token'), isFalse);
      expect(prefs.containsKey('drive_expiry'), isFalse);
    });

    test('autoRefreshingClient persists refreshed credentials to SecureSecretStore', () async {
      final expiredMillis = DateTime.now()
          .subtract(const Duration(minutes: 5))
          .millisecondsSinceEpoch;
      await secretStore.write('drive_access_token', 'old_access');
      await secretStore.write('drive_refresh_token', 'valid_refresh');
      await secretStore.write('drive_expiry', expiredMillis.toString());

      syncService.setHttpClientFactoryForTesting(
        () => MockClient((request) async {
          if (request.url.host == 'oauth2.googleapis.com' &&
              request.url.path == '/token') {
            return http.Response(
              jsonEncode({
                'access_token': 'refreshed_access_999',
                'expires_in': 3600,
                'token_type': 'Bearer',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/files')) {
            return http.Response(
              jsonEncode({'files': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('unexpected', 500);
        }),
      );

      final restored = await syncService.restoreSignIn('cid', 'csec');
      expect(restored, isTrue);

      await syncService.getRemoteModifiedTime();
      // Allow credentialUpdates listener async write to finish
      await Future.delayed(const Duration(milliseconds: 50));

      expect(
        await secretStore.read('drive_access_token'),
        equals('refreshed_access_999'),
      );
      expect(
        await secretStore.read('drive_refresh_token'),
        equals('valid_refresh'),
      );
      final newExpiry = int.parse((await secretStore.read('drive_expiry'))!);
      expect(newExpiry, greaterThan(DateTime.now().millisecondsSinceEpoch));
    });

    test('signOut löscht alle Tokens aus SecureSecretStore und SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'drive_access_token': 'legacy_a',
        'drive_refresh_token': 'legacy_r',
        'drive_expiry': 1234567890,
      });
      await secretStore.write('drive_access_token', 'dummy_access');
      await secretStore.write('drive_refresh_token', 'dummy_refresh');
      await secretStore.write(
        'drive_expiry',
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch.toString(),
      );
      await syncService.restoreSignIn('test_client_id', 'test_secret');
      expect(syncService.isSignedIn, isTrue);

      await syncService.signOut();

      expect(syncService.isSignedIn, isFalse);
      expect(await secretStore.read('drive_access_token'), isNull);
      expect(await secretStore.read('drive_refresh_token'), isNull);
      expect(await secretStore.read('drive_expiry'), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('drive_access_token'), isNull);
      expect(prefs.getString('drive_refresh_token'), isNull);
      expect(prefs.getInt('drive_expiry'), isNull);
    });

    group('Sync file separation (Dev vs. Production)', () {
      test('syncFileName resolves pokevault_sync_dev.json in debug mode', () {
        AppEnvironment.debugOverrideIsDebugMode = true;
        AppEnvironment.debugUseFlavorOverride = true;
        AppEnvironment.debugOverrideAppFlavor = null;

        expect(
          GoogleDriveSyncService.syncFileName,
          'pokevault_sync_dev.json',
        );
      });

      test('syncFileName resolves pokevault_sync_dev.json for dev flavor', () {
        AppEnvironment.debugOverrideIsDebugMode = false;
        AppEnvironment.debugUseFlavorOverride = true;
        AppEnvironment.debugOverrideAppFlavor = 'dev';

        expect(
          GoogleDriveSyncService.syncFileName,
          'pokevault_sync_dev.json',
        );
      });

      test(
        'syncFileName resolves pokevault_sync.json in prod mode (prod & null flavor)',
        () {
          AppEnvironment.debugOverrideIsDebugMode = false;
          AppEnvironment.debugUseFlavorOverride = true;
          AppEnvironment.debugOverrideAppFlavor = 'prod';
          expect(GoogleDriveSyncService.syncFileName, 'pokevault_sync.json');

          AppEnvironment.debugOverrideAppFlavor = null;
          expect(GoogleDriveSyncService.syncFileName, 'pokevault_sync.json');
        },
      );

      for (final scenario in [
        (
          name: 'dev mode',
          isDebug: true,
          flavor: null as String?,
          expectedFile: 'pokevault_sync_dev.json',
        ),
        (
          name: 'prod mode',
          isDebug: false,
          flavor: 'prod',
          expectedFile: 'pokevault_sync.json',
        ),
      ]) {
        test(
          'uploadBackup, downloadBackup, and getRemoteModifiedTime target ${scenario.expectedFile} in ${scenario.name}',
          () async {
            AppEnvironment.debugOverrideIsDebugMode = scenario.isDebug;
            AppEnvironment.debugUseFlavorOverride = true;
            AppEnvironment.debugOverrideAppFlavor = scenario.flavor;

            final queries = <String>[];
            final createBodies = <String>[];

            syncService.setAuthClientForTesting(
              buildMockAuthClient((request) async {
                if (request.method == 'GET' &&
                    request.url.path.endsWith('/files')) {
                  final q = request.url.queryParameters['q'] ?? '';
                  queries.add(q);
                  return http.Response(
                    jsonEncode({'files': []}),
                    200,
                    headers: {'content-type': 'application/json'},
                  );
                }
                if (request.method == 'POST' &&
                    request.url.path.contains('/files')) {
                  createBodies.add(request.body);
                  return http.Response(
                    jsonEncode({'id': 'new_file_id', 'name': scenario.expectedFile}),
                    200,
                    headers: {'content-type': 'application/json'},
                  );
                }
                return http.Response('unexpected ${request.method} ${request.url}', 500);
              }),
            );

            await syncService.getRemoteModifiedTime();
            await syncService.downloadBackup();
            final uploaded = await syncService.uploadBackup({'format_version': 1});

            expect(uploaded, isTrue);
            expect(queries, isNotEmpty);
            for (final q in queries) {
              expect(q, "name='${scenario.expectedFile}'");
            }
            expect(queries.length, equals(3));
            expect(createBodies, hasLength(1));
            expect(
              createBodies.single,
              contains('"name":"${scenario.expectedFile}"'),
            );
          },
        );
      }
    });

    group('Isolate offload helpers & single files.list upload', () {
      test('decodeBackupBytesForIsolate decodes UTF-8 multilingual JSON cleanly', () {
        final raw = {
          'format_version': 2,
          'user_dexes': [
            {
              'id': 'dex_utf8',
              'title': 'Kanto äöüß 日本語 한국어',
              'updated_at': 100,
            }
          ],
        };
        final bytes = utf8.encode(jsonEncode(raw));
        final decoded = decodeBackupBytesForIsolate(bytes);

        expect(decoded['format_version'], equals(2));
        final dexes = decoded['user_dexes'] as List;
        expect((dexes.first as Map)['title'], equals('Kanto äöüß 日本語 한국어'));
      });

      test('mergeAndEncodeBackupForIsolate preserves unknown remote fields and tables', () {
        final localData = <String, dynamic>{
          'format_version': 2,
          'user_dexes': [
            {
              'id': 'd1',
              'title': 'Lokal geändert äöü',
              'updated_at': 200,
            }
          ],
        };
        final remoteData = <String, dynamic>{
          'format_version': 3,
          'future_table': [
            {'id': 'f1', 'value': 'ピカチュウ'}
          ],
          'user_dexes': [
            {
              'id': 'd1',
              'title': 'Alt',
              'future_col': 'keep_me',
              'updated_at': 100,
            }
          ],
        };

        final encodedBytes = mergeAndEncodeBackupForIsolate(
          BackupMergePayload(localData: localData, remoteData: remoteData),
        );
        final roundtrip =
            jsonDecode(utf8.decode(encodedBytes)) as Map<String, dynamic>;

        expect(roundtrip['format_version'], equals(3));
        expect(roundtrip['future_table'], isA<List>());
        expect((roundtrip['user_dexes'] as List).first['title'],
            equals('Lokal geändert äöü'));
        expect((roundtrip['user_dexes'] as List).first['future_col'],
            equals('keep_me'));

        // Null remote backup should encode local data verbatim
        final localOnlyBytes = mergeAndEncodeBackupForIsolate(
          BackupMergePayload(localData: localData, remoteData: null),
        );
        final localOnly =
            jsonDecode(utf8.decode(localOnlyBytes)) as Map<String, dynamic>;
        expect((localOnly['user_dexes'] as List).first['title'],
            equals('Lokal geändert äöü'));
      });

      test('uploadBackup reuses fileId from fetch and performs only 1 files.list request', () async {
        AppEnvironment.debugOverrideIsDebugMode = false;
        AppEnvironment.debugUseFlavorOverride = true;
        AppEnvironment.debugOverrideAppFlavor = 'prod';

        int listCalls = 0;
        int updateCalls = 0;
        int getCalls = 0;

        final remoteJson = jsonEncode({
          'format_version': 2,
          'user_dexes': [
            {
              'id': 'd1',
              'title': 'Remote Dex',
              'future_field': 'preserved',
              'updated_at': 10,
            }
          ],
        });

        syncService.setAuthClientForTesting(
          buildMockAuthClient((request) async {
            if (request.method == 'GET' &&
                request.url.path.endsWith('/files')) {
              listCalls++;
              return http.Response(
                jsonEncode({
                  'files': [
                    {'id': 'existing_file_42', 'name': 'pokevault_sync.json'}
                  ]
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.method == 'GET' &&
                request.url.path.endsWith('/files/existing_file_42')) {
              getCalls++;
              return http.Response.bytes(
                utf8.encode(remoteJson),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if ((request.method == 'PATCH' || request.method == 'PUT') &&
                request.url.path.contains('/files/existing_file_42')) {
              updateCalls++;
              return http.Response(
                jsonEncode({'id': 'existing_file_42'}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              'unexpected ${request.method} ${request.url}',
              500,
            );
          }),
        );

        final ok = await syncService.uploadBackup({
          'format_version': 2,
          'user_dexes': [
            {
              'id': 'd1',
              'title': 'Updated Local Dex',
              'updated_at': 20,
            }
          ],
        });

        expect(ok, isTrue);
        expect(listCalls, equals(1));
        expect(getCalls, equals(1));
        expect(updateCalls, equals(1));
      });

      test('getRemoteModifiedTime, downloadBackup, and uploadBackup request orderBy modifiedTime desc', () async {
        AppEnvironment.debugOverrideIsDebugMode = false;
        AppEnvironment.debugUseFlavorOverride = true;
        AppEnvironment.debugOverrideAppFlavor = 'prod';

        final orderBys = <String?>[];

        syncService.setAuthClientForTesting(
          buildMockAuthClient((request) async {
            if (request.method == 'GET' &&
                request.url.path.endsWith('/files')) {
              orderBys.add(request.url.queryParameters['orderBy']);
              return http.Response(
                jsonEncode({'files': []}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.method == 'POST' &&
                request.url.path.contains('/files')) {
              return http.Response(
                jsonEncode({'id': 'new_id', 'name': 'pokevault_sync.json'}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('unexpected', 500);
          }),
        );

        await syncService.getRemoteModifiedTime();
        await syncService.downloadBackup();
        await syncService.uploadBackup({'format_version': 2});

        expect(orderBys, hasLength(3));
        for (final orderBy in orderBys) {
          expect(orderBy, equals('modifiedTime desc'));
        }
      });

      test('restoreSignIn closes previous AuthClient before attaching replacement (#113)', () async {
        final previousClient = _ClosingTrackingAuthClient();
        syncService.setAuthClientForTesting(previousClient);

        await secretStore.write('drive_access_token', 'new_access');
        await secretStore.write('drive_refresh_token', 'new_refresh');
        await secretStore.write(
          'drive_expiry',
          DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch.toString(),
        );

        syncService.setHttpClientFactoryForTesting(
          () => MockClient((_) async => http.Response('{}', 200)),
        );

        final restored = await syncService.restoreSignIn(
          'test_client_id',
          'test_secret',
        );

        expect(restored, isTrue);
        expect(previousClient.closeCalls, equals(1));
      });

      test('uploadBackup executes exactly one files.list call for update and create (Issue #143)', () async {
        AppEnvironment.debugOverrideIsDebugMode = false;
        AppEnvironment.debugUseFlavorOverride = true;
        AppEnvironment.debugOverrideAppFlavor = 'prod';

        int listCalls = 0;
        int updateCalls = 0;
        int createCalls = 0;
        bool remoteExists = true;
        String? updatedFileId;

        syncService.setAuthClientForTesting(
          buildMockAuthClient((request) async {
            if (request.method == 'GET' &&
                request.url.path.endsWith('/files')) {
              listCalls++;
              return http.Response(
                jsonEncode({
                  'files': remoteExists
                      ? [
                          {
                            'id': 'existing_backup_id',
                            'name': 'pokevault_sync.json',
                          },
                        ]
                      : [],
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.method == 'GET' &&
                request.url.path.endsWith('/files/existing_backup_id')) {
              return http.Response(
                jsonEncode({'format_version': 2}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.method == 'PATCH' &&
                request.url.path.contains('/files/')) {
              updateCalls++;
              updatedFileId = request.url.pathSegments.last;
              return http.Response(
                jsonEncode({
                  'id': 'existing_backup_id',
                  'modifiedTime': '2026-01-01T12:00:00Z',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (request.method == 'POST' &&
                request.url.path.contains('/files')) {
              createCalls++;
              return http.Response(
                jsonEncode({
                  'id': 'created_backup_id',
                  'modifiedTime': '2026-01-01T12:00:00Z',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('unexpected ${request.method} ${request.url}', 500);
          }),
        );

        final updatedOk = await syncService.uploadBackup({'format_version': 2});
        expect(updatedOk, isTrue);
        expect(listCalls, equals(1));
        expect(updateCalls, equals(1));
        expect(createCalls, equals(0));
        expect(updatedFileId, equals('existing_backup_id'));

        listCalls = 0;
        updateCalls = 0;
        createCalls = 0;
        remoteExists = false;

        final createdOk = await syncService.uploadBackup({'format_version': 2});
        expect(createdOk, isTrue);
        expect(listCalls, equals(1));
        expect(updateCalls, equals(0));
        expect(createCalls, equals(1));
      });
    });
  });
}
