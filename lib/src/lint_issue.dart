enum LintSeverity { info, warning, error }

enum LintRule {
  fileLength,
  methodLength,
  widgetMethodLength,
  missingDispose,
  memoryLeak,
  unsafeCode,
}

class LintIssue {
  final String file;
  final int line;
  final LintRule rule;
  final String message;
  final LintSeverity severity;

  const LintIssue({
    required this.file,
    required this.line,
    required this.rule,
    required this.message,
    this.severity = LintSeverity.warning,
  });

  String get ruleLabel => switch (rule) {
        LintRule.fileLength => 'file_length',
        LintRule.methodLength => 'method_length',
        LintRule.widgetMethodLength => 'widget_method_length',
        LintRule.missingDispose => 'missing_dispose',
        LintRule.memoryLeak => 'memory_leak',
        LintRule.unsafeCode => 'unsafe_code',
      };
}
