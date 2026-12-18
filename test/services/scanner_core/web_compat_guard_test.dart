@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final RegExp _forbiddenTypedData = RegExp(
  r'\b(Int64List|Uint64List|getInt64|setInt64|getUint64|setUint64)\b',
);
final RegExp _forbiddenShift = RegExp(
  r'(?:<<|>>>|>>)\s*(?:3[2-9]|[4-9][0-9]|[1-9]\d{2,})\b',
);

bool _isIdentifierChar(int codeUnit) {
  return (codeUnit >= 0x30 && codeUnit <= 0x39) || // 0-9
      (codeUnit >= 0x41 && codeUnit <= 0x5A) || // A-Z
      (codeUnit >= 0x61 && codeUnit <= 0x7A) || // a-z
      codeUnit == 0x5F || // _
      codeUnit == 0x24; // $
}

/// Strips `//` and nested `/* ... */` Dart comments while preserving line
/// numbers and keeping string literals (including `'https://...'`) intact.
String _stripDartComments(String source) {
  final out = StringBuffer();
  final len = source.length;
  var i = 0;

  // Stack of enclosing non-raw strings paused for `${...}` interpolation.
  final interpStack = <({String quote, int braceDepth})>[];

  String? activeQuote;
  var activeRaw = false;

  bool startsWithAt(int idx, String pattern) {
    if (idx + pattern.length > len) return false;
    for (var k = 0; k < pattern.length; k++) {
      if (source.codeUnitAt(idx + k) != pattern.codeUnitAt(k)) return false;
    }
    return true;
  }

  void writePreservingNewline(int codeUnit) {
    if (codeUnit == 0x0A || codeUnit == 0x0D) {
      out.writeCharCode(codeUnit);
    } else {
      out.write(' ');
    }
  }

  while (i < len) {
    if (activeQuote != null) {
      final quote = activeQuote;
      if (!activeRaw && source.codeUnitAt(i) == 0x5C /* \ */) {
        out.writeCharCode(source.codeUnitAt(i));
        i++;
        if (i < len) {
          out.writeCharCode(source.codeUnitAt(i));
          i++;
        }
        continue;
      }
      if (!activeRaw && startsWithAt(i, r'${')) {
        out.write(r'${');
        i += 2;
        interpStack.add((quote: quote, braceDepth: 0));
        activeQuote = null;
        continue;
      }
      if (startsWithAt(i, quote)) {
        out.write(quote);
        i += quote.length;
        activeQuote = null;
        activeRaw = false;
        continue;
      }
      out.writeCharCode(source.codeUnitAt(i));
      i++;
      continue;
    }

    // Outside strings: check comments first.
    if (startsWithAt(i, '//')) {
      while (i < len &&
          source.codeUnitAt(i) != 0x0A &&
          source.codeUnitAt(i) != 0x0D) {
        out.write(' ');
        i++;
      }
      continue;
    }

    if (startsWithAt(i, '/*')) {
      var depth = 1;
      out.write('  ');
      i += 2;
      while (i < len && depth > 0) {
        if (startsWithAt(i, '/*')) {
          depth++;
          out.write('  ');
          i += 2;
        } else if (startsWithAt(i, '*/')) {
          depth--;
          out.write('  ');
          i += 2;
        } else {
          writePreservingNewline(source.codeUnitAt(i));
          i++;
        }
      }
      continue;
    }

    // Track braces when inside a `${...}` interpolation expression.
    if (interpStack.isNotEmpty) {
      final ch = source.codeUnitAt(i);
      if (ch == 0x7B /* { */) {
        final top = interpStack.removeLast();
        interpStack.add((quote: top.quote, braceDepth: top.braceDepth + 1));
        out.writeCharCode(ch);
        i++;
        continue;
      }
      if (ch == 0x7D /* } */) {
        final top = interpStack.removeLast();
        if (top.braceDepth == 0) {
          out.writeCharCode(ch);
          i++;
          activeQuote = top.quote;
          activeRaw = false;
          continue;
        }
        interpStack.add((quote: top.quote, braceDepth: top.braceDepth - 1));
        out.writeCharCode(ch);
        i++;
        continue;
      }
    }

    // Raw string literals (`r'...'`, `r"..."`, `r'''...'''`, `r"""..."""`).
    if (source.codeUnitAt(i) == 0x72 /* r */ &&
        (i == 0 || !_isIdentifierChar(source.codeUnitAt(i - 1)))) {
      String? rawQuote;
      if (startsWithAt(i + 1, '"""')) {
        rawQuote = '"""';
      } else if (startsWithAt(i + 1, "'''")) {
        rawQuote = "'''";
      } else if (startsWithAt(i + 1, '"')) {
        rawQuote = '"';
      } else if (startsWithAt(i + 1, "'")) {
        rawQuote = "'";
      }
      if (rawQuote != null) {
        out.write('r');
        out.write(rawQuote);
        i += 1 + rawQuote.length;
        activeQuote = rawQuote;
        activeRaw = true;
        continue;
      }
    }

    // Standard string literals.
    String? quote;
    if (startsWithAt(i, '"""')) {
      quote = '"""';
    } else if (startsWithAt(i, "'''")) {
      quote = "'''";
    } else if (startsWithAt(i, '"')) {
      quote = '"';
    } else if (startsWithAt(i, "'")) {
      quote = "'";
    }
    if (quote != null) {
      out.write(quote);
      i += quote.length;
      activeQuote = quote;
      activeRaw = false;
      continue;
    }

    out.writeCharCode(source.codeUnitAt(i));
    i++;
  }

  return out.toString();
}

