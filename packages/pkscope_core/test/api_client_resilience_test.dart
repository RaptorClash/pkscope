import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

void main() {
  group('PKScopeApiClient resilience & parity (#139)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pkscope_api_resilience_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('discover() ignores malformed or non-http PKSCOPE_API_URL without throwing', () async {
      for (final badUrl in ['http://[::1', 'not a url', 'ftp://127.0.0.1:49123', 'http://']) {
        final client = await PKScopeApiClient.discover(
          databaseDirectory: tempDir.path,
          environmentOverride: {
            AppIdentity.apiUrlEnvVar: badUrl,
            AppIdentity.tokenEnvVar: 'secret-token',
          },
        );
        expect(client, isNull, reason: 'badUrl=$badUrl should be ignored safely');
      }
    });

    test('REST calls throw TimeoutException when exceeding requestTimeout', () async {
      final mockHttp = MockClient((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final client = PKScopeApiClient(
        baseUri: Uri.parse('http://127.0.0.1:49999'),
        token: 'tok',
        httpClient: mockHttp,
        requestTimeout: const Duration(milliseconds: 50),
      );
      addTearDown(client.close);

      await expectLater(client.getStatus(), throwsA(isA<TimeoutException>()));
      await expectLater(
        client.markPokemon({'dexId': 'd1', 'uniqueId': '25', 'caught': true}),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('HTTP 429 retries honoring Retry-After and succeeds', () async {
      var calls = 0;
      final seenRetryAfter = <int?>[];
      final mockHttp = MockClient((request) async {
        calls++;
        if (calls == 1) {
          return http.Response(
            jsonEncode({'error': 'Too many requests'}),
            429,
            headers: {'retry-after': '1'},
          );
        }
        return http.Response(jsonEncode({'dexId': 'd1', 'count': 2}), 200);
      });

      final client = PKScopeApiClient(
        baseUri: Uri.parse('http://127.0.0.1:49999'),
        token: 'tok',
        httpClient: mockHttp,
        maxRateLimitRetries: 3,
        retryDelay: (attempt, retryAfterSeconds) {
          seenRetryAfter.add(retryAfterSeconds);
          return const Duration(milliseconds: 5);
        },
      );
      addTearDown(client.close);

      final res = await client.markPokemonBatch({
        'dexId': 'd1',
        'items': [
          {'uniqueId': '1', 'caught': true},
          {'uniqueId': '2', 'caught': true},
        ],
      });

      expect(calls, 2);
      expect(seenRetryAfter, [1]);
      expect(res['count'], 2);
    });

    test('HTTP 429 exceeding maxRateLimitRetries throws ApiClientException(429)', () async {
      var calls = 0;
      final mockHttp = MockClient((request) async {
        calls++;
        return http.Response(
          jsonEncode({'error': 'Too many requests'}),
          429,
          headers: {'retry-after': '1'},
        );
      });

      final client = PKScopeApiClient(
        baseUri: Uri.parse('http://127.0.0.1:49999'),
        token: 'tok',
        httpClient: mockHttp,
        maxRateLimitRetries: 2,
        retryDelay: (_, _) => const Duration(milliseconds: 5),
      );
      addTearDown(client.close);

      await expectLater(
        client.getStatus(),
        throwsA(
          isA<ApiClientException>().having((e) => e.statusCode, 'statusCode', 429),
        ),
      );
      // 1 initial + 2 retries
      expect(calls, 3);
    });

    test('connectEventsWithReconnect closes stream after maxReconnectAttempts failures', () async {
      // Bind and immediately close to get an unused loopback port.
      final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final unusedPort = probe.port;
      await probe.close(force: true);

      final client = PKScopeApiClient(
        baseUri: Uri.parse('http://127.0.0.1:$unusedPort'),
        token: 'tok',
      );
      addTearDown(client.close);

      final done = Completer<void>();
      final sub = client
          .connectEventsWithReconnect(
            databaseDirectory: tempDir.path,
            initialBackoff: const Duration(milliseconds: 10),
            maxBackoff: const Duration(milliseconds: 20),
            maxReconnectAttempts: 2,
          )
          .listen(
            (_) {},
            onDone: () {
              if (!done.isCompleted) done.complete();
            },
          );
      addTearDown(sub.cancel);

      await done.future.timeout(const Duration(seconds: 10));
      expect(done.isCompleted, isTrue);
    });
  });
}
