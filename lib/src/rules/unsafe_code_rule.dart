import '../config/arch_linter_config.dart';
import '../lint_issue.dart';

/// Rule 3 (partial): Flags common unsafe / risky Dart patterns.
///
/// Checks:
/// - Empty catch blocks (silences all exceptions).
/// - `dynamic` type usage in production code.
/// - Unsafe `as` casts on non-trivial expressions.
/// - Null-forgiving `!` on function/method call results.
class UnsafeCodeRule {
  List<LintIssue> check(String filePath, String content, UnsafeCodeConfig config) {
    if (!config.enabled) return [];
    final issues = <LintIssue>[];
    final lines = content.split('\n');

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineNum = i + 1;
      final trimmed = line.trim();

      // 1. Empty catch blocks: catch (e) {} or on Exception {}
      if (config.emptyCatch && _emptyCatchRe.hasMatch(trimmed)) {
        issues.add(
          LintIssue(
            file: filePath,
            line: lineNum,
            rule: LintRule.unsafeCode,
            message:
                'Empty catch block silences all exceptions. '
                'Handle the error or at least log it.',
            severity: config.severity,
          ),
        );
      }

      // 2. Broad catch without re-throwing
      if (config.broadCatch &&
          _broadCatchRe.hasMatch(trimmed) &&
          !_emptyCatchRe.hasMatch(trimmed)) {
        issues.add(
          LintIssue(
            file: filePath,
            line: lineNum,
            rule: LintRule.unsafeCode,
            message:
                'Catching all exceptions (catch (e)) may hide unexpected errors. '
                'Catch specific types or re-throw.',
            severity: config.severity,
          ),
        );
      }

      // 3. dynamic type usage (field / variable declaration)
      if (config.dynamicType && _dynamicRe.hasMatch(trimmed)) {
        issues.add(
          LintIssue(
            file: filePath,
            line: lineNum,
            rule: LintRule.unsafeCode,
            message:
                'Use of `dynamic` bypasses type safety. '
                'Prefer a concrete type or Object?.',
            severity: config.severity,
          ),
        );
      }

      // 4. Unsafe `as` cast on a function call or subscript result
      if (config.unsafeCast && _unsafeCastRe.hasMatch(trimmed)) {
        issues.add(
          LintIssue(
            file: filePath,
            line: lineNum,
            rule: LintRule.unsafeCode,
            message:
                'Unsafe `as` cast may throw CastError at runtime. '
                'Use `is` check or null-safe patterns instead.',
            severity: config.severity,
          ),
        );
      }

      // 5. Null-forgiving `!` on a function call result: someCall()!
      if (config.nullAssert && _nullAssertOnCallRe.hasMatch(trimmed)) {
        issues.add(
          LintIssue(
            file: filePath,
            line: lineNum,
            rule: LintRule.unsafeCode,
            message:
                'Null-assertion `!` on a function/method result may throw at runtime. '
                'Use null-safe access `?.` or assert the contract instead.',
            severity: config.severity,
          ),
        );
      }
    }

    return issues;
  }

  // catch (e) { } — empty body (only whitespace/braces)
  static final _emptyCatchRe = RegExp(r'\bcatch\s*\([^)]*\)\s*\{\s*\}');

  // catch (e) { — broad catch, any body
  static final _broadCatchRe = RegExp(r'\}\s*catch\s*\(\s*\w+\s*\)\s*\{');

  // dynamic as a type annotation: dynamic x, final dynamic x, Map<dynamic, ...>
  static final _dynamicRe = RegExp(r'(?:^|[\s,<(])dynamic(?:\s+\w|\s*[,>)])');

  // someExpr as TypeName where someExpr ends with ) or ]
  static final _unsafeCastRe = RegExp(r'[)\]]\s+as\s+\w');

  // someCall()! or something[x]!
  static final _nullAssertOnCallRe = RegExp(r'[)\]!]\w*!');
}
