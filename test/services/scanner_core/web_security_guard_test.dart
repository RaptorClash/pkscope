@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Flutter Web security hardening guards', () {
    test('web/index.html defines a hardened Content-Security-Policy meta tag', () {
      final indexFile = File('web/index.html');
      expect(indexFile.existsSync(), isTrue);

      final html = indexFile.readAsStringSync();
      final metaMatch = RegExp(
        r'''<meta[^>]*http-equiv\s*=\s*"Content-Security-Policy"[^>]*content\s*=\s*"([^"]+)"[^>]*>''',
        caseSensitive: false,
      ).firstMatch(html);

      expect(
        metaMatch,
        isNotNull,
        reason: 'web/index.html must include a Content-Security-Policy meta tag',
      );

      final csp = metaMatch!.group(1)!;
      const requiredSubstrings = [
        "default-src 'self'",
        "'wasm-unsafe-eval'",
        "object-src 'none'",
        "base-uri 'self'",
        "worker-src 'self' blob:",
        "media-src 'self' blob:",
        'https://accounts.google.com',
        'https://www.gstatic.com',
        'https://raw.githubusercontent.com',
        'https://tessdata.projectnaptha.com',
      ];
      for (final required in requiredSubstrings) {
        expect(
          csp,
          contains(required),
          reason: 'CSP is missing required directive/origin: $required',
        );
      }

      // Allow 'wasm-unsafe-eval', forbid standalone 'unsafe-eval'.
      final hasUnsafeEval = RegExp(r"(?<!wasm-)unsafe-eval").hasMatch(csp);
      expect(
        hasUnsafeEval,
        isFalse,
        reason: "CSP must not enable JS 'unsafe-eval'",
      );

      expect(
        csp.contains('frame-ancestors'),
        isFalse,
        reason: 'frame-ancestors is ignored inside <meta> CSP tags',
      );
    });

    test('web/ocr/pkscope_ocr.js validates language codes against ALLOWED_LANGS', () {
      final ocrFile = File('web/ocr/pkscope_ocr.js');
      expect(ocrFile.existsSync(), isTrue);

      final js = ocrFile.readAsStringSync();
      final setMatch = RegExp(
        r'ALLOWED_LANGS\s*=\s*new\s+Set\(\s*\[([^\]]+)\]\s*\)',
        dotAll: true,
      ).firstMatch(js);
      expect(
        setMatch,
        isNotNull,
        reason: 'pkscope_ocr.js must define ALLOWED_LANGS allowlist',
      );

      final setBody = setMatch!.group(1)!;
      const expectedLangs = [
        'deu',
        'eng',
        'fra',
        'spa',
        'ita',
        'jpn',
        'kor',
        'chi_sim',
        'chi_tra',
        'nld',
        'pol',
        'por',
        'rus',
      ];
      for (final code in expectedLangs) {
        expect(
          setBody,
          contains("'$code'"),
          reason: 'ALLOWED_LANGS is missing language code: $code',
        );
      }

      expect(
        js,
        contains('ALLOWED_LANGS.has('),
        reason: 'pkscope_ocr.js must check ALLOWED_LANGS.has(...) before fetching',
      );
    });
  });
}
