import 'package:analyzer/error/listener.dart' show ErrorReporter;
import 'package:custom_lint_builder/custom_lint_builder.dart';

import 'lint_issue.dart' as arch;
import 'rules/dispose_rule.dart';
import 'rules/file_length_rule.dart';
import 'rules/memory_leak_rule.dart';
import 'rules/method_length_rule.dart';
import 'rules/unsafe_code_rule.dart';

class ArchLinterPlugin extends PluginBase {
  @override
  List<LintRule> getLintRules(CustomLintConfigs configs) => const [
        _MissingDisposeLint(),
        _MemoryLeakLint(),
        _MethodLengthLint(),
        _WidgetMethodLengthLint(),
        _FileLengthLint(),
        _UnsafeCodeLint(),
      ];
}

// ── Helpers ──────────────────────────────────────────────────────────────────

int _lineOffset(String content, int line) {
  if (line <= 1) return 0;
  var current = 1;
  for (var i = 0; i < content.length; i++) {
    if (content[i] == '\n') {
      current++;
      if (current == line) return i + 1;
    }
  }
  return content.length;
}

int _lineLength(String content, int line) {
  final lines = content.split('\n');
  if (line <= 0 || line > lines.length) return 1;
  return lines[line - 1].trimRight().length.clamp(1, lines[line - 1].length + 1);
}

void _report(
  List<arch.LintIssue> issues,
  String content,
  LintCode code,
  ErrorReporter reporter,
) {
  for (final issue in issues) {
    reporter.reportErrorForOffset(
      code,
      _lineOffset(content, issue.line),
      _lineLength(content, issue.line),
      [issue.message],
    );
  }
}

// ── Rules ─────────────────────────────────────────────────────────────────────

class _MissingDisposeLint extends DartLintRule {
  const _MissingDisposeLint() : super(code: _code);

  static const _code = LintCode(
    name: 'missing_dispose',
    problemMessage: '{0}',
  );

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(DisposeRule().check(resolver.path, content), content, _code, reporter);
    });
  }
}

class _MemoryLeakLint extends DartLintRule {
  const _MemoryLeakLint() : super(code: _code);

  static const _code = LintCode(
    name: 'memory_leak',
    problemMessage: '{0}',
  );

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(MemoryLeakRule().check(resolver.path, content), content, _code, reporter);
    });
  }
}

class _MethodLengthLint extends DartLintRule {
  const _MethodLengthLint() : super(code: _code);

  static const _code = LintCode(
    name: 'method_length',
    problemMessage: '{0}',
  );

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      for (final issue in MethodLengthRule().check(resolver.path, content)) {
        if (issue.rule != arch.LintRule.methodLength) continue;
        reporter.reportErrorForOffset(
          _code,
          _lineOffset(content, issue.line),
          _lineLength(content, issue.line),
          [issue.message],
        );
      }
    });
  }
}

class _WidgetMethodLengthLint extends DartLintRule {
  const _WidgetMethodLengthLint() : super(code: _code);

  static const _code = LintCode(
    name: 'widget_method_length',
    problemMessage: '{0}',
  );

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      for (final issue in MethodLengthRule().check(resolver.path, content)) {
        if (issue.rule != arch.LintRule.widgetMethodLength) continue;
        reporter.reportErrorForOffset(
          _code,
          _lineOffset(content, issue.line),
          _lineLength(content, issue.line),
          [issue.message],
        );
      }
    });
  }
}

class _FileLengthLint extends DartLintRule {
  const _FileLengthLint() : super(code: _code);

  static const _code = LintCode(
    name: 'file_length',
    problemMessage: '{0}',
  );

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(FileLengthRule().check(resolver.path, content), content, _code, reporter);
    });
  }
}

class _UnsafeCodeLint extends DartLintRule {
  const _UnsafeCodeLint() : super(code: _code);

  static const _code = LintCode(
    name: 'unsafe_code',
    problemMessage: '{0}',
  );

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(UnsafeCodeRule().check(resolver.path, content), content, _code, reporter);
    });
  }
}
