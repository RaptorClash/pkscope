import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:pkscope_core/models.dart' show EventProofMediaRef;
import 'package:universal_io/io.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import '../i18n/strings.g.dart';
import '../utils/app_environment.dart';
import 'oauth_callback_page.dart';
import 'proof_media_storage_service.dart';
import 'secure_secret_store.dart';

/// Summary of a hash-delta proof media synchronization pass.
class ProofMediaSyncResult {
  final int uploadedCount;
  final int skippedExistingCount;
  final int deferredVideoCount;
  final int missingLocalCount;

  const ProofMediaSyncResult({
    this.uploadedCount = 0,
    this.skippedExistingCount = 0,
    this.deferredVideoCount = 0,
    this.missingLocalCount = 0,
  });
}

/// Immutable payload passed to [mergeAndEncodeBackupForIsolate] via [compute].
class BackupMergePayload {
  final Map<String, dynamic> localData;
  final Map<String, dynamic>? remoteData;

  const BackupMergePayload({
    required this.localData,
    this.remoteData,
  });
}

/// Top-level isolate helper that decodes UTF-8 JSON backup bytes off the UI thread.
Map<String, dynamic> decodeBackupBytesForIsolate(List<int> bytes) {
  final jsonStr = utf8.decode(bytes);
  return Map<String, dynamic>.from(jsonDecode(jsonStr) as Map);
}

