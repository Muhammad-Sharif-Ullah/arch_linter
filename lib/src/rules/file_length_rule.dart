import '../config/arch_linter_config.dart';
import '../lint_issue.dart';

class FileLengthRule {
  List<LintIssue> check(
    String filePath,
    String content,
    FileLengthConfig config,
  ) {
    if (!config.enabled) return [];
    final count = content.split('\n').length;
    if (count > config.maxLines) {
      return [
        LintIssue(
          file: filePath,
          line: 1,
          rule: LintRule.fileLength,
          message:
              'File has $count lines (max ${config.maxLines}). Consider splitting it.',
          severity: config.severity,
        ),
      ];
    }
    return [];
  }
}
