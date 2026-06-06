import 'package:analyzer/error/error.dart' show ErrorSeverity;
import 'package:analyzer/error/listener.dart' show ErrorReporter;
import 'package:custom_lint_builder/custom_lint_builder.dart';

import 'config/arch_linter_config.dart';
import 'lint_issue.dart' as arch;
import 'rules/dispose_rule.dart';
import 'rules/file_length_rule.dart';
import 'rules/memory_leak_rule.dart';
import 'rules/method_length_rule.dart';
import 'rules/unsafe_code_rule.dart';

class ArchLinterPlugin extends PluginBase {
  @override
  List<LintRule> getLintRules(CustomLintConfigs configs) {
    final cfg = ArchLinterConfig.fromCustomLint(configs);
    return [
      if (cfg.dispose.enabled) _MissingDisposeLint(cfg.dispose),
      if (cfg.memoryLeak.enabled) _MemoryLeakLint(cfg.memoryLeak),
      if (cfg.methodLength.enabled)
        _MethodLengthLint(cfg.methodLength, cfg.widgetMethodLength),
      if (cfg.widgetMethodLength.enabled)
        _WidgetMethodLengthLint(cfg.methodLength, cfg.widgetMethodLength),
      if (cfg.fileLength.enabled) _FileLengthLint(cfg.fileLength),
      if (cfg.unsafeCode.enabled) _UnsafeCodeLint(cfg.unsafeCode),
    ];
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

ErrorSeverity _sev(arch.LintSeverity s) => switch (s) {
      arch.LintSeverity.info => ErrorSeverity.INFO,
      arch.LintSeverity.warning => ErrorSeverity.WARNING,
      arch.LintSeverity.error => ErrorSeverity.ERROR,
    };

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
  return lines[line - 1]
      .trimRight()
      .length
      .clamp(1, lines[line - 1].length + 1);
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
  _MissingDisposeLint(this.config)
      : super(
          code: LintCode(
            name: 'missing_dispose',
            problemMessage: '{0}',
            errorSeverity: _sev(config.severity),
          ),
        );

  final DisposeConfig config;

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(
        DisposeRule().check(resolver.path, content, config),
        content,
        code,
        reporter,
      );
    });
  }
}

class _MemoryLeakLint extends DartLintRule {
  _MemoryLeakLint(this.config)
      : super(
          code: LintCode(
            name: 'memory_leak',
            problemMessage: '{0}',
            errorSeverity: _sev(config.severity),
          ),
        );

  final MemoryLeakConfig config;

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(
        MemoryLeakRule().check(resolver.path, content, config),
        content,
        code,
        reporter,
      );
    });
  }
}

class _MethodLengthLint extends DartLintRule {
  _MethodLengthLint(this.methodConfig, this.widgetConfig)
      : super(
          code: LintCode(
            name: 'method_length',
            problemMessage: '{0}',
            errorSeverity: _sev(methodConfig.severity),
          ),
        );

  final MethodLengthConfig methodConfig;
  final WidgetMethodLengthConfig widgetConfig;

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      final issues = MethodLengthRule()
          .check(resolver.path, content, methodConfig, widgetConfig)
          .where((i) => i.rule == arch.LintRule.methodLength)
          .toList();
      _report(issues, content, code, reporter);
    });
  }
}

class _WidgetMethodLengthLint extends DartLintRule {
  _WidgetMethodLengthLint(this.methodConfig, this.widgetConfig)
      : super(
          code: LintCode(
            name: 'widget_method_length',
            problemMessage: '{0}',
            errorSeverity: _sev(widgetConfig.severity),
          ),
        );

  final MethodLengthConfig methodConfig;
  final WidgetMethodLengthConfig widgetConfig;

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      final issues = MethodLengthRule()
          .check(resolver.path, content, methodConfig, widgetConfig)
          .where((i) => i.rule == arch.LintRule.widgetMethodLength)
          .toList();
      _report(issues, content, code, reporter);
    });
  }
}

class _FileLengthLint extends DartLintRule {
  _FileLengthLint(this.config)
      : super(
          code: LintCode(
            name: 'file_length',
            problemMessage: '{0}',
            errorSeverity: _sev(config.severity),
          ),
        );

  final FileLengthConfig config;

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(
        FileLengthRule().check(resolver.path, content, config),
        content,
        code,
        reporter,
      );
    });
  }
}

class _UnsafeCodeLint extends DartLintRule {
  _UnsafeCodeLint(this.config)
      : super(
          code: LintCode(
            name: 'unsafe_code',
            problemMessage: '{0}',
            errorSeverity: _sev(config.severity),
          ),
        );

  final UnsafeCodeConfig config;

  @override
  void run(
    CustomLintResolver resolver,
    ErrorReporter reporter,
    CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((_) {
      final content = resolver.source.contents.data;
      _report(
        UnsafeCodeRule().check(resolver.path, content, config),
        content,
        code,
        reporter,
      );
    });
  }
}
