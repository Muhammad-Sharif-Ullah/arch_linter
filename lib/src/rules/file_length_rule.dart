import '../lint_issue.dart';

class FileLengthRule {
  static const int maxLines = 500;

  List<LintIssue> check(String filePath, String content) {
    final count = content.split('\n').length;
    if (count > maxLines) {
      return [
        LintIssue(
          file: filePath,
          line: 1,
          rule: LintRule.fileLength,
          message: 'File has $count lines (max $maxLines). Consider splitting it.',
        ),
      ];
    }
    return [];
  }
}
