import '../lint_issue.dart';
import '../source_scanner.dart';

class MethodLengthRule {
  static const int maxMethodLines = 50;
  static const int maxWidgetMethodLines = 500;

  List<LintIssue> check(String filePath, String content) {
    final scanner = SourceScanner(content);
    final methods = scanner.findMethods();
    final issues = <LintIssue>[];

    for (final method in methods) {
      if (method.isWidgetMethod) {
        if (method.lineCount > maxWidgetMethodLines) {
          issues.add(
            LintIssue(
              file: filePath,
              line: method.startLine,
              rule: LintRule.widgetMethodLength,
              message: 'Widget method "${method.name}" is ${method.lineCount} lines'
                  ' (max $maxWidgetMethodLines). Extract sub-widgets.',
            ),
          );
        }
      } else {
        if (method.lineCount > maxMethodLines) {
          issues.add(
            LintIssue(
              file: filePath,
              line: method.startLine,
              rule: LintRule.methodLength,
              message: 'Method "${method.name}" is ${method.lineCount} lines'
                  ' (max $maxMethodLines). Consider breaking it up.',
            ),
          );
        }
      }
    }

    return issues;
  }
}
