import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:universal_io/io.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import '../utils/app_environment.dart';

/// Service managing cloud synchronization with the user's private Google Drive AppData folder.
///
/// Features cross-platform OAuth2 authentication (loopback HTTP server on desktop/mobile
/// and Google Sign-In on Web) and resilient field-level patch merging to prevent
/// overwriting schema fields or entities introduced by other platform versions.
class GoogleDriveSyncService {
  /// The singleton instance of [GoogleDriveSyncService].
  static final GoogleDriveSyncService instance = GoogleDriveSyncService._init();
  GoogleDriveSyncService._init();

  static const List<String> _driveScopes = [drive.DriveApi.driveAppdataScope];

  /// Remote backup filename used in production builds.
  static const String prodSyncFileName = 'pokevault_sync.json';

  /// Remote backup filename used in dev/debug builds to avoid touching production data.
  static const String devSyncFileName = 'pokevault_sync_dev.json';

  /// Active remote sync filename (`pokevault_sync_dev.json` in Dev builds,
  /// `pokevault_sync.json` in Production builds).
  static String get syncFileName =>
      AppEnvironment.isDevBuild ? devSyncFileName : prodSyncFileName;

  AuthClient? _authClient;
  bool _webSignInInitialized = false;
  drive.DriveApi? get _driveApi =>
      _authClient != null ? drive.DriveApi(_authClient!) : null;

  /// Whether the user currently has an active, authenticated Google Drive session.
  bool get isSignedIn => _authClient != null;

  @visibleForTesting
  void setAuthClientForTesting(AuthClient? client) {
    _authClient = client;
  }

  Future<void> _ensureWebSignInInitialized(String clientId) async {
    if (!_webSignInInitialized) {
      await GoogleSignIn.instance.initialize(clientId: clientId);
      _webSignInInitialized = true;
    }
  }

  /// Authenticates with Google Drive using the provided OAuth [clientId] and [clientSecret].
  ///
  /// On Desktop and Mobile, spawns a temporary localhost loopback server on port 8080
  /// to receive the OAuth2 authorization code callback.
  /// On Web, utilizes the [GoogleSignIn] plugin.
  /// Returns `"OK"` on success, or an error description string on failure.
  Future<String> signIn(String clientId, String clientSecret) async {
    clientId = clientId.trim();
    clientSecret = clientSecret.trim();

    // ==========================================
    // 1. WEB LOGIK
    // ==========================================
    if (kIsWeb) {
      try {
        await _ensureWebSignInInitialized(clientId);
        final GoogleSignInClientAuthorization authorization;
        if (GoogleSignIn.instance.supportsAuthenticate()) {
          final account = await GoogleSignIn.instance.authenticate(
            scopeHint: _driveScopes,
          );
          authorization =
              await account.authorizationClient.authorizationForScopes(
                _driveScopes,
              ) ??
              await account.authorizationClient.authorizeScopes(_driveScopes);
        } else {
          authorization = await GoogleSignIn.instance.authorizationClient
              .authorizeScopes(_driveScopes);
        }
        _authClient = authorization.authClient(scopes: _driveScopes);
        return "OK";
      } on GoogleSignInException catch (e) {
        if (e.code == GoogleSignInExceptionCode.canceled) {
          return "Web-Login abgebrochen.";
        }
        return "Web-Login Fehler: $e";
      } catch (e) {
        return "Web-Login Fehler: $e";
      }
    }

    // ==========================================
    // 2. MOBILE / DESKTOP LOGIK
    // ==========================================
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8080);