List<String> _findWebCompatViolations(String source, String pathLabel) {
  final rawLines = source.split('\n');
  final strippedLines = _stripDartComments(source).split('\n');
  final violations = <String>[];

  for (var i = 0; i < strippedLines.length; i++) {
    final codeLine = strippedLines[i];
    if (_forbiddenTypedData.hasMatch(codeLine) ||
        _forbiddenShift.hasMatch(codeLine)) {
      final displayLine = i < rawLines.length ? rawLines[i].trim() : codeLine.trim();
      violations.add('$pathLabel:${i + 1}: $displayLine');
    }
  }
  return violations;
}

void main() {
  group('Web compatibility static source guard', () {
    test(
        'lib/ and packages/pkscope_core/lib/ must not use 64-bit typed data, ByteData 64-bit accessors, or >= 32-bit shifts',
        () {
      final roots = [
        Directory('lib'),
        Directory('packages/pkscope_core/lib'),
      ];
      for (final root in roots) {
        expect(root.existsSync(), isTrue, reason: 'Missing ${root.path}');
      }

      final violations = <String>[];

      for (final root in roots) {
        final files = root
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
          final source = file.readAsStringSync();
          violations.addAll(_findWebCompatViolations(source, normPath));
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Found Web-incompatible 64-bit typed data, ByteData 64-bit calls, '
            'or >=32-bit bitwise shifts:\n'
            '${violations.join('\n')}',
      );
    });

    test(
        'comment stripper ignores comments while catching real violations after URL strings and in ByteData/right-shifts',
        () {
      const sample = '''
// Int64List should be ignored in single-line comments
/*
  Uint64List and x << 32 and getInt64(0)
  /* nested Int64List */
*/
const url = 'https://example.com'; final badAfterUrl = Int64List(1);
final okAfterUrl = 'https://example.com'; // Int64List comment after URL
final okShift1 = 1 << 16;
final okShift2 = 256 >> 8;
final okShift3 = 256 >>> 1;
final badGet = data.getInt64(0);
final badSet = data.setUint64(0, 1);
final badRightShift = x >> 32;
final badTripleShift = x >>> 40;
final badLeftShift = x << 32;
final badLargeLeftShift = x << 64;
''';

      final violations = _findWebCompatViolations(sample, 'sample.dart');
      expect(violations, hasLength(7));
      expect(violations[0], startsWith('sample.dart:6:'));
      expect(violations[1], startsWith('sample.dart:11:'));
      expect(violations[2], startsWith('sample.dart:12:'));
      expect(violations[3], startsWith('sample.dart:13:'));
      expect(violations[4], startsWith('sample.dart:14:'));
      expect(violations[5], startsWith('sample.dart:15:'));
      expect(violations[6], startsWith('sample.dart:16:'));
    });
  });
}
