import 'dart:math';

class MethodSpan {
  final String name;
  final String returnType;
  final int startLine; // 1-indexed
  final int endLine; // 1-indexed
  final bool isWidgetMethod;

  const MethodSpan({
    required this.name,
    required this.returnType,
    required this.startLine,
    required this.endLine,
    required this.isWidgetMethod,
  });

  int get lineCount => max(1, endLine - startLine + 1);
}

/// Parses Dart source to extract structural information needed by lint rules.
///
/// Uses a character-level scanner to strip comments/strings before doing
/// brace-depth tracking, so embedded `{` in string literals don't skew counts.
class SourceScanner {
  final String source;
  late final List<String> lines;
  late final String stripped;
  late final List<String> strippedLines;

  SourceScanner(this.source) {
    lines = source.split('\n');
    stripped = stripSource(source);
    strippedLines = stripped.split('\n');
  }

  /// Returns all methods/functions found in the source with their line spans.
  List<MethodSpan> findMethods() {
    final result = <MethodSpan>[];
    var depth = 0;

    // Signature accumulation
    var inSig = false;
    var sigStartLine = -1;
    var sigBuf = '';
    var parenBalance = 0;

    // Active method body tracking
    String? methodName;
    String? methodReturnType;
    var methodStartLine = 0;
    var methodBodyStartDepth = 0;

    for (var i = 0; i < strippedLines.length; i++) {
      final line = strippedLines[i];
      final trimmed = line.trim();

      if (methodName == null && (depth == 0 || depth == 1)) {
        if (!inSig) {
          if (_couldStartSig(trimmed)) {
            inSig = true;
            sigStartLine = i;
            sigBuf = trimmed;
            parenBalance = _parenDelta(trimmed);
          }
        } else {
          sigBuf = '$sigBuf $trimmed';
          parenBalance += _parenDelta(trimmed);
        }

        // Parens balanced — decide if this is a full method signature
        if (inSig && parenBalance <= 0) {
          if (_sigHasOpenBrace(sigBuf)) {
            final parsed = _parseSig(sigBuf);
            if (parsed != null) {
              methodName = parsed.$1;
              methodReturnType = parsed.$2;
              methodStartLine = sigStartLine;
              methodBodyStartDepth = depth;
            }
          }
          inSig = false;
          sigBuf = '';
          parenBalance = 0;
          sigStartLine = -1;
        }
      }

      // Track brace depth
      for (var j = 0; j < line.length; j++) {
        final ch = line[j];
        if (ch == '{') {
          depth++;
        } else if (ch == '}') {
          depth--;
          if (methodName != null && depth == methodBodyStartDepth) {
            result.add(
              MethodSpan(
                name: methodName,
                returnType: methodReturnType ?? '',
                startLine: methodStartLine + 1,
                endLine: i + 1,
                isWidgetMethod:
                    _isWidgetReturn(methodReturnType ?? '', methodName),
              ),
            );
            methodName = null;
            methodReturnType = null;
          }
        }
      }
    }

    return result;
  }

  // ── Signature helpers ───────────────────────────────────────────────────────

  static const _flowKeywords = {
    'if',
    'for',
    'while',
    'switch',
    'catch',
    'assert',
    'return',
    'throw',
    'class',
    'mixin',
    'extension',
    'enum',
    'import',
    'export',
    'part',
    'library',
  };

  static bool _couldStartSig(String line) {
    if (line.isEmpty || !line.contains('(')) return false;
    if (_startsWithKeyword(line, _flowKeywords)) return false;
    return _sigStartRe.hasMatch(line);
  }

  static bool _startsWithKeyword(String line, Set<String> kws) {
    for (final kw in kws) {
      if (line.startsWith('$kw ') || line.startsWith('$kw(') || line == kw) {
        return true;
      }
    }
    return false;
  }

  static final _sigStartRe = RegExp(
    r'^(?:(?:@\w+(?:\([^)]*\))?\s+)|(?:(?:static|abstract|external|@override|override)\s+))*'
    r'(?:(?:late|final|const)\s+)*'
    r'[\w<>\[\]?,. ]+\s+\w+\s*(?:<[^>]*>)?\s*\(',
  );

  static int _parenDelta(String line) {
    var d = 0;
    for (var i = 0; i < line.length; i++) {
      if (line[i] == '(') d++;
      if (line[i] == ')') d--;
    }
    return d;
  }

  static bool _sigHasOpenBrace(String sig) {
    final t = sig.trimRight();
    return t.endsWith('{') ||
        t.endsWith('async {') ||
        t.endsWith('sync* {') ||
        t.endsWith('async* {');
  }