      final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': clientId,
        'redirect_uri': 'http://127.0.0.1:8080',
        'response_type': 'code',
        'scope': drive.DriveApi.driveAppdataScope,
        'access_type': 'offline',
        'prompt': 'consent',
      });

      await launchUrl(authUrl, mode: LaunchMode.externalApplication);

      String? authCode;
      await for (var request in server) {
        if (request.uri.queryParameters.containsKey('code')) {
          authCode = request.uri.queryParameters['code'];
          request.response
            ..statusCode = 200
            ..headers.contentType = ContentType.html
            ..write(
              '<html><body><h1 style="color:green; text-align:center; font-family:sans-serif; margin-top:50px;">Login erfolgreich!</h1><p style="text-align:center; font-family:sans-serif;">Du kannst dieses Fenster jetzt schliessen und zurueckkehren.</p></body></html>',
            );
          await request.response.close();
          break;
        } else {
          request.response
            ..statusCode = 400
            ..write('Fehler. Bitte Fenster schliessen.');
          await request.response.close();
          break;
        }
      }
      await server.close(force: true);

      if (authCode == null) {
        return "Kein Autorisierungscode von Google erhalten.";
      }

      await Future.delayed(const Duration(seconds: 1));

      http.Response? tokenResponse;
      String? lastError;

      for (int i = 0; i < 4; i++) {
        try {
          tokenResponse = await http.post(
            Uri.parse('https://oauth2.googleapis.com/token'),
            body: {
              'code': authCode,
              'client_id': clientId,
              'client_secret': clientSecret,
              'redirect_uri': 'http://127.0.0.1:8080',
              'grant_type': 'authorization_code',
            },
          );
          break;
        } catch (e) {
          lastError = e.toString();
          await Future.delayed(const Duration(seconds: 2));
        }
      }

      if (tokenResponse == null) {
        return "Netzwerk blockiert (App war zu lange im Hintergrund): $lastError";
      }

      if (tokenResponse.statusCode == 200) {
        final data = jsonDecode(tokenResponse.body);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('drive_access_token', data['access_token']);
        if (data['refresh_token'] != null) {
          await prefs.setString('drive_refresh_token', data['refresh_token']);
        }
        await prefs.setInt(
          'drive_expiry',
          DateTime.now().millisecondsSinceEpoch +
              ((data['expires_in'] as int) * 1000),
        );

        _createAuthClient(
          clientId,
          clientSecret,
          data['access_token'],
          data['refresh_token'] ?? prefs.getString('drive_refresh_token') ?? '',
          data['expires_in'],
        );
        return "OK";
      } else {
        return "Google lehnte den Login ab: ${tokenResponse.body}";
      }
    } catch (e) {
      return "Lokaler Serverfehler: $e";
    }
  }

  Future<bool> restoreSignIn(String clientId, String clientSecret) async {
    clientId = clientId.trim();
    clientSecret = clientSecret.trim();

    if (kIsWeb) {
      if (clientId.isEmpty) return false;
      try {
        await _ensureWebSignInInitialized(clientId);
        final lightweightFuture =
            GoogleSignIn.instance.attemptLightweightAuthentication();
        final account =
            lightweightFuture != null ? await lightweightFuture : null;
        final authorization = account != null
            ? await account.authorizationClient.authorizationForScopes(
                _driveScopes,
              )
            : await GoogleSignIn.instance.authorizationClient
                .authorizationForScopes(_driveScopes);
        if (authorization != null) {
          _authClient = authorization.authClient(scopes: _driveScopes);
          return true;
        }
      } catch (_) {}
      return false;
    }

    if (clientId.isEmpty || clientSecret.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    final accessToken = prefs.getString('drive_access_token');
    final refreshToken = prefs.getString('drive_refresh_token');
    final expiry = prefs.getInt('drive_expiry');

    if (accessToken != null && refreshToken != null && expiry != null) {
      final expiryDate = DateTime.fromMillisecondsSinceEpoch(expiry).toUtc();

      AccessCredentials credentials = AccessCredentials(
        AccessToken('Bearer', accessToken, expiryDate),
        refreshToken,
        [drive.DriveApi.driveAppdataScope],
      );

      _authClient = autoRefreshingClient(
        ClientId(clientId, clientSecret),
        credentials,
        http.Client(),
      );
      return true;
    }
    return false;
  }

  void _createAuthClient(
    String clientId,
    String secret,
    String accessToken,
    String refreshToken,
    int expiresIn,
  ) {
    final expiryDate = DateTime.now().toUtc().add(Duration(seconds: expiresIn));
    AccessCredentials credentials = AccessCredentials(
      AccessToken('Bearer', accessToken, expiryDate),
      refreshToken,
      [drive.DriveApi.driveAppdataScope],
    );
    _authClient = autoRefreshingClient(
      ClientId(clientId, secret),
      credentials,
      http.Client(),
    );
  }

  /// Revokes active session tokens, closes the HTTP auth client, and clears stored credentials.
  Future<void> signOut() async {
    if (kIsWeb && _webSignInInitialized) {
      await GoogleSignIn.instance.signOut();
    }
    _authClient?.close();
    _authClient = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('drive_access_token');
    await prefs.remove('drive_refresh_token');
    await prefs.remove('drive_expiry');
  }

  /// Performs a resilient field-level patch merge between [localData] and [remoteData].
  ///
  /// Protects against schema regressions and field loss across multi-device usage.
  /// If [remoteData] contains newer records or fields unknown to this client version
  /// (e.g., added by a newer Android release), they are preserved during upload.
  ///
  /// Merging rules:
  /// * The highest `format_version` is retained.
  /// * For existing entities matched by primary key, fields are patched only if
  ///   the local `updated_at` timestamp is greater than or equal to the remote timestamp.
  /// * Unknown remote tables and columns remain untouched.
  static Map<String, dynamic> mergeForUpload(
    Map<String, dynamic> localData,
    Map<String, dynamic>? remoteData,
  ) {
    if (remoteData == null || remoteData.isEmpty) {
      return Map<String, dynamic>.from(localData);
    }

    final result = Map<String, dynamic>.from(remoteData);

    final localV = (localData['format_version'] as num?)?.toInt() ?? 1;
    final remoteV = (remoteData['format_version'] as num?)?.toInt() ?? 1;
    result['format_version'] = localV > remoteV ? localV : remoteV;

    for (final entry in localData.entries) {
      final table = entry.key;
      if (table == 'format_version') continue;

      if (table == 'db_update_prefs') {
        if (entry.value is! Map) continue;
        final localPrefs = Map<String, dynamic>.from(entry.value as Map);
        final remoteRaw = result['db_update_prefs'];
        if (remoteRaw is! Map) {
          result['db_update_prefs'] = localPrefs;
          continue;
        }
        final remotePrefs = Map<String, dynamic>.from(remoteRaw);
        final localUpdated = (localPrefs['updated_at'] as num?)?.toInt() ?? 0;
        final remoteUpdated = (remotePrefs['updated_at'] as num?)?.toInt() ?? 0;
        if (localUpdated >= remoteUpdated) {
          final patched = Map<String, dynamic>.from(remotePrefs);
          patched.addAll(localPrefs);
          result['db_update_prefs'] = patched;
        }
        continue;
      }

      if (entry.value is! List) continue;

      final localList = (entry.value as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      if (!result.containsKey(table) || result[table] is! List) {
        result[table] = localList;
        continue;
      }

      final remoteList = (result[table] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final pks = _getPrimaryKeysForTable(table);

      String makeKey(Map<String, dynamic> item) {
        return pks.map((k) => item[k]?.toString() ?? '').join(':::');
      }

      final remoteMap = <String, Map<String, dynamic>>{};
      for (final rItem in remoteList) {
        remoteMap[makeKey(rItem)] = rItem;
      }

      for (final lItem in localList) {
        final key = makeKey(lItem);
        if (remoteMap.containsKey(key)) {
          final rItem = remoteMap[key]!;
          final rUpdated = (rItem['updated_at'] as num?)?.toInt() ?? 0;
          final lUpdated = (lItem['updated_at'] as num?)?.toInt() ?? 0;
          if (lUpdated >= rUpdated) {
            // Local is newer or equal: patch remote item with local fields,
            // preserving any fields in remote that local does not know about.
            final patched = Map<String, dynamic>.from(rItem);
            patched.addAll(lItem);
            remoteMap[key] = patched;
          }
        } else {
          // New local item
          remoteMap[key] = Map<String, dynamic>.from(lItem);
        }
      }

      result[table] = remoteMap.values.toList();
    }

    return result;
  }

  static List<String> _getPrimaryKeysForTable(String table) {
    switch (table) {
      case 'user_dexes':
      case 'folders':
      case 'shiny_hunts':
      case 'scanner_templates':
        return ['id'];
      case 'folder_structure':
        return ['parent_id', 'child_id'];
      case 'user_pokemon':
        return ['dex_id', 'unique_id'];
      default:
        return ['id'];
    }
  }

  /// Uploads user data to [syncFileName] in the Google Drive AppData folder.
  ///
  /// Automatically pulls the current remote file first, invokes [mergeForUpload] to
  /// protect cloud state, and overwrites the file in place.
  Future<bool> uploadBackup(Map<String, dynamic> data) async {
    if (_driveApi == null) return false;
    try {
      final existingRemote = await _fetchBackup(rethrowOnError: true);

      final mergedData = mergeForUpload(data, existingRemote);
      final jsonStr = jsonEncode(mergedData);
      final List<int> bytes = utf8.encode(jsonStr);
      final stream = Stream.value(bytes);

      final fileList = await _driveApi!.files.list(
        spaces: 'appDataFolder',
        q: "name='$syncFileName'",
      );

      if (fileList.files != null && fileList.files!.isNotEmpty) {
        await _driveApi!.files.update(
          drive.File(),
          fileList.files!.first.id!,
          uploadMedia: drive.Media(stream, bytes.length),
        );
      } else {
        final newFile = drive.File()
          ..name = syncFileName
          ..parents = ['appDataFolder'];
        await _driveApi!.files.create(
          newFile,
          uploadMedia: drive.Media(stream, bytes.length),
        );
      }
      return true;
    } catch (e) {
      debugPrint("Upload Error: $e");
      return false;
    }
  }

  /// Downloads the existing backup JSON from the Google Drive AppData folder.
  ///
  /// Returns decoded JSON map if found, or `null` if no remote backup exists or on error.
  Future<Map<String, dynamic>?> downloadBackup() =>
      _fetchBackup(rethrowOnError: false);

  Future<Map<String, dynamic>?> _fetchBackup({
    required bool rethrowOnError,
  }) async {
    if (_driveApi == null) return null;
    try {
      final fileList = await _driveApi!.files.list(
        spaces: 'appDataFolder',
        q: "name='$syncFileName'",
      );

      if (fileList.files != null && fileList.files!.isNotEmpty) {
        final fileId = fileList.files!.first.id!;
        final drive.Media media =
            await _driveApi!.files.get(
                  fileId,
                  downloadOptions: drive.DownloadOptions.fullMedia,
                )
                as drive.Media;

        final List<int> bytes = [];
        await for (var chunk in media.stream) {
          bytes.addAll(chunk);
        }
        final jsonStr = utf8.decode(bytes);
        return jsonDecode(jsonStr);
      }
    } catch (e) {
      debugPrint("Download Error: $e");
      if (rethrowOnError) rethrow;
    }
    return null;
  }

  /// Checks the modification timestamp of the remote backup in Google Drive.
  ///
  /// Fetches only the metadata (`id`, `modifiedTime`) to minimize network bandwidth.
  /// Returns the remote [DateTime] if the file exists, or `null` if not found or on error.
  Future<DateTime?> getRemoteModifiedTime() async {
    if (_driveApi == null) return null;
    try {
      final fileList = await _driveApi!.files.list(
        spaces: 'appDataFolder',
        q: "name='$syncFileName'",
        $fields:
            'files(id, modifiedTime)', // Wir laden NUR die ID und die Zeit herunter!
      );

      if (fileList.files != null && fileList.files!.isNotEmpty) {
        return fileList.files!.first.modifiedTime;
      }
    } catch (e) {
      debugPrint("Metadata Check Error: $e");
    }
    return null;
  }
}
