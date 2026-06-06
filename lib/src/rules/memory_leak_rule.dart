import '../config/arch_linter_config.dart';
import '../lint_issue.dart';
import '../source_scanner.dart';

/// Rule 3 (partial): Catches memory-leak patterns that the dispose rule doesn't cover.
///
/// Checks:
/// - Disposable objects allocated inside build() — recreated on every rebuild.
/// - addListener calls without a matching removeListener in dispose().
/// - GlobalKey created inside a method body instead of as a class field.
class MemoryLeakRule {
  static const _allocInBuildTypes = {
    'TextEditingController',
    'AnimationController',
    'FocusNode',
    'PageController',
    'ScrollController',
    'TabController',
    'StreamController',
    'GlobalKey',
  };

  List<LintIssue> check(
    String filePath,
    String content,
    MemoryLeakConfig config,
  ) {
    if (!config.enabled) return [];
    final allocTypes = {..._allocInBuildTypes, ...config.extraTypes};
    final issues = <LintIssue>[];
    final scanner = SourceScanner(content);
    final methods = scanner.findMethods();
    final originalLines = content.split('\n');

    for (final method in methods) {
      final methodLines = originalLines.sublist(
        method.startLine - 1,
        method.endLine.clamp(0, originalLines.length),
      );

      // ── 1. Allocations inside build() ──────────────────────────────────────
      if (method.isWidgetMethod) {
        for (var i = 0; i < methodLines.length; i++) {
          final line = methodLines[i].trim();
          final lineNum = method.startLine + i;

          for (final type in allocTypes) {
            if (_isAllocationOf(line, type)) {
              issues.add(
                LintIssue(
                  file: filePath,
                  line: lineNum,
                  rule: LintRule.memoryLeak,
                  message:
                      '$type allocated inside build/widget method "${method.name}". '
                      'Move it to initState() or a field to avoid leaks on rebuild.',
                  severity: config.severity,
                ),
              );
            }
          }
        }
      }
    }

    // ── 2. addListener without removeListener in dispose ─────────────────────
    issues.addAll(_checkListeners(filePath, content, scanner, config.severity));

    return issues;
  }

  bool _isAllocationOf(String line, String type) {
    // Catches: var x = TextEditingController(); or final x = TextEditingController(
    return RegExp(
      r'(?:var|final|late|=)\s+' +
          RegExp.escape(type) +
          r'\s*(?:<[^>]*>)?\s*\(',
    ).hasMatch(line);
  }

  List<LintIssue> _checkListeners(
    String filePath,
    String content,
    SourceScanner scanner,
    LintSeverity severity,
  ) {
    final issues = <LintIssue>[];
    final lines = content.split('\n');

    // Collect all addListener call sites and their receiver
    final addListenerRe = RegExp(r'(\w+)\.addListener\(');
    // Collect all removeListener call sites
    final removeListenerRe = RegExp(r'(\w+)\.removeListener\(');

    final added = <String, int>{}; // receiverName → first line number
    final removed = <String>{};

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      for (final m in addListenerRe.allMatches(line)) {
        final name = m.group(1)!;
        added.putIfAbsent(name, () => i + 1);
      }
      for (final m in removeListenerRe.allMatches(line)) {
        removed.add(m.group(1)!);
      }
    }

    for (final entry in added.entries) {
      if (!removed.contains(entry.key)) {
        issues.add(
          LintIssue(
            file: filePath,
            line: entry.value,
            rule: LintRule.memoryLeak,
            message:
                '"${entry.key}.addListener()" has no matching removeListener() — '
                'possible memory leak.',
            severity: severity,
          ),
        );
      }
    }

    return issues;
  }
}
