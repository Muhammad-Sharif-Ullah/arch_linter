import '../config/arch_linter_config.dart';
import '../lint_issue.dart';
import '../source_scanner.dart';

class MethodLengthRule {
  List<LintIssue> check(
    String filePath,
    String content,
    MethodLengthConfig methodConfig,
    WidgetMethodLengthConfig widgetConfig,
  ) {
    if (!methodConfig.enabled && !widgetConfig.enabled) return [];

    final scanner = SourceScanner(content);
    final methods = scanner.findMethods();
    final issues = <LintIssue>[];

    for (final method in methods) {
      if (method.isWidgetMethod) {
        if (widgetConfig.enabled && method.lineCount > widgetConfig.maxLines) {
          issues.add(
            LintIssue(
              file: filePath,
              line: method.startLine,
              rule: LintRule.widgetMethodLength,
              message:
                  'Widget method "${method.name}" is ${method.lineCount} lines'
                  ' (max ${widgetConfig.maxLines}). Extract sub-widgets.',
              severity: widgetConfig.severity,
            ),
          );
        }
      } else {
        if (methodConfig.enabled && method.lineCount > methodConfig.maxLines) {
          issues.add(
            LintIssue(
              file: filePath,
              line: method.startLine,
              rule: LintRule.methodLength,
              message: 'Method "${method.name}" is ${method.lineCount} lines'
                  ' (max ${methodConfig.maxLines}). Consider breaking it up.',
              severity: methodConfig.severity,
            ),
          );
        }
      }
    }

    return issues;
  }
}
