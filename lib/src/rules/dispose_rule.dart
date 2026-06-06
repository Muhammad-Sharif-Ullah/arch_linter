import 'dart:math';

import '../config/arch_linter_config.dart';
import '../lint_issue.dart';
import '../source_scanner.dart';

class _DisposableField {
  final String type;
  final String name;
  final int line;
  final bool needsCancel;
  final bool needsClose;

  const _DisposableField({
    required this.type,
    required this.name,
    required this.line,
    this.needsCancel = false,
    this.needsClose = false,
  });

  String get expectedAction {
    if (needsCancel) return 'cancel';
    if (needsClose) return 'close';
    return 'dispose';
  }
}

class _ClassSpan {
  final String name;
  final int startLine; // 1-indexed
  final int endLine;

  const _ClassSpan({
    required this.name,
    required this.startLine,
    required this.endLine,
  });
}

/// Rule 1: Detects Controller / FocusNode fields that are never disposed.
/// Rule 2: Flags StreamSubscription / Timer fields with no cancel() in dispose().
class DisposeRule {
  static const _disposeTypes = {
    'TextEditingController',
    'AnimationController',
    'FocusNode',
    'PageController',
    'ScrollController',
    'TabController',
    'OverlayEntry',
    'Ticker',
    'VideoPlayerController',
    'ChangeNotifier',
  };

  static const _closeTypes = {'StreamController'};
  static const _cancelTypes = {'StreamSubscription', 'Timer'};

  List<LintIssue> check(String filePath, String content, DisposeConfig config) {
    if (!config.enabled) return [];
    final disposeTypes = {..._disposeTypes, ...config.extraTypes};
    final issues = <LintIssue>[];
    final stripped = SourceScanner.stripSource(content);
    final originalLines = content.split('\n');
    final strippedLines = stripped.split('\n');

    for (final cls in _findClasses(strippedLines)) {
      final end = min(cls.endLine, originalLines.length);
      final classOrig = originalLines.sublist(cls.startLine - 1, end);
      final classStripped = strippedLines.sublist(cls.startLine - 1, end);
      final base = cls.startLine;

      final fields = _findDisposableFields(classOrig, base, disposeTypes);
      if (fields.isEmpty) continue;

      final disposeBody = _findDisposeBody(classStripped);

      for (final field in fields) {
        if (disposeBody == null) {
          issues.add(
            LintIssue(
              file: filePath,
              line: field.line,
              rule: LintRule.missingDispose,
              message:
                  '${field.type} "${field.name}" declared but dispose() is missing.',
              severity: config.severity,
            ),
          );
        } else {
          final action = field.expectedAction;
          final re = RegExp('${RegExp.escape(field.name)}\\.$action\\(');
          if (!re.hasMatch(disposeBody)) {
            issues.add(
              LintIssue(
                file: filePath,
                line: field.line,
                rule: LintRule.missingDispose,
                message:
                    '${field.type} "${field.name}" is not ${action}d in dispose().',
                severity: config.severity,
              ),
            );
          }
        }
      }
    }

    return issues;
  }

  // ── Class boundary detection ────────────────────────────────────────────────

  List<_ClassSpan> _findClasses(List<String> strippedLines) {
    final classes = <_ClassSpan>[];
    var depth = 0;
    _ClassSpan? current;
    var classDepth = 0;

    for (var i = 0; i < strippedLines.length; i++) {
      final line = strippedLines[i];
      final trimmed = line.trim();

      if (current == null) {
        final m = RegExp(
          r'^(?:abstract\s+)?class\s+(\w+)',
        ).firstMatch(trimmed);
        if (m != null) {
          current =
              _ClassSpan(name: m.group(1)!, startLine: i + 1, endLine: -1);
          classDepth = depth;
        }
      }

      for (final ch in line.split('')) {
        if (ch == '{') depth++;
        if (ch == '}') {
          depth--;
          if (current != null && depth == classDepth) {
            classes.add(
              _ClassSpan(
                name: current.name,
                startLine: current.startLine,
                endLine: i + 1,
              ),
            );
            current = null;
          }
        }
      }
    }

    return classes;
  }

  // ── Field detection ─────────────────────────────────────────────────────────

  List<_DisposableField> _findDisposableFields(
    List<String> classLines,
    int baseLine,
    Set<String> disposeTypes,
  ) {
    final fields = <_DisposableField>[];

    for (var i = 0; i < classLines.length; i++) {
      final line = classLines[i].trim();
      final lineNum = baseLine + i;

      for (final type in disposeTypes) {
        final name = _fieldNameOfType(line, type);
        if (name != null) {
          fields.add(_DisposableField(type: type, name: name, line: lineNum));
        }
      }
      for (final type in _closeTypes) {
        final name = _fieldNameOfType(line, type);
        if (name != null) {
          fields.add(
            _DisposableField(
              type: type,
              name: name,
              line: lineNum,
              needsClose: true,
            ),
          );
        }
      }
      for (final type in _cancelTypes) {
        final name = _fieldNameOfType(line, type);
        if (name != null) {
          fields.add(
            _DisposableField(
              type: type,
              name: name,
              line: lineNum,
              needsCancel: true,
            ),
          );
        }
      }
    }

    return fields;
  }

  /// Checks if [line] is a field declaration of [type] and returns the field name.
  String? _fieldNameOfType(String line, String type) {
    final pattern = RegExp(
      r'^(?:(?:late|final|static|static\s+final|late\s+final)\s+)?' +
          RegExp.escape(type) +
          r'(?:<[^>]*>)?\s+(_?\w+)',
    );
    final m = pattern.firstMatch(line);
    if (m == null) return null;
    final name = m.group(1)!;
    if (name == type) return null; // skip type-alias patterns
    return name;
  }

  // ── Dispose body extraction ─────────────────────────────────────────────────

  String? _findDisposeBody(List<String> strippedClassLines) {
    var depth = 0;
    var foundSig = false;
    var inBody = false;
    var openDepth = 0;
    final buf = StringBuffer();

    for (var i = 0; i < strippedClassLines.length; i++) {
      final line = strippedClassLines[i];

      if (!foundSig && !inBody) {
        if (RegExp(r'void\s+dispose\s*\(\s*\)').hasMatch(line)) {
          foundSig = true;
        }
      }

      for (final ch in line.split('')) {
        if (ch == '{') {
          depth++;
          if (foundSig && !inBody) {
            inBody = true;
            openDepth = depth;
          }
        } else if (ch == '}') {
          if (inBody && depth == openDepth) {
            inBody = false;
            foundSig = false;
          }
          depth--;
        }
      }

      if (inBody) buf.writeln(line);
    }

    final body = buf.toString().trim();
    return body.isEmpty ? null : body;
  }
}
