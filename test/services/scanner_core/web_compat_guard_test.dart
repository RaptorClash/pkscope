@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Web compatibility static source guard', () {
    test(
        'lib/ must not use Int64List, Uint64List, or 64-bit left shifts (>= 32)',
        () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final forbiddenTypedData = RegExp(r'\b(Int64List|Uint64List)\b');
      final forbiddenShift = RegExp(r'<<\s*(3[2-9]|[4-5][0-9]|6[0-3])\b');

      final violations = <String>[];

      final files = libDir
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((f) {
        final norm = f.path.replaceAll('\\', '/');
        if (!norm.endsWith('.dart')) return false;
        if (norm.contains('/i18n/') && norm.endsWith('.g.dart')) return false;
        return true;
      });

      for (final file in files) {
        final normPath = file.path.replaceAll('\\', '/');
        final lines = file.readAsLinesSync();
        for (int i = 0; i < lines.length; i++) {
          final rawLine = lines[i];
          final commentIndex = rawLine.indexOf('//');
          final codeOnly =
              commentIndex >= 0 ? rawLine.substring(0, commentIndex) : rawLine;

          if (forbiddenTypedData.hasMatch(codeOnly) ||
              forbiddenShift.hasMatch(codeOnly)) {
            violations.add('$normPath:${i + 1}: ${rawLine.trim()}');
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Found Web-incompatible 64-bit typed data or >=32-bit left shifts:\n'
            '${violations.join('\n')}',
      );
    });
  });
}
