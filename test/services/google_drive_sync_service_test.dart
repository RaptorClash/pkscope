import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/services/google_drive_sync_service.dart';
import 'package:pkscope/utils/app_environment.dart';

void main() {
  group('GoogleDriveSyncService Tests', () {
    late GoogleDriveSyncService syncService;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      syncService = GoogleDriveSyncService.instance;
    });

    tearDown(() {
      AppEnvironment.resetForTesting();
      syncService.setAuthClientForTesting(null);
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

    test('Initialzustand: Nicht eingeloggt', () {
      expect(syncService.isSignedIn, isFalse);
    });

    test(
      'restoreSignIn schlägt fehl, wenn keine Tokens gespeichert sind',
      () async {
        bool restored = await syncService.restoreSignIn(
          'test_client_id',
          'test_secret',
        );
        expect(restored, isFalse);
        expect(syncService.isSignedIn, isFalse);
      },
    );

    test('restoreSignIn schlägt fehl bei fehlender Client-ID', () async {
      SharedPreferences.setMockInitialValues({
        'drive_access_token': 'dummy_access',
        'drive_refresh_token': 'dummy_refresh',
        'drive_expiry': DateTime.now()
            .add(const Duration(hours: 1))
            .millisecondsSinceEpoch,
      });

      bool restored = await syncService.restoreSignIn('', 'test_secret');
      expect(restored, isFalse);
    });

    test(
      'restoreSignIn stellt Session erfolgreich wieder her (mit Tokens)',
      () async {
        SharedPreferences.setMockInitialValues({
          'drive_access_token': 'dummy_access',
          'drive_refresh_token': 'dummy_refresh',
          'drive_expiry': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
        });

        bool restored = await syncService.restoreSignIn(
          'test_client_id',
          'test_secret',
        );

        expect(restored, isTrue);
        expect(syncService.isSignedIn, isTrue);
      },
    );

    test(
      'signOut löscht alle Tokens aus SharedPreferences und beendet Session',
      () async {
        SharedPreferences.setMockInitialValues({
          'drive_access_token': 'dummy_access',
          'drive_refresh_token': 'dummy_refresh',
          'drive_expiry': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
        });
        await syncService.restoreSignIn('test_client_id', 'test_secret');
        expect(syncService.isSignedIn, isTrue);

        await syncService.signOut();

        expect(syncService.isSignedIn, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('drive_access_token'), isNull);
        expect(prefs.getString('drive_refresh_token'), isNull);
        expect(prefs.getInt('drive_expiry'), isNull);
      },
    );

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
            expect(queries.length, greaterThanOrEqualTo(4));
            expect(createBodies, hasLength(1));
            expect(
              createBodies.single,
              contains('"name":"${scenario.expectedFile}"'),
            );
          },
        );
      }
    });
  });
}