  static (String, String)? _parseSig(String sig) {
    var s = sig
        .replaceAll(RegExp(r'^(?:@\w+(?:\([^)]*\))?\s+)+'), '')
        .replaceAll(
          RegExp(r'^(?:static|abstract|external|override|late|final|const)\s+'),
          '',
        )
        .trim();

    final m = RegExp(
      r'^([\w<>\[\]?,. ]+?)\s+([\w]+)\s*(?:<[^>]*>)?\s*\(',
    ).firstMatch(s);
    if (m == null) return null;

    final returnType = m.group(1)!.trim();
    final name = m.group(2)!;

    const skip = {
      'if',
      'for',
      'while',
      'switch',
      'catch',
      'return',
      'new',
      'await',
      'yield',
      'throw',
      'class',
      'mixin',
      'extension',
      'enum',
      'assert',
      'final',
      'var',
      'const',
      'late',
    };
    if (skip.contains(name) || skip.contains(returnType)) return null;

    return (name, returnType);
  }

  static bool _isWidgetReturn(String returnType, String name) {
    if (name == 'build') return true;
    final rt = returnType.trim();
    return rt == 'Widget' ||
        rt == 'PreferredSizeWidget' ||
        rt == 'SliverChildDelegate' ||
        rt.endsWith('Widget');
  }

  // ── Source stripping ────────────────────────────────────────────────────────

  /// Returns [src] with string literals and comment content replaced by spaces.
  /// Newlines and braces are preserved so brace-depth tracking stays accurate.
  static String stripSource(String src) {
    final buf = StringBuffer();
    var i = 0;

    while (i < src.length) {
      // Line comment: // ...
      if (_at(src, i, '//')) {
        while (i < src.length && src[i] != '\n') {
          buf.write(' ');
          i++;
        }
        continue;
      }

      // Block comment: /* ... */
      if (_at(src, i, '/*')) {
        buf.write('  ');
        i += 2;
        while (i < src.length && !_at(src, i, '*/')) {
          buf.write(src[i] == '\n' ? '\n' : ' ');
          i++;
        }
        if (i < src.length) {
          buf.write('  ');
          i += 2;
        }
        continue;
      }

      // Raw triple string: r"""...""" or r'''...'''
      if (src[i] == 'r' &&
          i + 3 < src.length &&
          (src[i + 1] == '"' || src[i + 1] == "'") &&
          src[i + 2] == src[i + 1] &&
          src[i + 3] == src[i + 1]) {
        final q = src[i + 1];
        buf.write('    ');
        i += 4;
        while (i + 2 < src.length &&
            !(src[i] == q && src[i + 1] == q && src[i + 2] == q)) {
          buf.write(src[i] == '\n' ? '\n' : ' ');
          i++;
        }
        if (i + 2 < src.length) {
          buf.write('   ');
          i += 3;
        }
        continue;
      }

      // Raw string: r'...' or r"..."
      if (src[i] == 'r' &&
          i + 1 < src.length &&
          (src[i + 1] == '"' || src[i + 1] == "'")) {
        final q = src[i + 1];
        buf.write('  ');
        i += 2;
        while (i < src.length && src[i] != q && src[i] != '\n') {
          buf.write(' ');
          i++;
        }
        if (i < src.length && src[i] == q) {
          buf.write(' ');
          i++;
        }
        continue;
      }

      // Triple string: """...""" or '''...'''
      if ((src[i] == '"' || src[i] == "'") &&
          i + 2 < src.length &&
          src[i + 1] == src[i] &&
          src[i + 2] == src[i]) {
        final q = src[i];
        buf.write('   ');
        i += 3;
        while (i + 2 < src.length &&
            !(src[i] == q && src[i + 1] == q && src[i + 2] == q)) {
          buf.write(src[i] == '\n' ? '\n' : ' ');
          i++;
        }
        if (i + 2 < src.length) {
          buf.write('   ');
          i += 3;
        }
        continue;
      }

      // Regular string: "..." or '...'
      if (src[i] == '"' || src[i] == "'") {
        final q = src[i];
        buf.write(' ');
        i++;
        while (i < src.length && src[i] != q && src[i] != '\n') {
          if (src[i] == '\\') {
            buf.write('  ');
            i += 2;
            continue;
          }
          buf.write(' ');
          i++;
        }
        if (i < src.length && src[i] == q) {
          buf.write(' ');
          i++;
        }
        continue;
      }

      buf.write(src[i]);
      i++;
    }

    return buf.toString();
  }

  static bool _at(String s, int i, String sub) {
    if (i + sub.length > s.length) return false;
    for (var j = 0; j < sub.length; j++) {
      if (s[i + j] != sub[j]) return false;
    }
    return true;
  }
}