/// Top-level isolate helper that merges local and remote backup maps and encodes
/// the result as UTF-8 JSON bytes off the UI thread.
Uint8List mergeAndEncodeBackupForIsolate(BackupMergePayload payload) {
  final merged = GoogleDriveSyncService.mergeForUpload(
    payload.localData,
    payload.remoteData,
  );
  return Uint8List.fromList(utf8.encode(jsonEncode(merged)));
}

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

  /// Secure storage key for the OAuth2 access token.
  static const String accessTokenKey = 'drive_access_token';

  /// Secure storage key for the OAuth2 refresh token.
  static const String refreshTokenKey = 'drive_refresh_token';

  /// Secure storage key for the OAuth2 access token expiry timestamp (ms).
  static const String expiryKey = 'drive_expiry';

  /// Default preferred localhost port for the OAuth2 loopback callback server.
  static const int defaultLoopbackPort = 8080;

  /// Default timeout before the temporary loopback callback server closes.
  static const Duration defaultCallbackTimeout = Duration(minutes: 3);

  /// Generates a 256-bit URL-safe unpadded random PKCE `code_verifier`.
  static String generateCodeVerifier() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Derives the RFC 7636 `S256` PKCE `code_challenge` from [verifier].
  static String deriveCodeChallenge(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  /// Generates a 256-bit URL-safe unpadded random OAuth2 `state` token.
  static String generateOAuthState() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Constant-time string comparison to avoid timing side channels during
  /// OAuth2 `state` validation.
  static bool constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    var diff = aBytes.length ^ bBytes.length;
    final len = aBytes.length < bBytes.length ? aBytes.length : bBytes.length;
    for (var i = 0; i < len; i++) {
      diff |= aBytes[i] ^ bBytes[i];
    }
    return diff == 0;
  }

  AuthClient? _authClient;
  DateTime? _lastUploadedModifiedTime;
  StreamSubscription<AccessCredentials>? _credentialSubscription;
  HttpServer? _activeLoopbackServer;
  bool _webSignInInitialized = false;

  /// Server-assigned `modifiedTime` returned by the most recent successful
  /// [uploadBackup] call, normalized to UTC.
  DateTime? get lastUploadedModifiedTime => _lastUploadedModifiedTime;

  SecureSecretStore? _secretStoreOverride;
  http.Client Function()? _httpClientFactory;
  Future<bool> Function(Uri uri)? _launchUrlOverride;

  SecureSecretStore get _secretStore =>
      _secretStoreOverride ?? SecretStorage.instance;

  drive.DriveApi? get _driveApi =>
      _authClient != null ? drive.DriveApi(_authClient!) : null;

  /// Whether the user currently has an active, authenticated Google Drive session.
  bool get isSignedIn => _authClient != null;

  @visibleForTesting
  void setAuthClientForTesting(AuthClient? client) {
    unawaited(_credentialSubscription?.cancel());
    _credentialSubscription = null;
    _authClient = client;
  }

  @visibleForTesting
  void setSecretStoreForTesting(SecureSecretStore? store) {
    _secretStoreOverride = store;
  }

  @visibleForTesting
  void setHttpClientFactoryForTesting(http.Client Function()? factory) {
    _httpClientFactory = factory;
  }

  @visibleForTesting
  void setLaunchUrlForTesting(Future<bool> Function(Uri uri)? launcher) {
    _launchUrlOverride = launcher;
  }

  @visibleForTesting
  void resetForTesting() {
    unawaited(_credentialSubscription?.cancel());
    _credentialSubscription = null;
    _authClient?.close();
    _authClient = null;
    _lastUploadedModifiedTime = null;
    unawaited(_closeActiveLoopbackServer());
    _secretStoreOverride = null;
    _httpClientFactory = null;
    _launchUrlOverride = null;
  }

  Future<void> _closeActiveLoopbackServer() async {
    final existing = _activeLoopbackServer;
    _activeLoopbackServer = null;
    if (existing != null) {
      try {
        await existing.close(force: true);
      } catch (_) {}
    }
  }

  Future<HttpServer> _bindLoopbackServer(int preferredPort) async {
    try {
      return await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        preferredPort,
      );
    } on SocketException {
      if (preferredPort == 0) rethrow;
      return HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
  }

  Future<void> _sendCallbackHtml(
    HttpResponse response, {
    required int statusCode,
    required bool isSuccess,
    required String title,
    required String message,
    required String closeHint,
  }) async {
    response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.html
      ..write(
        OAuthCallbackPage.render(
          isSuccess: isSuccess,
          title: title,
          message: message,
          closeHint: closeHint,
          langCode: LocaleSettings.currentLocale.languageCode,
        ),
      );
    await response.close();
  }

  Future<void> _listenForOAuthCallback(
    HttpServer activeServer, {
    required String expectedState,
    required Completer<({String? code, String? error})> resultCompleter,
  }) async {
    await for (final request in activeServer) {
      final query = request.uri.queryParameters;
      final isRootPath = request.uri.path.isEmpty || request.uri.path == '/';
      final hasOAuthParam =
          query.containsKey('code') ||
          query.containsKey('error') ||
          query.containsKey('state');

      if (!isRootPath && !hasOAuthParam) {
        request.response
          ..statusCode = HttpStatus.notFound
          ..write('Not Found');
        await request.response.close();
        continue;
      }

      final receivedState = query['state'];
      final hasValidState =
          receivedState != null &&
          constantTimeEquals(receivedState, expectedState);

      if (!hasValidState) {
        await _sendCallbackHtml(
          request.response,
          statusCode: HttpStatus.badRequest,
          isSuccess: false,
          title: t.oauth_callback_state_error_title,
          message: t.oauth_callback_state_error_message,
          closeHint: t.oauth_callback_error_hint,
        );
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete((code: null, error: t.oauth_state_mismatch));
        }
        break;
      }

      if (query.containsKey('error')) {
        final isCancelled = query['error'] == 'access_denied';
        final errorDescription = query['error_description'];
        final errorDetails =
            (errorDescription != null && errorDescription.isNotEmpty)
            ? errorDescription
            : (query['error'] ?? '');
        await _sendCallbackHtml(
          request.response,
          statusCode: HttpStatus.badRequest,
          isSuccess: false,
          title: isCancelled
              ? t.oauth_callback_cancelled_title
              : t.oauth_callback_error_title,
          message: isCancelled
              ? t.oauth_callback_cancelled_message
              : t.oauth_callback_error_message,
          closeHint: t.oauth_callback_error_hint,
        );
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete((
            code: null,
            error: isCancelled
                ? t.oauth_cancelled
                : t.oauth_google_rejected(details: errorDetails),
          ));
        }
        break;
      }

      final authCode = query['code'];
      if (authCode != null && authCode.isNotEmpty) {
        await _sendCallbackHtml(
          request.response,
          statusCode: HttpStatus.ok,
          isSuccess: true,
          title: t.oauth_callback_success_title,
          message: t.oauth_callback_success_message,
          closeHint: t.oauth_callback_success_hint,
        );
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete((code: authCode, error: null));
        }
        break;
      }

      await _sendCallbackHtml(
        request.response,
        statusCode: HttpStatus.badRequest,
        isSuccess: false,
        title: t.oauth_callback_error_title,
        message: t.oauth_callback_error_message,
        closeHint: t.oauth_callback_error_hint,
      );
      if (!resultCompleter.isCompleted) {
        resultCompleter.complete((code: null, error: t.oauth_no_code));
      }
      break;
    }
  }

  Future<void> _persistCredentials(AccessCredentials credentials) async {
    await _secretStore.write(accessTokenKey, credentials.accessToken.data);
    if (credentials.refreshToken != null &&
        credentials.refreshToken!.isNotEmpty) {
      await _secretStore.write(refreshTokenKey, credentials.refreshToken!);
    }
    await _secretStore.write(
      expiryKey,
      credentials.accessToken.expiry.millisecondsSinceEpoch.toString(),
    );
  }

  Future<void> _removeLegacyPrefsTokens(SharedPreferences prefs) async {
    if (prefs.containsKey(accessTokenKey)) {
      await prefs.remove(accessTokenKey);
    }
    if (prefs.containsKey(refreshTokenKey)) {
      await prefs.remove(refreshTokenKey);
    }
    if (prefs.containsKey(expiryKey)) {
      await prefs.remove(expiryKey);
    }
  }

  Future<void> _ensureWebSignInInitialized(String clientId) async {
    if (!_webSignInInitialized) {
      await GoogleSignIn.instance.initialize(clientId: clientId);
      _webSignInInitialized = true;
    }
  }

  /// Authenticates with Google Drive using the provided OAuth [clientId] and [clientSecret].
  ///
  /// On Desktop and Mobile, spawns a temporary localhost loopback server (trying
  /// [preferredPort], defaulting to `8080`, and falling back to an ephemeral port
  /// if occupied) protected by PKCE (`S256`), constant-time `state` validation,
  /// and [callbackTimeout] (defaulting to 3 minutes).
  /// On Web, utilizes the [GoogleSignIn] plugin.
  /// Returns `"OK"` on success, or a localized error description on failure.
  Future<String> signIn(
    String clientId,
    String clientSecret, {
    Duration? callbackTimeout,
    int? preferredPort,
  }) async {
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
        _authClient?.close();
        _authClient = authorization.authClient(scopes: _driveScopes);
        return "OK";
      } on GoogleSignInException catch (e) {
        if (e.code == GoogleSignInExceptionCode.canceled) {
          return t.oauth_web_cancelled;
        }
        return t.oauth_web_error(error: e.toString());
      } catch (e) {
        return t.oauth_web_error(error: e.toString());
      }
    }

    // ==========================================
    // 2. MOBILE / DESKTOP LOGIK
    // ==========================================
    final effectiveTimeout = callbackTimeout ?? defaultCallbackTimeout;
    final effectivePreferredPort = preferredPort ?? defaultLoopbackPort;

    HttpServer? server;
    Timer? timeoutTimer;
    try {
      await _closeActiveLoopbackServer();
      server = await _bindLoopbackServer(effectivePreferredPort);
      _activeLoopbackServer = server;

      final redirectUri = 'http://127.0.0.1:${server.port}';
      final codeVerifier = generateCodeVerifier();
      final codeChallenge = deriveCodeChallenge(codeVerifier);
      final expectedState = generateOAuthState();

      final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': drive.DriveApi.driveAppdataScope,
        'access_type': 'offline',
        'prompt': 'consent',
        'state': expectedState,
        'code_challenge': codeChallenge,
        'code_challenge_method': 'S256',
      });

      final resultCompleter = Completer<({String? code, String? error})>();
      final activeServer = server;

      timeoutTimer = Timer(effectiveTimeout, () {
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete((code: null, error: t.oauth_timeout));
        }
        unawaited(activeServer.close(force: true));
      });

      final serverLoop = _listenForOAuthCallback(
        activeServer,
        expectedState: expectedState,
        resultCompleter: resultCompleter,
      );

      final launcher =
          _launchUrlOverride ??
          (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
      await launcher(authUrl);
      await serverLoop;

      if (!resultCompleter.isCompleted) {
        resultCompleter.complete((code: null, error: t.oauth_cancelled));
      }

      timeoutTimer.cancel();
      timeoutTimer = null;
      await activeServer.close(force: true);
      if (identical(_activeLoopbackServer, activeServer)) {
        _activeLoopbackServer = null;
      }

      final callbackResult = await resultCompleter.future;
      if (callbackResult.error != null) {
        return callbackResult.error!;
      }
      final authCode = callbackResult.code;
      if (authCode == null || authCode.isEmpty) {
        return t.oauth_no_code;
      }

      if (_httpClientFactory == null) {
        await Future.delayed(const Duration(seconds: 1));
      }

      http.Response? tokenResponse;
      String? lastError;

      for (int i = 0; i < 4; i++) {
        final tokenClient = _httpClientFactory?.call() ?? http.Client();
        try {
          tokenResponse = await tokenClient.post(
            Uri.parse('https://oauth2.googleapis.com/token'),
            body: {
              'code': authCode,
              'client_id': clientId,
              'client_secret': clientSecret,
              'redirect_uri': redirectUri,
              'grant_type': 'authorization_code',
              'code_verifier': codeVerifier,
            },
          );
          break;
        } catch (e) {
          lastError = e.toString();
          await Future.delayed(const Duration(seconds: 2));
        } finally {
          tokenClient.close();
        }
      }

      if (tokenResponse == null) {
        return t.oauth_network_blocked(error: lastError ?? 'unknown');
      }

      if (tokenResponse.statusCode == 200) {
        final data = jsonDecode(tokenResponse.body) as Map<String, dynamic>;
        final accessToken = data['access_token'] as String;
        final existingRefresh = await _secretStore.read(refreshTokenKey);
        final refreshToken =
            (data['refresh_token'] as String?) ?? existingRefresh ?? '';
        final expiresIn = (data['expires_in'] as num).toInt();
        final expiryDate = DateTime.now().toUtc().add(
          Duration(seconds: expiresIn),
        );

        await _secretStore.write(accessTokenKey, accessToken);
        if (data['refresh_token'] != null) {
          await _secretStore.write(
            refreshTokenKey,
            data['refresh_token'] as String,
          );
        }
        await _secretStore.write(
          expiryKey,
          expiryDate.millisecondsSinceEpoch.toString(),
        );

        final prefs = await SharedPreferences.getInstance();
        await _removeLegacyPrefsTokens(prefs);

        _createAuthClient(
          clientId,
          clientSecret,
          accessToken,
          refreshToken,
          expiresIn,
        );
        return "OK";
      } else {
        return t.oauth_google_rejected(details: tokenResponse.body);
      }
    } catch (e) {
      return t.oauth_server_error(error: e.toString());
    } finally {
      timeoutTimer?.cancel();
      if (server != null) {
        try {
          await server.close(force: true);
        } catch (_) {}
        if (identical(_activeLoopbackServer, server)) {
          _activeLoopbackServer = null;
        }
      }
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
          _authClient?.close();
          _authClient = authorization.authClient(scopes: _driveScopes);
          return true;
        }
      } catch (_) {}
      return false;
    }

    if (clientId.isEmpty || clientSecret.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    final accessToken = await SecretStorage.readWithLegacyMigration(
      key: accessTokenKey,
      prefs: prefs,
      store: _secretStore,
    );
    final refreshToken = await SecretStorage.readWithLegacyMigration(
      key: refreshTokenKey,
      prefs: prefs,
      store: _secretStore,
    );
    final expiryRaw = await SecretStorage.readWithLegacyMigration(
      key: expiryKey,
      prefs: prefs,
      store: _secretStore,
    );
    final expiry = expiryRaw != null ? int.tryParse(expiryRaw) : null;

    if (accessToken != null &&
        accessToken.isNotEmpty &&
        refreshToken != null &&
        refreshToken.isNotEmpty &&
        expiry != null) {
      final expiryDate = DateTime.fromMillisecondsSinceEpoch(expiry).toUtc();

      final credentials = AccessCredentials(
        AccessToken('Bearer', accessToken, expiryDate),
        refreshToken,
        [drive.DriveApi.driveAppdataScope],
      );

      _attachAutoRefreshingClient(clientId, clientSecret, credentials);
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
    final credentials = AccessCredentials(
      AccessToken('Bearer', accessToken, expiryDate),
      refreshToken,
      [drive.DriveApi.driveAppdataScope],
    );
    _attachAutoRefreshingClient(clientId, secret, credentials);
  }

  void _attachAutoRefreshingClient(
    String clientId,
    String secret,
    AccessCredentials credentials,
  ) {
    unawaited(_credentialSubscription?.cancel());
    _credentialSubscription = null;
    _authClient?.close();

    final baseClient = _httpClientFactory?.call() ?? http.Client();
    final refreshingClient = autoRefreshingClient(
      ClientId(clientId, secret),
      credentials,
      baseClient,
    );
    _credentialSubscription = refreshingClient.credentialUpdates.listen((
      AccessCredentials updated,
    ) {
      unawaited(_persistCredentials(updated));
    });
    _authClient = refreshingClient;
  }

  /// Revokes active session tokens, cancels credential refresh listeners,
  /// closes the HTTP auth client, and clears stored credentials.
  Future<void> signOut() async {
    if (kIsWeb && _webSignInInitialized) {
      await GoogleSignIn.instance.signOut();
    }
    await _credentialSubscription?.cancel();
    _credentialSubscription = null;
    _authClient?.close();
    _authClient = null;
    _lastUploadedModifiedTime = null;
    await _secretStore.delete(accessTokenKey);
    await _secretStore.delete(refreshTokenKey);
    await _secretStore.delete(expiryKey);
    final prefs = await SharedPreferences.getInstance();
    await _removeLegacyPrefsTokens(prefs);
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

      if (table == 'theme_prefs') {
        if (entry.value is! Map) continue;
        final localTheme = Map<String, dynamic>.from(entry.value as Map);
        final remoteRaw = result['theme_prefs'];
        if (remoteRaw is! Map) {
          result['theme_prefs'] = localTheme;
          continue;
        }
        final remoteTheme = Map<String, dynamic>.from(remoteRaw);
        final mergedTheme = Map<String, dynamic>.from(remoteTheme);

        // Always merge custom_presets by id + ISO updatedAt (LWW with tombstones)
        final presetById = <String, Map<String, dynamic>>{};
        final remotePresets = remoteTheme['custom_presets'];
        if (remotePresets is List) {
          for (final item in remotePresets.whereType<Map>()) {
            final map = Map<String, dynamic>.from(item);
            final id = map['id']?.toString();
            if (id != null && id.isNotEmpty) presetById[id] = map;
          }
        }
        final localPresets = localTheme['custom_presets'];
        if (localPresets is List) {
          for (final item in localPresets.whereType<Map>()) {
            final map = Map<String, dynamic>.from(item);
            final id = map['id']?.toString();
            if (id == null || id.isEmpty) continue;
            final existing = presetById[id];
            if (existing == null ||
                _compareIsoTimestamps(
                      map['updatedAt']?.toString() ?? '',
                      existing['updatedAt']?.toString() ?? '',
                    ) >=
                    0) {
              presetById[id] = map;
            }
          }
        }
        mergedTheme['custom_presets'] = presetById.values.toList();

        // Merge active_theme only if local included it; otherwise preserve remote
        if (localTheme['active_theme'] is Map) {
          final localActive = Map<String, dynamic>.from(
            localTheme['active_theme'] as Map,
          );
          if (remoteTheme['active_theme'] is Map) {
            final remoteActive = Map<String, dynamic>.from(
              remoteTheme['active_theme'] as Map,
            );
            if (_compareIsoTimestamps(
                  localActive['updatedAt']?.toString() ?? '',
                  remoteActive['updatedAt']?.toString() ?? '',
                ) >=
                0) {
              mergedTheme['active_theme'] = localActive;
            } else {
              mergedTheme['active_theme'] = remoteActive;
            }
          } else {
            mergedTheme['active_theme'] = localActive;
          }
        }

        result['theme_prefs'] = mergedTheme;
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

  static int _compareIsoTimestamps(String a, String b) {
    final da = DateTime.tryParse(a);
    final db = DateTime.tryParse(b);
    if (da == null && db == null) return 0;
    if (da == null) return -1;
    if (db == null) return 1;
    return da.compareTo(db);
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
    _lastUploadedModifiedTime = null;
    try {
      final remote = await _fetchBackupWithId(rethrowOnError: true);

      final bytes = await compute(
        mergeAndEncodeBackupForIsolate,
        BackupMergePayload(localData: data, remoteData: remote.data),
      );
      final stream = Stream<List<int>>.value(bytes);

      final drive.File uploaded;
      if (remote.fileId != null) {
        uploaded = await _driveApi!.files.update(
          drive.File(),
          remote.fileId!,
          uploadMedia: drive.Media(stream, bytes.length),
          $fields: 'id, modifiedTime',
        );
      } else {
        final newFile = drive.File()
          ..name = syncFileName
          ..parents = ['appDataFolder'];
        uploaded = await _driveApi!.files.create(
          newFile,
          uploadMedia: drive.Media(stream, bytes.length),
          $fields: 'id, modifiedTime',
        );
      }
      _lastUploadedModifiedTime = uploaded.modifiedTime?.toUtc();
      return true;
    } catch (e) {
      debugPrint("Upload Error: $e");
      return false;
    }
  }

  /// Downloads the existing backup JSON from the Google Drive AppData folder.
  ///
  /// Returns decoded JSON map if found, or `null` if no remote backup exists or on error.
  Future<Map<String, dynamic>?> downloadBackup() async =>
      (await _fetchBackupWithId(rethrowOnError: false)).data;

  Future<({String? fileId, Map<String, dynamic>? data})> _fetchBackupWithId({
    required bool rethrowOnError,
  }) async {
    if (_driveApi == null) return (fileId: null, data: null);
    try {
      final fileList = await _driveApi!.files.list(
        spaces: 'appDataFolder',
        q: "name='$syncFileName'",
        orderBy: 'modifiedTime desc',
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
        final decoded = await compute(decodeBackupBytesForIsolate, bytes);
        return (fileId: fileId, data: decoded);
      }
    } catch (e) {
      debugPrint("Download Error: $e");
      if (rethrowOnError) rethrow;
    }
    return (fileId: null, data: null);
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
        orderBy: 'modifiedTime desc',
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

  /// Remote filename prefix isolating Dev/Debug proof uploads from Production.
  static String get proofFilePrefix =>
      AppEnvironment.isDevBuild ? 'dev_proof_' : 'proof_';

  static final RegExp _sha256HexPattern = RegExp(r'^[0-9a-fA-F]{64}$');

  /// Validates that [value] is a strict 64-character hexadecimal SHA-256 digest
  /// (preventing Google Drive query injection).
  static bool isValidSha256Hex(String value) =>
      _sha256HexPattern.hasMatch(value.trim());

  /// Paginates through Drive proof filenames and collects lowercased 64-char SHA-256 hashes.
  static Future<Set<String>> collectPaginatedRemoteProofHashes({
    required String prefix,
    required Future<({List<String> fileNames, String? nextPageToken})> Function(
      String? pageToken,
    )
    fetchPage,
    int maxPages = 500,
  }) async {
    final hashes = <String>{};
    String? pageToken;
    for (int page = 0; page < maxPages; page++) {
      final result = await fetchPage(pageToken);
      for (final name in result.fileNames) {
        if (!name.startsWith(prefix)) continue;
        final stripped = name.substring(prefix.length);
        final idx = stripped.indexOf('_');
        if (idx >= 64) {
          final candidate = stripped.substring(0, idx).trim();
          if (isValidSha256Hex(candidate)) {
            hashes.add(candidate.toLowerCase());
          }
        }
      }
      final next = result.nextPageToken;
      if (next == null || next.isEmpty) break;
      pageToken = next;
    }
    return hashes;
  }

  /// Performs hash-delta upload of local proof media via injectable adapters.
  ///
  /// - Skips files whose SHA-256 already exists on Google Drive.
  /// - When [wifiOnlyVideos] is true, defers `video/*` uploads unless connected
  ///   via Wi-Fi or Ethernet (photos still sync on cellular).
  static Future<ProofMediaSyncResult> syncProofMediaDeltaWithAdapters({
    required List<EventProofMediaRef> localRefs,
    required ProofMediaStorageService storageService,
    required bool wifiOnlyVideos,
    required Future<List<ConnectivityResult>> Function() connectivityCheck,
    required Future<Set<String>> Function() listRemoteHashes,
    required Future<void> Function(EventProofMediaRef ref, File localFile) uploadFile,
  }) async {
    final results = await connectivityCheck();
    final isUnmetered = results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet);
    final remoteHashes = await listRemoteHashes();

    int uploaded = 0;
    int skipped = 0;
    int deferredVideos = 0;
    int missing = 0;

    for (final ref in localRefs) {
      if (ref.sha256.isEmpty) continue;
      if (remoteHashes.contains(ref.sha256.toLowerCase()) ||
          remoteHashes.contains(ref.sha256)) {
        skipped++;
        continue;
      }
      if (wifiOnlyVideos && ref.isVideo && !isUnmetered) {
        deferredVideos++;
        continue;
      }
      final File file;
      try {
        file = await storageService.resolveLocalFileAsync(ref.relativePath);
      } on ArgumentError {
        missing++;
        continue;
      }
      if (!file.existsSync()) {
        missing++;
        continue;
      }
      await uploadFile(ref, file);
      remoteHashes.add(ref.sha256.toLowerCase());
      uploaded++;
    }

    return ProofMediaSyncResult(
      uploadedCount: uploaded,
      skippedExistingCount: skipped,
      deferredVideoCount: deferredVideos,
      missingLocalCount: missing,
    );
  }

  /// Lazily downloads one remote proof file and verifies its SHA-256 before committing locally.
  static Future<bool> downloadProofMediaLazyWithAdapters({
    required EventProofMediaRef mediaRef,
    required ProofMediaStorageService storageService,
    required Future<List<int>?> Function(String sha256) downloadBytes,
  }) async {
    final bytes = await downloadBytes(mediaRef.sha256);
    if (bytes == null || bytes.isEmpty) return false;
    final actualHash = sha256.convert(bytes).toString();
    if (actualHash.toLowerCase() != mediaRef.sha256.trim().toLowerCase()) {
      return false;
    }
    final target = await storageService.resolveLocalFileAsync(mediaRef.relativePath);
    if (!target.parent.existsSync()) {
      await target.parent.create(recursive: true);
    }
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
    return true;
  }

  /// Uploads missing proof files to Google Drive `appDataFolder` using hash-delta sync.
  Future<ProofMediaSyncResult> syncProofMediaDelta({
    required List<EventProofMediaRef> localRefs,
    required ProofMediaStorageService storageService,
    bool wifiOnlyVideos = true,
  }) async {
    if (_driveApi == null) return const ProofMediaSyncResult();
    return syncProofMediaDeltaWithAdapters(
      localRefs: localRefs,
      storageService: storageService,
      wifiOnlyVideos: wifiOnlyVideos,
      connectivityCheck: () => Connectivity().checkConnectivity(),
      listRemoteHashes: () async {
        final prefix = proofFilePrefix;
        return collectPaginatedRemoteProofHashes(
          prefix: prefix,
          fetchPage: (pageToken) async {
            final list = await _driveApi!.files.list(
              spaces: 'appDataFolder',
              q: "name contains '$prefix'",
              pageSize: 1000,
              pageToken: pageToken,
              $fields: 'nextPageToken, files(id, name)',
            );
            return (
              fileNames: (list.files ?? const <drive.File>[])
                  .map((f) => f.name ?? '')
                  .where((n) => n.isNotEmpty)
                  .toList(growable: false),
              nextPageToken: list.nextPageToken,
            );
          },
        );
      },
      uploadFile: (ref, localFile) async {
        final remoteName = '$proofFilePrefix${ref.sha256}_${ref.fileName}';
        final meta = drive.File()
          ..name = remoteName
          ..parents = ['appDataFolder'];
        final fileLength = await localFile.length();
        final media = drive.Media(localFile.openRead(), fileLength);
        await _driveApi!.files.create(meta, uploadMedia: media);
      },
    );
  }

  /// Lazily downloads a single proof media file from Google Drive `appDataFolder` by SHA-256.
  Future<bool> downloadProofMediaLazy({
    required EventProofMediaRef mediaRef,
    required ProofMediaStorageService storageService,
  }) async {
    if (_driveApi == null) return false;
    return downloadProofMediaLazyWithAdapters(
      mediaRef: mediaRef,
      storageService: storageService,
      downloadBytes: (hash) async {
        if (!isValidSha256Hex(hash)) return null;
        final safeHash = hash.trim().toLowerCase();
        final list = await _driveApi!.files.list(
          spaces: 'appDataFolder',
          q: "name contains '$proofFilePrefix$safeHash'",
          $fields: 'files(id, name)',
        );
        final match = list.files?.firstOrNull;
        if (match?.id == null) return null;
        final media = await _driveApi!.files.get(
          match!.id!,
          downloadOptions: drive.DownloadOptions.fullMedia,
        ) as drive.Media;
        final bytes = <int>[];
        await for (final chunk in media.stream) {
          bytes.addAll(chunk);
        }
        return bytes;
      },
    );
  }
}
